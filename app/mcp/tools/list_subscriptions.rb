# frozen_string_literal: true

module Tools
  # Lists subscriptions, filtered by customer, plan and status.
  class ListSubscriptions < BaseTool
    STATUSES = %w[active pending terminated canceled].freeze
    DEFAULT_LIMIT = 25

    read_only "List subscriptions"
    description <<~TEXT.squish
      List subscriptions with their plan, status, billing time and dates. Filter by customer external ID,
      plan code and status (defaults to active). When there may be more, the answer has a next_cursor: pass it
      back with the same filters for the next page.
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", description: "Only this customer's subscriptions" },
        plan_code: { type: "string", description: "Only subscriptions on this plan" },
        status: {
          type: "array",
          items: { type: "string", enum: STATUSES },
          description: "Statuses to include (default: active)"
        },
        limit: { type: "integer", minimum: 1, maximum: 100, description: "Maximum results (default 25)" },
        cursor: Pagination::CURSOR_SCHEMA
      }
    )

    class << self
      private

      # One page of `limit` subscriptions; a full page means there may be more.
      # filters: external_customer_id, plan_code and status, as in the input schema.
      def execute(lago:, limit: DEFAULT_LIMIT, cursor: nil, **filters)
        filters = { status: ["active"] }.merge(filters)
        page = Pagination.page_for(cursor, filters.merge(limit:))
        subscriptions = lago.subscriptions(**filters, page:, per_page: limit)
        next_cursor = Pagination.next_cursor(page:, filters: filters.merge(limit:), full: subscriptions.size == limit)

        ToolResult.new(text: Pagination.with_more_line(render(subscriptions), next_cursor),
                       data: { subscriptions:, next_cursor: })
      end

      def render(subscriptions)
        return "No subscriptions match these filters." if subscriptions.empty?

        lines = subscriptions.map do |sub|
          "- #{sub["external_id"]} · customer #{sub["external_customer_id"]} · plan #{sub["plan_code"]} · " \
            "#{sub["status"]} · billed #{sub["billing_time"] || "-"} · " \
            "started #{Formatting.date(sub["started_at"] || sub["subscription_at"])}#{pending_change(sub)}"
        end
        "#{subscriptions.size} subscription(s):\n#{lines.join("\n")}"
      end

      def pending_change(sub)
        return "" if sub["next_plan_code"].blank?

        " · changes to #{sub["next_plan_code"]} on #{Formatting.date(sub["downgrade_plan_date"])}"
      end
    end
  end
end
