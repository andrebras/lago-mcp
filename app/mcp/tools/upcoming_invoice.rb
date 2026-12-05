# frozen_string_literal: true

module Tools
  # An estimate of the customer's next invoice, built from plan fees and usage (read-only: no invoice preview).
  class UpcomingInvoice < BaseTool
    # Assumption: Lago's docs do not say whether projected usage depends on the Lago plan, or which error it
    # returns when it is unavailable. These errors mean "no projection"; the reason is kept in the data.
    PROJECTION_UNAVAILABLE = [LagoApi::Error::NotFound, LagoApi::Error::Unauthorized,
                              LagoApi::Error::RequestFailed].freeze
    NOT_INCLUDED = "Not included: taxes, coupons, credit notes, prepaid credits, proration, minimum " \
                   "commitments, fixed charges other than the plan fee, pending plan changes, and plans whose " \
                   "fee and usage are billed on different schedules."

    read_only "Upcoming invoice (estimate)"
    description <<~TEXT.squish
      An ESTIMATE of what the customer's next invoice will look like, per active subscription (up to 5):
      billing period, base plan fee, usage charges so far, Lago's projected usage for the full period
      (when available; this may depend on the Lago plan) and an estimated total before tax. Use it for
      "what will Acme pay next?". It is not Lago's invoice preview: taxes, coupons, credits and proration
      are not included.
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", minLength: 1, description: "The customer's external ID" }
      },
      required: ["external_customer_id"]
    )

    class << self
      private

      def execute(lago:, external_customer_id:)
        estimates = ActiveSubscriptions.of(lago, external_customer_id).map do |sub|
          estimate(lago, external_customer_id, sub)
        end

        ToolResult.new(text: render(external_customer_id, estimates), data: { external_customer_id:, estimates: })
      end

      def estimate(lago, external_customer_id, sub)
        ids = { external_customer_id:, external_subscription_id: sub.fetch("external_id") }
        usage = lago.current_usage(**ids)
        projected, skipped = projection(lago, ids)
        base = sub["plan_amount_cents"]
        {
          external_subscription_id: ids[:external_subscription_id], plan_code: sub["plan_code"],
          currency: usage["currency"] || sub["plan_amount_currency"],
          from_datetime: usage["from_datetime"], to_datetime: usage["to_datetime"],
          plan_amount_cents: base, usage_amount_cents: usage["amount_cents"].to_i,
          projected_usage_amount_cents: projected, projection_unavailable_reason: skipped,
          estimated_total_cents: base.to_i + (projected || usage["amount_cents"].to_i)
        }
      end

      def projection(lago, ids)
        [lago.projected_usage(**ids)["projected_amount_cents"], nil]
      rescue *PROJECTION_UNAVAILABLE => e
        [nil, e.message]
      end

      def render(external_customer_id, estimates)
        return "#{external_customer_id} has no active subscriptions." if estimates.empty?

        "Estimate only, before tax. #{NOT_INCLUDED}\n\n#{estimates.map { |e| render_estimate(e) }.join("\n\n")}"
      end

      def render_estimate(est)
        money = ->(cents) { Formatting.money(cents, est[:currency]) }
        projected = est[:projected_usage_amount_cents]
        <<~TEXT.chomp
          Subscription #{est[:external_subscription_id]} (plan #{est[:plan_code]}), period \
          #{Formatting.date(est[:from_datetime])} to #{Formatting.date(est[:to_datetime])}:
          - Base plan fee: #{money.call(est[:plan_amount_cents])}
          - Usage so far: #{money.call(est[:usage_amount_cents])}
          - Projected usage for the period: #{projected ? money.call(projected) : "not available"}
          - Estimated total (#{basis(est)}): #{money.call(est[:estimated_total_cents])}
        TEXT
      end

      def basis(est)
        usage = est[:projected_usage_amount_cents] ? "projected usage" : "usage so far, no projection available"
        [("plan fee" if est[:plan_amount_cents]), usage].compact.join(" + ")
      end
    end
  end
end
