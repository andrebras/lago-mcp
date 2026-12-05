# frozen_string_literal: true

module Tools
  # Compares this environment's pricing catalog with the comparison environment (LAGO_COMPARE_*).
  # Registered only when a comparison environment is configured (see McpServerFactory).
  class DiffEnvironments < BaseTool
    ENTITIES = {
      "plans" => "Plans",
      "billable_metrics" => "Billable metrics",
      "add_ons" => "Add-ons",
      "coupons" => "Coupons",
      "taxes" => "Taxes"
    }.freeze

    read_only "Diff environments"
    description <<~TEXT.squish
      Compares the pricing catalog of this Lago environment with a second, comparison environment (for example
      DEV against PROD), matching objects by code. For plans, billable metrics, add-ons, coupons and taxes it
      lists the codes that exist on only one side and, for codes on both, every field that differs: prices,
      intervals, charges and their charge models and properties, metric aggregation, coupon terms, tax rates.
      Ids and timestamps are ignored. Use it to spot drift between environments before or after a release.
      Each side reads at most the first 100 objects of each kind; the answer warns when a list was cut off.
      Plan fixed charges are not compared, because Lago leaves them out of its plan list.
    TEXT
    input_schema(
      properties: {
        entity: {
          type: "string",
          enum: ["all", *ENTITIES.keys],
          description: "Which part of the catalog to compare. Defaults to all."
        }
      }
    )

    class << self
      private

      def execution_context(server_context)
        { lago: server_context[:lago], here: server_context[:environment], comparison: server_context[:comparison] }
      end

      def execute(lago:, here:, comparison:, entity: "all")
        names = entity == "all" ? ENTITIES.keys : ENTITIES.keys & [entity]
        return unknown_entity(entity) if names.empty?

        there = comparison[:environment]
        report = names.index_with { |name| compare(name, lago, comparison) }
        ToolResult.new(text: render(report, here, there), data: { compared_with: there, entities: report })
      end

      def unknown_entity(entity)
        ToolResult.new(text: "Unknown entity #{entity}. Use all or one of: #{ENTITIES.keys.join(", ")}.", data: {})
      end

      def compare(name, lago, comparison)
        here = lago.public_send(name)
        there = read_comparison(name, comparison)
        CatalogDiff.call(here, there).merge(
          truncated: { here: cut_off?(here), there: cut_off?(there) }
        )
      end

      # Errors name the comparison environment and its key, never this server's own key.
      def read_comparison(name, comparison)
        comparison[:lago].public_send(name)
      rescue LagoApi::Error => e
        message = e.message.gsub("LAGO_API_KEY", "LAGO_COMPARE_API_KEY")
        raise e.class, "Could not read the comparison environment #{comparison[:environment]}: #{message}"
      end

      # The client reads one page; a full page may mean more objects exist than were compared.
      def cut_off?(records)
        records.size >= LagoApi::Client::MAX_PER_PAGE
      end

      def render(report, here, there)
        header = "Compared with #{there} (this server is #{here}). Objects matched by code; ids and timestamps ignored."
        sections = report.map { |name, result| section(ENTITIES.fetch(name), result, here, there) }
        [header, *sections].join("\n\n")
      end

      def section(title, result, here, there)
        lines = [
          ("Only in #{here}: #{result[:only_here].join(", ")}" if result[:only_here].any?),
          ("Only in #{there}: #{result[:only_there].join(", ")}" if result[:only_there].any?),
          *result[:changed].map { |item| change_lines(item, here, there) },
          *warnings(result[:truncated], title, here, there)
        ].flatten.compact
        return "#{title}: no differences." if lines.empty?

        "#{title}:\n#{lines.map { |line| "- #{line}" }.join("\n")}"
      end

      def change_lines(item, here, there)
        item[:changes].map do |change|
          "#{item[:code]}: #{change[:field]} is #{show(change[:here])} in #{here}, #{show(change[:there])} in #{there}"
        end
      end

      def warnings(truncated, title, here, there)
        { here:, there: }.filter_map do |side, label|
          next unless truncated[side]

          "Warning: #{label} returned #{LagoApi::Client::MAX_PER_PAGE} #{title.downcase}, the most read at once. " \
            "Objects beyond those were not compared and may show up as missing."
        end
      end

      def show(value)
        value.nil? ? "missing" : value.to_json.truncate(120)
      end
    end
  end
end
