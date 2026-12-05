# frozen_string_literal: true

module LagoApi
  # Read-only client for the Lago REST API (https://getlago.com/docs/api-reference).
  #
  # It deliberately exposes GET requests only: there is no code path that can create, change or
  # delete billing data, whatever permissions the API key has. Responses are plain hashes.
  #
  # The read methods live in one module per area of the API (LagoApi::Endpoints); each calls the private `get`
  # below, the only method that sends a request.
  class Client
    include HttpPlumbing
    include Pagination
    include Endpoints::Customers
    include Endpoints::Subscriptions
    include Endpoints::Invoices
    include Endpoints::Credits
    include Endpoints::Catalog
    include Endpoints::Logs
    include Endpoints::Analytics
    include Endpoints::Webhooks
    include Endpoints::Events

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

    private

    attr_reader :connection

    def get(path, params = {})
      connection.get(path, params.compact).body
    rescue Faraday::Error => e
      raise Error.from_faraday(e, path)
    end
  end
end
