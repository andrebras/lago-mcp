# frozen_string_literal: true

module LagoApi
  module Endpoints
    # A customer's prepaid credit (wallets) and applied coupons. Read-only: GET requests through the client's `get`.
    module Credits
      def wallets(external_customer_id:)
        get("wallets", external_customer_id:, per_page: Client::MAX_PER_PAGE).fetch("wallets")
      end

      def wallet(lago_id)
        get("wallets/#{escape(lago_id)}").fetch("wallet")
      end

      # How many credits the wallet has received (inbound transactions): a top-up adds one, so the count shows
      # whether it happened, and spending credits does not change it. Lago's pagination metadata carries the
      # total; a response without it fails rather than counting as nil.
      def wallet_transaction_count(lago_id)
        path = "wallets/#{escape(lago_id)}/wallet_transactions"
        get(path, transaction_type: "inbound", per_page: 1).fetch("meta").fetch("total_count")
      end

      def applied_coupons(external_customer_id:, status: nil)
        get("applied_coupons", external_customer_id:, status:, per_page: Client::MAX_PER_PAGE).fetch("applied_coupons")
      end

      # Paged lists for organization-wide reports. Each reads at most max_pages pages of Client::MAX_PER_PAGE records.
      # Lago lists every wallet of the organization when no customer is given (on Lago versions that support it).
      def wallet_pages(max_pages:, external_customer_id: nil)
        get_pages("wallets", "wallets", { external_customer_id: }, max_pages)
      end

      def applied_coupon_pages(max_pages:, status: nil, external_customer_id: nil)
        get_pages("applied_coupons", "applied_coupons", { status:, external_customer_id: }, max_pages)
      end
    end
  end
end
