# frozen_string_literal: true

require "faraday"
require "faraday/retry"

module LagoApi
  # The HTTP side of LagoApi::Client: the Faraday connection, error translation and path escaping.
  # Private helpers only; every public, read-only method stays in the client itself.
  module HttpPlumbing
    RETRY_STATUSES = [429, 500, 502, 503, 504].freeze

    private

    # Ordered from most to least specific: Faraday::TimeoutError is a Faraday::ServerError.
    def translate(error, path)
      case error
      when Faraday::ResourceNotFound then Error::NotFound.new("Lago has no object at #{path}.")
      when Faraday::UnauthorizedError, Faraday::ForbiddenError
        Error::Unauthorized.new("Lago refused the API key. Check LAGO_API_KEY and its permissions.")
      when Faraday::TooManyRequestsError then Error::RateLimited.new("Lago rate limit reached. Try again shortly.")
      when Faraday::ClientError
        Error::RequestFailed.new("Lago rejected the request to #{path} (HTTP #{status_of(error)}).")
      else Error::Unavailable.new("Lago is unavailable (#{error.class.name.demodulize}). Try again shortly.")
      end
    end

    def status_of(error)
      error.response&.dig(:status) || "no status"
    end

    def escape(value)
      ERB::Util.url_encode(value.to_s)
    end

    # Middleware order matters: raise_error wraps retry, so errors are raised only after retries run out.
    def build_connection(api_key:, base_url:, timeout:, retries:)
      Faraday.new(
        url: base_url,
        headers: { "Authorization" => "Bearer #{api_key}", "User-Agent" => "lago-mcp/#{LagoMcp::VERSION}" },
        request: { timeout:, open_timeout: timeout }
      ) do |faraday|
        faraday.response :raise_error
        faraday.request :retry, max: retries, interval: 0.5, backoff_factor: 2, retry_statuses: RETRY_STATUSES
        faraday.response :json
      end
    end
  end
end
