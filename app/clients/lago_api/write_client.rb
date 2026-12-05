# frozen_string_literal: true

require "faraday"

module LagoApi
  # The only code that changes billing data in Lago. It is built only in write mode (LAGO_MCP_WRITE=true) and
  # only apply_change uses it, after a person confirmed a preview. Each public method is one Lago write
  # endpoint, and a spec lists them all, so a new one cannot slip in unnoticed.
  #
  # Unlike the read client it never retries: a write that timed out may still have happened in Lago, and
  # sending it again could make the change twice.
  class WriteClient
    DEFAULT_TIMEOUT = 20

    # Raised when Lago did not answer (timeout, dropped connection): the change may or may not have been made.
    class OutcomeUnknown < Error; end

    def self.from_config(config = Rails.configuration.x.lago)
      raise ArgumentError, "LAGO_API_KEY is not set" if config.api_key.blank?

      new(api_key: config.api_key, base_url: config.api_url)
    end

    def initialize(api_key:, base_url:, timeout: DEFAULT_TIMEOUT)
      @connection = build_connection(api_key:, base_url:, timeout:)
    end

    # POST /subscriptions with an existing external_id: Lago upgrades or downgrades that subscription.
    def change_plan(external_customer_id:, external_id:, plan_code:)
      post("subscriptions", { subscription: { external_customer_id:, external_id:, plan_code: } })
        .fetch("subscription")
    end

    # DELETE /subscriptions/:external_id terminates the active subscription (Lago keeps it, as terminated).
    def terminate_subscription(external_id)
      delete("subscriptions/#{escape(external_id)}").fetch("subscription")
    end

    # POST /invoices/:lago_id/void without a body: Lago only voids a finalized invoice that is not paid, and
    # creates no credit note.
    def void_invoice(lago_id)
      post("invoices/#{escape(lago_id)}/void").fetch("invoice")
    end

    # POST /invoices/:lago_id/retry_payment asks the customer's payment provider to collect the invoice again.
    def retry_invoice_payment(lago_id)
      post("invoices/#{escape(lago_id)}/retry_payment")
    end

    # POST /credit_notes. items: [{ fee_id:, amount_cents: }], excluding taxes; the credit and refund amounts
    # include taxes and together make the credit note's total.
    def create_credit_note(invoice_id:, reason:, items:, credit_amount_cents:, refund_amount_cents:)
      body = { credit_note: { invoice_id:, reason:, items:, credit_amount_cents:, refund_amount_cents: } }
      post("credit_notes", body).fetch("credit_note")
    end

    # POST /applied_coupons with the coupon's own amount, frequency and duration.
    def apply_coupon(external_customer_id:, coupon_code:)
      post("applied_coupons", { applied_coupon: { external_customer_id:, coupon_code: } }).fetch("applied_coupon")
    end

    # POST /wallet_transactions. Credits are numeric strings, as Lago's schema asks; nil ones are left out.
    def top_up_wallet(wallet_id:, paid_credits: nil, granted_credits: nil)
      body = { wallet_transaction: { wallet_id:, paid_credits:, granted_credits: }.compact }
      post("wallet_transactions", body).fetch("wallet_transactions")
    end

    private

    attr_reader :connection

    def post(path, body = nil)
      send_request(path) { connection.post(path, body) }
    end

    def delete(path, params = {})
      send_request(path) { connection.delete(path, params.compact) }
    end

    # A connection can drop after Lago received the request, so a dropped connection is not a safe failure either.
    def send_request(path)
      yield.body
    rescue Faraday::TimeoutError, Faraday::ConnectionFailed
      raise OutcomeUnknown, "Lago did not answer, so the change may or may not have been made. " \
                            "Check in Lago before trying again."
    rescue Faraday::Error => e
      raise Error.from_faraday(e, path)
    end

    def escape(value)
      ERB::Util.url_encode(value.to_s)
    end

    def build_connection(api_key:, base_url:, timeout:)
      Faraday.new(
        url: base_url,
        headers: { "Authorization" => "Bearer #{api_key}", "User-Agent" => "lago-mcp/#{LagoMcp::VERSION}" },
        request: { timeout:, open_timeout: timeout }
      ) do |faraday|
        faraday.request :json
        faraday.response :raise_error
        faraday.response :json
      end
    end
  end
end
