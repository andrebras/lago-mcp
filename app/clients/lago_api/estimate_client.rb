# frozen_string_literal: true

require "faraday"

module LagoApi
  # Lago endpoints that take a POST request but only compute an answer and store nothing. Write tools use them
  # in previews, which must not change any data, so each one is checked against Lago's documentation before
  # it is added, and a spec lists them all. It is built only in write mode.
  #
  # - POST /credit_notes/estimate: "Computes the amounts and taxes without creating a credit note"
  #   (https://getlago.com/docs/api-reference/credit-notes/estimate). Premium feature; the API key needs the
  #   credit note write permission.
  class EstimateClient
    DEFAULT_TIMEOUT = 10

    def self.from_config(config = Rails.configuration.x.lago)
      raise ArgumentError, "LAGO_API_KEY is not set" if config.api_key.blank?

      new(api_key: config.api_key, base_url: config.api_url)
    end

    def initialize(api_key:, base_url:, timeout: DEFAULT_TIMEOUT)
      @connection = Faraday.new(
        url: base_url,
        headers: { "Authorization" => "Bearer #{api_key}", "User-Agent" => "lago-mcp/#{LagoMcp::VERSION}" },
        request: { timeout:, open_timeout: timeout }
      ) do |faraday|
        faraday.request :json
        faraday.response :raise_error
        faraday.response :json
      end
    end

    # items: [{ fee_id:, amount_cents: }], amounts excluding taxes.
    def credit_note_estimate(invoice_id:, items:)
      path = "credit_notes/estimate"
      @connection.post(path, { credit_note: { invoice_id:, items: } }).body.fetch("estimated_credit_note")
    rescue Faraday::Error => e
      raise Error.from_faraday(e, path)
    end
  end
end
