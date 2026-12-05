# frozen_string_literal: true

module Tools
  # Finds customers by external ID, Lago ID, name or email.
  class FindCustomer < BaseTool
    DEFAULT_LIMIT = 10
    UUID_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
    # Lago has no lookup by a customer's Lago ID, so one is found by reading the customer list page by page.
    # This caps that scan at 10 pages of 100, the first 1,000 customers.
    LAGO_ID_SCAN_PAGES = 10
    LAGO_ID_SCAN_LIMIT = LAGO_ID_SCAN_PAGES * LagoApi::Client::MAX_PER_PAGE

    read_only "Find customer"
    description <<~TEXT.squish
      Find Lago customers by their exact external ID or Lago ID, or by part of their name or email.
      Use this first when you only know a company name or an email address.
      A Lago ID is only looked up among the first #{LAGO_ID_SCAN_LIMIT} customers. When a name or email search
      may have more matches, the answer has a next_cursor: pass it back with the same query for the next page.
    TEXT
    input_schema(
      properties: {
        query: { type: "string", minLength: 2, description: "External ID, Lago ID, or part of the name or email" },
        limit: { type: "integer", minimum: 1, maximum: 25, description: "Maximum matches to return (default 10)" },
        cursor: Pagination::CURSOR_SCHEMA
      },
      required: ["query"]
    )

    class << self
      # The cursor holds the query, so it is redacted too.
      def redacted_arguments
        %i[query cursor]
      end

      private

      # An exact external ID or Lago ID match is one customer; only name or email searches have more pages.
      def execute(lago:, query:, limit: DEFAULT_LIMIT, cursor: nil)
        page = Pagination.page_for(cursor, { query:, limit: })
        exact = exact_match(lago, query) || lago_id_match(lago, query) if cursor.nil?
        matches, next_cursor = exact ? [exact, nil] : fuzzy_page(lago, query, limit, page)

        ToolResult.new(text: Pagination.with_more_line(render(query, matches), next_cursor),
                       data: { query:, customers: matches.map { |c| summary(c) }, next_cursor: })
      end

      # One page of `limit` customers from Lago's search; a full page means there may be more.
      def fuzzy_page(lago, query, limit, page)
        customers = lago.customers(search_term: query, page:, per_page: limit)
        next_cursor = Pagination.next_cursor(page:, filters: { query:, limit: }, full: customers.size == limit)
        [matching(customers, query), next_cursor]
      end

      def exact_match(lago, query)
        [lago.customer(query)]
      rescue LagoApi::Error::NotFound
        nil
      end

      # Only for UUID-shaped queries, and only after the external ID lookup failed: external IDs are often UUIDs.
      def lago_id_match(lago, query)
        return unless query.match?(UUID_FORMAT)

        (1..LAGO_ID_SCAN_PAGES).each do |page|
          customers = lago.customers(page:)
          found = customers.find { |customer| customer["lago_id"].to_s.casecmp?(query) }
          return [found] if found
          return nil if customers.size < LagoApi::Client::MAX_PER_PAGE
        end
        nil
      end

      # Lago's search_term narrows the list server-side; matching again here keeps results exact
      # whatever the API version does with the parameter.
      def matching(customers, query)
        needle = query.downcase
        customers.select do |customer|
          customer.values_at("external_id", "name", "email").compact.any? { |value| value.downcase.include?(needle) }
        end
      end

      def summary(customer)
        customer.slice("external_id", "lago_id", "name", "email", "currency", "country", "created_at")
      end

      def render(query, matches)
        return no_matches(query) if matches.empty?

        lines = matches.map do |c|
          "- #{c["name"].presence || "(no name)"} (external_id: #{c["external_id"]}) " \
            "· #{c["email"].presence || "no email"} · #{c["currency"] || "no currency"}"
        end
        "#{matches.size} customer(s) match \"#{query}\":\n#{lines.join("\n")}"
      end

      def no_matches(query)
        text = "No customers match \"#{query}\"."
        return text unless query.match?(UUID_FORMAT)

        "#{text} As a Lago ID, it was checked against the first #{LAGO_ID_SCAN_LIMIT} customers only."
      end
    end
  end
end
