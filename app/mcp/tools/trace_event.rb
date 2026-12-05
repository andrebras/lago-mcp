# frozen_string_literal: true

module Tools
  # Follows one usage event: did Lago receive it, which metric it matches, and whether that metric shows usage.
  class TraceEvent < BaseTool
    USAGE_UNAVAILABLE = [LagoApi::Error::NotFound, LagoApi::Error::RequestFailed].freeze
    LIMITS = "Limits: Lago returns only the first event with this transaction ID, and usage is a total per metric, " \
             "so this cannot prove that this one event was counted."

    NOT_CHARGED = "The subscription's plan has no charge on this metric, so the event is stored but not billed."
    NOT_IN_USAGE = "The metric does not appear in the subscription's current usage, so this event does not seem " \
                   "to be billed yet. Check the plan's charges and the metric's filters."
    NO_UNITS = "Current usage shows 0 units for this metric, so this event does not seem to be counted. Check the " \
               "metric's filters and the property it aggregates against the event's properties."

    read_only "Trace usage event"
    description <<~TEXT.squish
      Traces one usage event by its transaction ID: whether Lago received it (code, subscription,
      timestamp, properties), which billable metric its code matches, and whether the subscription's
      current usage shows units for that metric. Use it for "did my event arrive and get billed?".
      Best effort: usage is a total per metric, so it cannot prove this exact event was counted, and
      events outside the current billing period are not checked against usage.
    TEXT
    input_schema(
      properties: {
        transaction_id: { type: "string", minLength: 1, description: "The event's transaction ID" }
      },
      required: ["transaction_id"]
    )

    class << self
      private

      def execute(lago:, transaction_id:)
        event = lago.event(transaction_id)
        metric = lago.billable_metrics.find { |candidate| candidate["code"] == event["code"] }
        verdict = metric ? usage_verdict(lago, event) : no_metric_verdict(event)

        ToolResult.new(text: render(event, metric, verdict),
                       data: { found: true, event:, billable_metric: metric, usage_check: verdict })
      rescue LagoApi::Error::NotFound
        ToolResult.new(text: not_found(transaction_id), data: { found: false, transaction_id: })
      end

      def not_found(transaction_id)
        "Lago has no event with transaction ID #{transaction_id} in this environment. It may not have been " \
          "sent, may have been sent to another environment, or may have been rejected when it was sent."
      end

      def no_metric_verdict(event)
        { status: "no_metric",
          summary: "No billable metric has the code #{event["code"]} (among the first 100 read), so this event " \
                   "cannot be billed. Check the code the sender uses." }
      end

      def usage_verdict(lago, event)
        subscription = lago.subscription(event["external_subscription_id"])
        usage = lago.current_usage(external_customer_id: subscription.fetch("external_customer_id"),
                                   external_subscription_id: event["external_subscription_id"])
        compare(event, usage, plan_metric_codes(subscription))
      rescue *USAGE_UNAVAILABLE => e
        { status: "unchecked", summary: "Usage could not be checked: no active subscription " \
                                        "#{event["external_subscription_id"]} or no usage from Lago (#{e.message})" }
      end

      # The metric codes the plan charges, or nil when Lago did not include the plan's charges.
      def plan_metric_codes(subscription)
        charges = subscription.dig("plan", "charges")
        charges&.pluck("billable_metric_code")
      end

      def compare(event, usage, plan_codes)
        period = "#{Formatting.date(usage["from_datetime"])} to #{Formatting.date(usage["to_datetime"])}"
        unless in_period?(event["timestamp"], usage)
          return { status: "outside_period", summary: "The event's timestamp is outside the current period " \
                                                      "(#{period}), so current usage was not checked." }
        end

        charge = Array(usage["charges_usage"]).find { |entry| entry.dig("billable_metric", "code") == event["code"] }
        return missing_from_usage(event, plan_codes) unless charge
        return { status: "no_units", summary: NO_UNITS } if charge["units"].to_d.zero?

        usage_found(charge, usage["currency"], period)
      end

      def missing_from_usage(event, plan_codes)
        return { status: "not_charged", summary: NOT_CHARGED } if plan_codes&.exclude?(event["code"])

        { status: "not_in_usage", summary: NOT_IN_USAGE }
      end

      def usage_found(charge, currency, period)
        { status: "usage_found", units: charge["units"], amount_cents: charge["amount_cents"],
          summary: "Current usage (#{period}) shows #{charge["units"]} unit(s) for this metric, " \
                   "#{Formatting.money(charge["amount_cents"], currency)} so far." }
      end

      def in_period?(timestamp, usage)
        time = Time.zone.parse(timestamp.to_s)
        from = Time.zone.parse(usage["from_datetime"].to_s)
        to = Time.zone.parse(usage["to_datetime"].to_s)
        time.present? && from.present? && to.present? && time.between?(from, to)
      end

      def render(event, metric, verdict)
        metric_line = metric ? "#{metric["name"]} (#{metric["code"]}, #{metric["aggregation_type"]})" : "none"
        <<~TEXT.chomp
          Event #{event["transaction_id"]} was received by Lago.
          - Code: #{event["code"]} · matching metric: #{metric_line}
          - Subscription: #{event["external_subscription_id"]}#{" (not linked to a Lago subscription)" if event["lago_subscription_id"].blank?}
          - Timestamp: #{event["timestamp"]} · received #{event["created_at"] || "-"}
          - Properties: #{event["properties"].to_json}
          #{verdict[:summary]}

          #{LIMITS}
        TEXT
      end
    end
  end
end
