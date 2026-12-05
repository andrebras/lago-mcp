# frozen_string_literal: true

module LagoApi
  module Endpoints
    # Subscriptions. Read-only: GET requests through the client's `get`.
    module Subscriptions
      def subscriptions(external_customer_id: nil, plan_code: nil, status: nil, page: nil,
                        per_page: Client::MAX_PER_PAGE)
        get("subscriptions", external_customer_id:, plan_code:, status:, page:, per_page:).fetch("subscriptions")
      end

      # Lago looks up active subscriptions unless a status is given (one external ID can have several terminated
      # ones).
      def subscription(external_id, status: nil)
        get("subscriptions/#{escape(external_id)}", status:).fetch("subscription")
      end
    end
  end
end
