# frozen_string_literal: true

module Tools
  # Finds customers by external ID, name or email.
  class FindCustomer < BaseTool
    DEFAULT_LIMIT = 10

    read_only "Find customer"
    description <<~TEXT.squish
      Find Lago customers by their exact external ID, or by part of their name or email.
      Use this first when you only know a company name or an email address.
    TEXT
    input_schema(
      properties: {
        query: { type: "string", minLength: 2, description: "External ID, or part of the name or email" },
        limit: { type: "integer", minimum: 1, maximum: 25, description: "Maximum matches to return (default 10)" }
      },
      required: ["query"]
    )

    class << self
      def redacted_arguments
        [:query]
      end

      private

      def execute(lago:, query:, limit: DEFAULT_LIMIT)
        matches = exact_match(lago, query) || fuzzy_matches(lago, query)
        matches = matches.first(limit)

        ToolResult.new(text: render(query, matches), data: { query:, customers: matches.map { |c| summary(c) } })
      end

      def exact_match(lago, query)
        [lago.customer(query)]
      rescue LagoApi::Error::NotFound
        nil
      end

      # Lago's search_term narrows the list server-side; matching again here keeps results exact
      # whatever the API version does with the parameter.
      def fuzzy_matches(lago, query)
        needle = query.downcase
        lago.customers(search_term: query).select do |customer|
          customer.values_at("external_id", "name", "email").compact.any? { |value| value.downcase.include?(needle) }
        end
      end

      def summary(customer)
        customer.slice("external_id", "lago_id", "name", "email", "currency", "country", "created_at")
      end

      def render(query, matches)
        return "No customers match \"#{query}\"." if matches.empty?

        lines = matches.map do |c|
          "- #{c['name'].presence || '(no name)'} (external_id: #{c['external_id']}) " \
            "· #{c['email'].presence || 'no email'} · #{c['currency'] || 'no currency'}"
        end
        "#{matches.size} customer(s) match \"#{query}\":\n#{lines.join("\n")}"
      end
    end
  end
end
