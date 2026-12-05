# frozen_string_literal: true

module LagoApi
  # Read-only client for the Lago REST API (https://getlago.com/docs/api-reference).
  #
  # It deliberately exposes GET requests only: there is no code path that can create, change or
  # delete billing data, whatever permissions the API key has. Responses are plain hashes.
  class Client
    include HttpPlumbing

    DEFAULT_TIMEOUT = 10
    MAX_PER_PAGE = 100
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

    def billable_metrics
      get("billable_metrics", per_page: MAX_PER_PAGE).fetch("billable_metrics")
    end

    def taxes
      get("taxes", per_page: MAX_PER_PAGE).fetch("taxes")
    end

    # Revenue analytics: one row per month (and currency). Lago refreshes them once a day, around midnight UTC.
    # MRR and invoiced usage are premium features; Lago answers 403 without a premium licence.
    def mrr(currency: nil, months: nil)
      get("analytics/mrr", currency:, months:).fetch("mrrs")
    end

    def gross_revenue(currency: nil, months: nil, external_customer_id: nil)
      get("analytics/gross_revenue", currency:, months:, external_customer_id:).fetch("gross_revenues")
    end

    def invoiced_usage(currency: nil, months: nil)
      get("analytics/invoiced_usage", currency:, months:).fetch("invoiced_usages")
    end

    # Receivables analytics: one row per month (and currency). Lago refreshes them once a day, around midnight UTC.
    # Invoice collection is a premium feature; Lago answers 403 without a premium licence.
    def overdue_balance(currency: nil, months: nil, external_customer_id: nil)
      get("analytics/overdue_balance", currency:, months:, external_customer_id:).fetch("overdue_balances")
    end

    def invoice_collection(currency: nil, months: nil)
      get("analytics/invoice_collection", currency:, months:).fetch("invoice_collections")
    end

    private

    attr_reader :connection

    def get(path, params = {})
      connection.get(path, params.compact).body
    rescue Faraday::Error => e
      raise translate(e, path)
    end
  end
end
