# frozen_string_literal: true

module Tools
  # Billable metrics: how Lago turns usage events into billable units.
  class MetricCatalog < BaseTool
    AGGREGATIONS = {
      "count_agg" => "counts events",
      "sum_agg" => "sums %s",
      "max_agg" => "takes the highest %s",
      "unique_count_agg" => "counts distinct values of %s",
      "weighted_sum_agg" => "sums %s weighted by time",
      "latest_agg" => "takes the latest %s"
    }.freeze
    RECURRING = "yes, units carry over to the next period"
    NOT_RECURRING = "no, units reset each period"

    read_only "Billable metric catalog"
    description <<~TEXT.squish
      The billable metrics of this Lago environment: for each metric code, how events are aggregated
      (count, sum, max, unique count, weighted sum, latest), on which event property, its filters,
      rounding, and whether units carry over to the next period (recurring). Use it for "what does
      metric api_calls count?" or to check which code a usage event must send. Reads up to 100 metrics.
    TEXT
    input_schema(
      properties: {
        code: { type: "string", description: "Only the metric with this code (optional)" }
      }
    )

    class << self
      private

      def execute(lago:, code: nil)
        metrics = lago.billable_metrics
        metrics = metrics.select { |metric| metric["code"] == code } if code.present?
        truncated = code.blank? && metrics.size >= LagoApi::Client::MAX_PER_PAGE

        ToolResult.new(text: render(metrics, code, truncated), data: { billable_metrics: metrics, truncated: })
      end

      def render(metrics, code, truncated)
        return "No billable metric has the code #{code} (among the first 100 read)." if metrics.empty? && code
        return "This environment has no billable metrics." if metrics.empty?

        lines = metrics.map { |metric| describe(metric) }
        lines << "Only the first 100 metrics were read; there may be more." if truncated
        lines.join("\n\n")
      end

      def describe(metric)
        details = [
          "- Aggregation: #{aggregation(metric)} (#{metric["aggregation_type"]})",
          ("- Expression: #{metric["expression"]}" if metric["expression"].present?),
          "- Filters: #{filters(metric)}",
          "- Rounding: #{rounding(metric)}",
          "- Recurring: #{metric["recurring"] ? RECURRING : NOT_RECURRING}"
        ].compact
        "#{metric["name"]} (#{metric["code"]})\n#{details.join("\n")}"
      end

      def aggregation(metric)
        template = AGGREGATIONS.fetch(metric["aggregation_type"], "%s")
        format(template, "property `#{metric["field_name"]}`")
      end

      def filters(metric)
        list = Array(metric["filters"]).map { |filter| "#{filter["key"]} in [#{Array(filter["values"]).join(", ")}]" }
        list.empty? ? "none" : list.join("; ")
      end

      def rounding(metric)
        return "none" if metric["rounding_function"].blank?

        "#{metric["rounding_function"]} to #{metric["rounding_precision"] || 0} decimal place(s)"
      end
    end
  end
end
