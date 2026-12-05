# frozen_string_literal: true

require "faraday"
require "faraday/retry"

module LagoApi
  # Read-only client for the Lago REST API (https://getlago.com/docs/api-reference).
  #
  # It deliberately exposes GET requests only: there is no code path that can create, change or
  # delete billing data, whatever permissions the API key has. Responses are plain hashes.
  class Client
    DEFAULT_TIMEOUT = 10
    MAX_PER_PAGE = 100
    RETRY_STATUSES = [429, 500, 502, 503, 504].freeze
    INVOICE_FILTERS = %i[
      external_customer_id status search_term issuing_date_from payment_status payment_overdue
    ].freeze

    # Builds a client from Rails configuration (see config/application.rb).
    def self.from_config(config = Rails.configuration.x.lago)
      raise ArgumentError, "LAGO_API_KEY is not set" if config.api_key.blank?

      new(api_key: config.api_key, base_url: config.api_url)
    end

    def initialize(api_key:, base_url:, timeout: DEFAULT_TIMEOUT, retries: 2)
      @connection = build_connection(api_key:, base_url:, timeout:, retries:)
    end

    def customer(external_id)
      get("customers/#{escape(external_id)}").fetch("customer")
    end

    def customers(search_term: nil, page: nil, per_page: MAX_PER_PAGE)
      get("customers", search_term:, page:, per_page:).fetch("customers")
    end

    def subscriptions(external_customer_id: nil, plan_code: nil, status: nil, per_page: MAX_PER_PAGE)
      get("subscriptions", external_customer_id:, plan_code:, status:, per_page:).fetch("subscriptions")
    end

    # Lago looks up active subscriptions unless a status is given (one external ID can have several terminated ones).
    def subscription(external_id, status: nil)
      get("subscriptions/#{escape(external_id)}", status:).fetch("subscription")
    end

    def invoice(lago_id)
      get("invoices/#{escape(lago_id)}").fetch("invoice")
    end

    # Filters are Lago's GET /invoices query parameters; nil values are left out of the request.
    def invoices(per_page: MAX_PER_PAGE, **filters)
      unknown = filters.keys - INVOICE_FILTERS
      raise ArgumentError, "Unknown invoice filter(s): #{unknown.join(", ")}" if unknown.any?

      get("invoices", filters.merge(per_page:)).fetch("invoices")
    end

    # invoice_number narrows the list to one invoice's credit notes (Lago filters on the related invoice number).
    def credit_notes(external_customer_id: nil, invoice_number: nil, per_page: MAX_PER_PAGE)
      get("credit_notes", external_customer_id:, invoice_number:, per_page:).fetch("credit_notes")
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

    def wallets(external_customer_id:)
      get("wallets", external_customer_id:, per_page: MAX_PER_PAGE).fetch("wallets")
    end

    def applied_coupons(external_customer_id:, status: nil)
      get("applied_coupons", external_customer_id:, status:, per_page: MAX_PER_PAGE).fetch("applied_coupons")
    end

    # Needs a Lago premium licence and the API key's activity_log read permission; Lago answers 403 otherwise.
    # No per_page: Lago's docs disagree on whether this endpoint accepts it, and the default page is 100.
    def activity_logs(external_customer_id:, from_date: nil)
      get("activity_logs", external_customer_id:, from_date:).fetch("activity_logs")
    end

    def plans
      get("plans", per_page: MAX_PER_PAGE).fetch("plans")
    end

    def add_ons
      get("add_ons", per_page: MAX_PER_PAGE).fetch("add_ons")
    end

    def coupons
      get("coupons", per_page: MAX_PER_PAGE).fetch("coupons")
    end

    private

    attr_reader :connection

    def get(path, params = {})
      connection.get(path, params.compact).body
    rescue Faraday::Error => e
      raise translate(e, path)
    end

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
