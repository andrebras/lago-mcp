# frozen_string_literal: true

module Tools
  # An estimate of what moving a subscription to another plan would cost, from read-only data (no invoice preview).
  class PreviewPlanChange < BaseTool
    EXCLUDED = "Not included: usage charges, fixed charges, taxes, coupons, prepaid credits, minimum commitments, " \
               "trials, and any price override set when the change is made."

    read_only "Preview plan change (estimate)"
    description <<~TEXT.squish
      An ESTIMATE of what switching a customer's subscription to another plan would cost in the current
      billing period, from the plans' fixed fees. Follows Lago's documented rules: an upgrade (equal or higher
      yearly fee) applies at once and both fees are prorated by day; a downgrade waits until the period ends.
      Use it for "what would moving Acme to the Enterprise plan cost?". It changes nothing and does not use
      Lago's invoice preview: usage, taxes, coupons and credits are not included.
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", minLength: 1, description: "The customer's external ID" },
        target_plan_code: { type: "string", minLength: 1, description: "Code of the plan to switch to" },
        external_subscription_id: { type: "string", description: "Which subscription, if the customer has several" }
      },
      required: %w[external_customer_id target_plan_code]
    )

    class << self
      private

      def execute(lago:, external_customer_id:, target_plan_code:, external_subscription_id: nil)
        subscription = pick(lago, external_customer_id, external_subscription_id)
        return subscription if subscription.is_a?(ToolResult)

        target = lago.plan(target_plan_code)
        estimate = estimate_for(subscription, target)
        ToolResult.new(text: PlanChangePresenter.new(subscription, target, estimate).to_text,
                       data: { external_customer_id:, external_subscription_id: subscription["external_id"],
                               current_plan_code: subscription["plan_code"], target_plan_code:, estimate: })
      end

      # The full subscription (with its plan and billing period), or a ToolResult asking the caller to choose.
      def pick(lago, external_customer_id, external_subscription_id)
        id = external_subscription_id.presence || only_active_id(lago, external_customer_id)
        return id if id.is_a?(ToolResult)

        subscription = lago.subscription(id)
        return subscription if subscription["external_customer_id"] == external_customer_id

        raise LagoApi::Error::NotFound, "Subscription #{id} does not belong to #{external_customer_id}."
      end

      def only_active_id(lago, external_customer_id)
        ids = ActiveSubscriptions.of(lago, external_customer_id).map { |sub| sub.fetch("external_id") }
        return ids.first if ids.one?

        text = if ids.empty?
                 "#{external_customer_id} has no active subscription to change."
               else
                 "#{external_customer_id} has several active subscriptions (#{ids.join(", ")}). " \
                   "Say which one with external_subscription_id."
               end
        ToolResult.new(text:, data: { external_customer_id:, active_subscription_ids: ids })
      end

      def estimate_for(subscription, target)
        current = PlanChangeEstimate::Fee.new(
          code: subscription["plan_code"], amount_cents: subscription["plan_amount_cents"],
          currency: subscription["plan_amount_currency"], interval: subscription.dig("plan", "interval")
        )
        target_fee = PlanChangeEstimate::Fee.new(code: target["code"], amount_cents: target["amount_cents"],
                                                 currency: target["amount_currency"], interval: target["interval"])
        PlanChangeEstimate.new(
          current:, target: target_fee,
          period_start: date(subscription["current_billing_period_started_at"]),
          period_end: date(subscription["current_billing_period_ending_at"]), today: Time.now.utc.to_date
        ).call
      end

      def date(value)
        value.present? ? Time.zone.parse(value.to_s).utc.to_date : nil
      end
    end
  end
end
