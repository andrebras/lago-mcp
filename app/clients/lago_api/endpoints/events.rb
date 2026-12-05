# frozen_string_literal: true

module LagoApi
  module Endpoints
    # Usage events received by Lago. Read-only: GET requests through the client's `get`.
    module Events
      # Lago returns only the first event it finds with this transaction ID (transaction IDs are unique per
      # subscription, not across the organization).
      def event(transaction_id)
        get("events/#{escape(transaction_id)}").fetch("event")
      end
    end
  end
end
