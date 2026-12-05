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

      # A link to the customer's Lago portal. It is a GET, but the portal lets whoever holds the link change the
      # customer's details and top up wallets, so Lago needs write permission on customers for it. Only the
      # write-mode customer_portal_link tool calls this.
      def customer_portal_url(external_id)
        get("customers/#{escape(external_id)}/portal_url").fetch("customer").fetch("portal_url")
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
