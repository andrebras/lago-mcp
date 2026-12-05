# frozen_string_literal: true

module LagoApi
  module Endpoints
    # A customer's prepaid credit (wallets) and applied coupons. Read-only: GET requests through the client's `get`.
    module Credits
      def wallets(external_customer_id:)
        get("wallets", external_customer_id:, per_page: Client::MAX_PER_PAGE).fetch("wallets")
      end

      def applied_coupons(external_customer_id:, status: nil)
        get("applied_coupons", external_customer_id:, status:, per_page: Client::MAX_PER_PAGE).fetch("applied_coupons")
      end
    end
  end
end
