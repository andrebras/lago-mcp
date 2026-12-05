# frozen_string_literal: true

module Tools
  # One subscription in full: plan, lifecycle dates, trial, pending plan change and current billing period.
  class GetSubscription < BaseTool
    STATUSES = %w[active pending terminated canceled incomplete].freeze

    read_only "Get subscription"
    description <<~TEXT.squish
      One subscription in full detail, by its external ID: status, customer, plan (code, name, interval, base
      amount), billing time, start/end/termination dates, trial end, any pending plan change and the current
      billing period. Lago only finds active subscriptions unless you pass a status; for terminated or
      canceled ones, list_subscriptions is more reliable, because several can share one external ID.
    TEXT
    input_schema(
      properties: {
        external_id: { type: "string", minLength: 1, description: "The subscription's external ID" },
        status: { type: "string", enum: STATUSES, description: "Find it in this status (default: active)" }
      },
      required: ["external_id"]
    )

    class << self
      private

      def execute(lago:, external_id:, status: nil)
        subscription = lago.subscription(external_id, status:)

        ToolResult.new(text: render(subscription), data: { subscription: })
      end

      def render(sub)
        [
          "Subscription #{sub["external_id"]} (#{sub["status"]}) · customer #{sub["external_customer_id"]}",
          "Plan: #{plan_line(sub)}",
          "Billing: #{sub["billing_time"] || "-"}#{current_period(sub)}",
          "Dates: #{dates(sub)}",
          trial(sub),
          pending_change(sub)
        ].compact.join("\n")
      end

      def plan_line(sub)
        plan = sub["plan"] || {}
        amount = Formatting.money(sub["plan_amount_cents"] || plan["amount_cents"],
                                  sub["plan_amount_currency"] || plan["amount_currency"])
        name = plan["name"].present? ? " (#{plan["name"]})" : ""
        "#{sub["plan_code"] || plan["code"]}#{name} · #{plan["interval"] || "-"} · #{amount} base fee"
      end

      def current_period(sub)
        return "" if sub["current_billing_period_started_at"].blank?

        " · current period #{Formatting.date(sub["current_billing_period_started_at"])} to " \
          "#{Formatting.date(sub["current_billing_period_ending_at"])}"
      end

      def dates(sub)
        {
          "subscribed" => sub["subscription_at"], "started" => sub["started_at"],
          "ends" => sub["ending_at"], "terminated" => sub["terminated_at"]
        }.map { |label, value| "#{label} #{Formatting.date(value)}" }.join(" · ")
      end

      def trial(sub)
        "Trial ended #{Formatting.date(sub["trial_ended_at"])}" if sub["trial_ended_at"].present?
      end

      def pending_change(sub)
        return if sub["next_plan_code"].blank?

        "Pending plan change: to #{sub["next_plan_code"]} on #{Formatting.date(sub["downgrade_plan_date"])}"
      end
    end
  end
end
