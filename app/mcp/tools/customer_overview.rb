# frozen_string_literal: true

module Tools
  # One snapshot of a customer's billing state.
  class CustomerOverview < BaseTool
    RECENT_INVOICES = 5
    UNPAID_PAYMENT_STATUSES = %w[pending failed].freeze

    read_only "Customer overview"
    description <<~TEXT.squish
      Billing snapshot for one customer: details, active and pending subscriptions, usage accrued so far in the
      current period for each active subscription (up to 5), active wallets and coupons, recent invoices and the
      unpaid balance. Needs the customer's external ID (use find_customer to get it).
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
        snapshot = fetch_snapshot(lago, external_customer_id)

        ToolResult.new(text: CustomerOverviewPresenter.new(snapshot).to_text, data: snapshot)
      end

      def fetch_snapshot(lago, id)
        customer = lago.customer(id)
        subscriptions = lago.subscriptions(external_customer_id: id, status: %w[active pending])
        {
          customer:,
          subscriptions:,
          current_usage: current_usage(lago, id, subscriptions),
          wallets: lago.wallets(external_customer_id: id).select { |wallet| wallet["status"] == "active" },
          coupons: lago.applied_coupons(external_customer_id: id, status: "active"),
          recent_invoices: lago.invoices(external_customer_id: id, per_page: RECENT_INVOICES).first(RECENT_INVOICES),
          unpaid_invoices: unpaid_invoices(lago, id)
        }
      end

      # One usage call per active subscription, capped like the current_usage tool. A failed call marks that
      # subscription's usage as unavailable (nil) instead of failing the whole overview.
      def current_usage(lago, id, subscriptions)
        active = subscriptions.select { |sub| sub["status"] == "active" }
        entries = active.first(CurrentUsage::MAX_SUBSCRIPTIONS).map do |sub|
          { external_subscription_id: sub["external_id"], usage: usage_or_nil(lago, id, sub["external_id"]) }
        end
        { active_subscriptions: active.size, entries: }
      end

      def usage_or_nil(lago, external_customer_id, external_subscription_id)
        lago.current_usage(external_customer_id:, external_subscription_id:)
      rescue LagoApi::Error
        nil
      end

      # Based on the latest finalized invoices (one page); filtered here so the result is exact.
      def unpaid_invoices(lago, id)
        lago.invoices(external_customer_id: id, status: "finalized").select do |invoice|
          invoice["status"] == "finalized" && UNPAID_PAYMENT_STATUSES.include?(invoice["payment_status"])
        end
      end
    end
  end
end
