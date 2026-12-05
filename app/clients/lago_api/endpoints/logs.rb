# frozen_string_literal: true

module LagoApi
  module Endpoints
    # Lago's activity logs. Read-only: GET requests through the client's `get`.
    module Logs
      # Needs a Lago premium licence and the API key's activity_log read permission; Lago answers 403 otherwise.
      # No per_page: Lago's docs disagree on whether this endpoint accepts it, and the default page is 100.
      def activity_logs(external_customer_id:, from_date: nil)
        get("activity_logs", external_customer_id:, from_date:).fetch("activity_logs")
      end
    end
  end
end
