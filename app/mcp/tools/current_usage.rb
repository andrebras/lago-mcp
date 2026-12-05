# frozen_string_literal: true

module Tools
  # Usage-based charges accrued so far in the current billing period.
  class CurrentUsage < BaseTool
    MAX_SUBSCRIPTIONS = 5

    read_only "Current usage"
    description <<~TEXT.squish
      Usage-based charges accrued so far in the current billing period, per billable metric.
      Covers one subscription, or every active subscription of the customer (up to 5).
      Fixed subscription fees are not included.
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", minLength: 1, description: "The customer's external ID" },
        external_subscription_id: { type: "string", description: "Only this subscription (optional)" }
      },
      required: ["external_customer_id"]
    )

    class << self
      private

      def execute(lago:, external_customer_id:, external_subscription_id: nil)
        ids = Array(external_subscription_id.presence || active_subscription_ids(lago, external_customer_id))
        usages = ids.map do |id|
          { external_subscription_id: id,
            usage: lago.current_usage(external_customer_id:, external_subscription_id: id) }
        end

        ToolResult.new(text: render(external_customer_id, usages), data: { external_customer_id:, usages: })
      end

      def active_subscription_ids(lago, external_customer_id)
        lago.subscriptions(external_customer_id:, status: ["active"])
            .first(MAX_SUBSCRIPTIONS)
            .map { |sub| sub.fetch("external_id") }
      end

      def render(external_customer_id, usages)
        return "#{external_customer_id} has no active subscriptions." if usages.empty?

        usages.map { |entry| render_usage(entry[:external_subscription_id], entry[:usage]) }.join("\n\n")
      end

      def render_usage(subscription_id, usage)
        currency = usage["currency"]
        lines = Array(usage["charges_usage"]).map do |charge|
          metric = charge["billable_metric"] || {}
          "- #{metric['name'] || metric['code']}: #{charge['units']} unit(s) → " \
            "#{Formatting.money(charge['amount_cents'], currency)}"
        end
        "Subscription #{subscription_id}, #{Formatting.date(usage['from_datetime'])} to " \
          "#{Formatting.date(usage['to_datetime'])}: #{Formatting.money(usage['amount_cents'], currency)} " \
          "before tax\n#{lines.empty? ? '- no usage yet' : lines.join("\n")}"
      end
    end
  end
end
