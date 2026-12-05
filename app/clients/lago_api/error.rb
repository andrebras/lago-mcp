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

    # The HTTP status Lago answered with, when there was an answer (for the audit log).
    attr_reader :status

    def initialize(message = nil, status: nil)
      super(message)
      @status = status
    end

    # Turns a Faraday failure on `path` into one of the errors above.
    # Ordered from most to least specific: Faraday::TimeoutError is a Faraday::ServerError.
    def self.from_faraday(error, path)
      status = error.response&.dig(:status)
      case error
      when Faraday::ResourceNotFound then NotFound.new("Lago has no object at #{path}.", status:)
      when Faraday::UnauthorizedError, Faraday::ForbiddenError
        Unauthorized.new("Lago refused the API key. Check LAGO_API_KEY and its permissions.", status:)
      when Faraday::TooManyRequestsError then RateLimited.new("Lago rate limit reached. Try again shortly.", status:)
      when Faraday::ClientError
        RequestFailed.new("Lago rejected the request to #{path} (HTTP #{status || "no status"}).", status:)
      else Unavailable.new("Lago is unavailable (#{error.class.name.demodulize}). Try again shortly.", status:)
      end
    end
  end
end
