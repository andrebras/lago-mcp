# frozen_string_literal: true

module LagoApi
  module Endpoints
    # The organization's webhook endpoints (where Lago sends its webhooks). Read-only: GET requests through the
    # client's `get`.
    module Webhooks
      # Lago lists at most 10 endpoints per organization, without their signing keys. No page parameters: Lago's
      # docs disagree on whether this endpoint accepts them, and the default page (100) holds them all.
      def webhook_endpoints
        get("webhook_endpoints").fetch("webhook_endpoints")
      end
    end
  end
end
