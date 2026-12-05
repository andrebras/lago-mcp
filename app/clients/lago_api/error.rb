# frozen_string_literal: true

module LagoApi
  # Base class for every failure talking to the Lago API. Messages are safe to show to users:
  # they never include the API key or raw response bodies.
  class Error < StandardError
    # The requested object does not exist in this Lago environment (HTTP 404).
    class NotFound < Error; end

    # The API key is missing, invalid or lacks permission (HTTP 401/403).
    class Unauthorized < Error; end

    # Lago rate-limited us and retries did not help (HTTP 429).
    class RateLimited < Error; end

    # Lago is unreachable, timed out or failed (network errors, HTTP 5xx).
    class Unavailable < Error; end

    # Lago rejected the request (other HTTP 4xx, for example an invalid filter).
    class RequestFailed < Error; end
  end
end
