# frozen_string_literal: true

module LagoApi
  module Endpoints
    # Lago's analytics: one row per month (and currency). Lago refreshes them once a day, around midnight UTC.
    # Read-only: GET requests through the client's `get`.
    module Analytics
      # MRR and invoiced usage are premium features; Lago answers 403 without a premium licence.
      def mrr(currency: nil, months: nil)
        get("analytics/mrr", currency:, months:).fetch("mrrs")
      end

      def gross_revenue(currency: nil, months: nil, external_customer_id: nil)
        get("analytics/gross_revenue", currency:, months:, external_customer_id:).fetch("gross_revenues")
      end

      def invoiced_usage(currency: nil, months: nil)
        get("analytics/invoiced_usage", currency:, months:).fetch("invoiced_usages")
      end

      def overdue_balance(currency: nil, months: nil, external_customer_id: nil)
        get("analytics/overdue_balance", currency:, months:, external_customer_id:).fetch("overdue_balances")
      end

      # Invoice collection is a premium feature; Lago answers 403 without a premium licence.
      def invoice_collection(currency: nil, months: nil)
        get("analytics/invoice_collection", currency:, months:).fetch("invoice_collections")
      end
    end
  end
end
