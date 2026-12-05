# frozen_string_literal: true

module Tools
  # Previews moving a subscription to another plan, or terminating it. apply_change makes the change.
  class ChangeSubscription < WriteTool
    ACTIONS = %w[change_plan terminate].freeze
    # Lago compares plans by their base amount over a year to decide between upgrade and downgrade.
    INTERVALS_PER_YEAR = { "weekly" => 52, "monthly" => 12, "quarterly" => 4, "semiannual" => 2, "yearly" => 1 }.freeze

    writes "Change subscription", destructive: true
    description <<~TEXT.squish
      Previews a change to one active subscription, by its external ID: move it to another plan (action
      change_plan with plan_code), or terminate it (action terminate). It changes nothing by itself: it returns
      a preview and a confirmation token for apply_change. The preview shows the current and the new plan and
      whether Lago will treat the change as an upgrade (applied now) or a downgrade (at the end of the billing
      period). It does not compute the prorated or final invoice amounts.
    TEXT
    input_schema(
      properties: {
        external_id: { type: "string", minLength: 1, description: "The active subscription's external ID" },
        action: { type: "string", enum: ACTIONS, description: "change_plan or terminate" },
        plan_code: { type: "string", minLength: 1, description: "For change_plan: the code of the new plan" }
      },
      required: %w[external_id action]
    )

    class << self
      private

      def snapshot(lago:, external_id:, action:, plan_code: nil, **)
        subscription = lago.subscription(external_id)
        return { subscription: } if action == "terminate"
        raise Refused, "change_plan needs the plan_code of the new plan." if plan_code.blank?
        raise Refused, "The subscription is already on #{plan_code}." if plan_code == subscription["plan_code"]

        { subscription:, current_plan: with_override(lago.plan(subscription["plan_code"]), subscription),
          new_plan: lago.plan(plan_code) }
      end

      # A subscription can override its plan's base fee; Lago compares against what the customer pays.
      def with_override(plan, subscription)
        return plan if subscription["plan_amount_cents"].nil?

        plan.merge("amount_cents" => subscription["plan_amount_cents"],
                   "amount_currency" => subscription["plan_amount_currency"] || plan["amount_currency"])
      end

      # Only what decides the outcome: a new plan amount or a pending change would make the preview wrong.
      def state(snapshot)
        snapshot.transform_values do |object|
          object.slice("status", "plan_code", "next_plan_code", "code", "amount_cents", "amount_currency", "interval")
        end
      end

      def preview(snapshot, action:, **)
        sub = snapshot[:subscription]
        lines = ["Subscription #{sub["external_id"]} (#{sub["status"]}) · customer #{sub["external_customer_id"]}"]
        lines += action == "terminate" ? termination_lines(sub) : plan_change_lines(snapshot)

        ToolResult.new(text: lines.join("\n"), data: { action:, subscription: sub, new_plan: snapshot[:new_plan] })
      end

      def termination_lines(sub)
        pending = sub["next_plan_code"].present? ? " The pending change to #{sub["next_plan_code"]} is dropped." : ""
        [
          "Change: terminate it now, on plan #{sub["plan_code"]}.#{pending}",
          "Lago then bills any usage not yet invoiced and, for plans paid in advance, handles the unused part of " \
          "the period with its default settings. Those amounts are not previewed. This cannot be undone."
        ]
      end

      def plan_change_lines(snapshot)
        current, new_plan = snapshot.values_at(:current_plan, :new_plan)
        [
          "Current plan: #{plan_line(current)}",
          "New plan: #{plan_line(new_plan)}",
          kind_of_change(current, new_plan),
          currency_warning(current, new_plan),
          "Prorated amounts on the next invoice are not previewed."
        ].compact
      end

      def plan_line(plan)
        "#{plan["code"]} (#{plan["name"]}) · #{plan["interval"]} · " \
          "#{Formatting.money(plan["amount_cents"], plan["amount_currency"])} base fee"
      end

      def kind_of_change(current, new_plan)
        if yearly_amount(new_plan) >= yearly_amount(current)
          "Lago treats this as an upgrade: the new plan starts now."
        else
          "Lago treats this as a downgrade: the new plan starts at the end of the current billing period."
        end
      end

      def yearly_amount(plan)
        plan["amount_cents"].to_i * INTERVALS_PER_YEAR.fetch(plan["interval"], 1)
      end

      def currency_warning(current, new_plan)
        return if current["amount_currency"] == new_plan["amount_currency"]

        "Warning: the plans use different currencies; Lago will probably refuse the change."
      end

      def perform(write:, snapshot:, **arguments)
        external_id = arguments.fetch(:external_id)
        return write.terminate_subscription(external_id) if arguments[:action] == "terminate"

        write.change_plan(external_customer_id: snapshot[:subscription]["external_customer_id"], external_id:,
                          plan_code: arguments.fetch(:plan_code))
      end

      def applied(subscription, **)
        ToolResult.new(
          text: "Done. Subscription #{subscription["external_id"]} is now #{subscription["status"]} on " \
                "#{subscription["plan_code"]}#{next_plan(subscription)}.",
          data: { subscription: }
        )
      end

      def next_plan(subscription)
        subscription["next_plan_code"].present? ? ", moving to #{subscription["next_plan_code"]} later" : ""
      end

      def summary(arguments)
        "#{arguments[:action]} subscription #{arguments[:external_id]} #{arguments[:plan_code]}".strip
      end
    end
  end
end
