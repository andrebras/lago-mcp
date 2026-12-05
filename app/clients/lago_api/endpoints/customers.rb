# frozen_string_literal: true

module LagoApi
  module Endpoints
    # Customers and their usage in the current billing period. Read-only: GET requests through the client's `get`.
    module Customers
      def customer(external_id)
        get("customers/#{escape(external_id)}").fetch("customer")
      end

      def customers(search_term: nil, page: nil, per_page: Client::MAX_PER_PAGE)
        get("customers", search_term:, page:, per_page:).fetch("customers")
      end

      def current_usage(external_customer_id:, external_subscription_id:)
        path = "customers/#{escape(external_customer_id)}/current_usage"
        get(path, external_subscription_id:).fetch("customer_usage")
      end

      # Lago's estimate of the usage at the end of the current billing period, from usage so far.
      def projected_usage(external_customer_id:, external_subscription_id:)
        path = "customers/#{escape(external_customer_id)}/projected_usage"
        get(path, external_subscription_id:).fetch("customer_projected_usage")
      end
    end
  end
end
