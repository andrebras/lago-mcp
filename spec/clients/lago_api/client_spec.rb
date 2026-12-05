# frozen_string_literal: true

require "rails_helper"

RSpec.describe LagoApi::Client do
  subject(:client) { lago_client }

  describe "read-only guarantee" do
    let(:read_methods) do
      %i[
        customer customers current_usage projected_usage customer_portal_url
        subscriptions subscription
        invoice invoices invoice_pages credit_notes credit_note_pages
        wallets wallet wallet_transaction_count applied_coupons wallet_pages applied_coupon_pages
        activity_logs
        plans plan add_ons coupons coupon billable_metrics taxes
        mrr gross_revenue invoiced_usage overdue_balance invoice_collection
        webhook_endpoints
        event
      ]
    end

    # Every public method defined by the client or by a module only the client includes (anything Object does not
    # already have in its ancestry). Asking each module, rather than subtracting Object's method names, also
    # catches a client method that reuses an Object method name.
    def self.exposed_methods
      (described_class.ancestors - Object.ancestors).flat_map { |mod| mod.public_instance_methods(false) }.uniq
    end

    it "exposes no method beyond the listed read methods, whichever module defines it" do
      expect(self.class.exposed_methods).to match_array(read_methods)
    end

    # Calls each public method, with 1 for every required argument, against a stub that accepts any HTTP verb and
    # records the verbs it receives. The stub body is empty, so the method's own fetch raises KeyError after the
    # request; any other error (bad arguments, a request that was never sent) fails the example.
    exposed_methods.each do |name|
      it "sends only GET requests from ##{name}" do
        verbs = []
        stub_request(:any, %r{\Ahttps://lago\.test/}).to_return do |request|
          verbs << request.method
          { body: "{}", headers: { "Content-Type" => "application/json" } }
        end
        arguments = client.method(name).parameters
        positional_count = arguments.count { |type, _| type == :req }
        keywords = arguments.filter_map { |type, key| [key, 1] if type == :keyreq }.to_h

        expect { client.public_send(name, *Array.new(positional_count, 1), **keywords) }.to raise_error(KeyError)
        expect(verbs.uniq).to eq([:get]) # at least one request, and every one a GET
      end
    end
  end

  describe "revenue analytics" do
    it "sends currency, months and customer as Lago query parameters" do
      stub = stub_lago(
        "analytics/gross_revenue",
        query: { "currency" => "EUR", "months" => "6", "external_customer_id" => "acme" },
        body: { gross_revenues: [{ "month" => "2026-11-01T00:00:00.000Z", "amount_cents" => 100 }] }
      )

      expect(client.gross_revenue(currency: "EUR", months: 6, external_customer_id: "acme").size).to eq(1)
      expect(stub).to have_been_requested
    end

    it "reads MRR and invoiced usage without filters" do
      stub_lago("analytics/mrr", query: {}, body: { mrrs: [] })
      stub_lago("analytics/invoiced_usage", query: {}, body: { invoiced_usages: [] })

      expect([client.mrr, client.invoiced_usage]).to eq([[], []])
    end
  end

  describe "receivables analytics" do
    it "sends currency, months and customer as Lago query parameters" do
      stub = stub_lago(
        "analytics/overdue_balance",
        query: { "currency" => "EUR", "months" => "6", "external_customer_id" => "acme" },
        body: { overdue_balances: [{ "month" => "2026-11-01T00:00:00.000Z", "amount_cents" => 100 }] }
      )

      expect(client.overdue_balance(currency: "EUR", months: 6, external_customer_id: "acme").size).to eq(1)
      expect(stub).to have_been_requested
    end

    it "reads invoice collection without filters" do
      stub_lago("analytics/invoice_collection", query: {}, body: { invoice_collections: [] })

      expect(client.invoice_collection).to eq([])
    end
  end

  describe "paged lists" do
    it "filters invoices by status and issuing date" do
      stub = stub_lago(
        "invoices",
        query: { "status" => "finalized", "issuing_date_from" => "2026-11-01", "issuing_date_to" => "2026-11-30",
                 "page" => "1", "per_page" => "100" },
        body: { invoices: [invoice_payload] }
      )

      result = client.invoice_pages(max_pages: 1, status: "finalized", issuing_date_from: "2026-11-01",
                                    issuing_date_to: "2026-11-30")

      expect(result.records.size).to eq(1)
      expect(stub).to have_been_requested
    end

    def page_body(key, records, next_page:, total_count:)
      { key => records, meta: { next_page:, total_count: } }
    end

    it "follows Lago's pages and stops at the last one" do
      stub_lago("wallets", query: { "page" => "1", "per_page" => "100" },
                           body: page_body(:wallets, [{ "lago_id" => "w1" }], next_page: 2, total_count: 2))
      stub_lago("wallets", query: { "page" => "2", "per_page" => "100" },
                           body: page_body(:wallets, [{ "lago_id" => "w2" }], next_page: nil, total_count: 2))

      expect(client.wallet_pages(max_pages: 5)).to have_attributes(
        records: [{ "lago_id" => "w1" }, { "lago_id" => "w2" }], total_count: 2, capped: false
      )
    end

    it "says when it stopped before the last page" do
      stub = stub_lago("applied_coupons", query: { "status" => "active", "page" => "1", "per_page" => "100" },
                                          body: page_body(:applied_coupons, [{}], next_page: 2, total_count: 150))

      result = client.applied_coupon_pages(max_pages: 1, status: "active")

      expect(result).to have_attributes(total_count: 150, capped: true)
      expect(stub).to have_been_requested.once
    end

    it "filters credit notes by issuing date, and counts records when Lago sends no meta" do
      stub = stub_lago(
        "credit_notes",
        query: { "issuing_date_from" => "2026-11-01", "issuing_date_to" => "2026-11-30", "page" => "1",
                 "per_page" => "100" },
        body: { credit_notes: [{}] }
      )

      result = client.credit_note_pages(max_pages: 2, issuing_date_from: "2026-11-01", issuing_date_to: "2026-11-30")

      expect(result).to have_attributes(records: [{}], total_count: 1, capped: false)
      expect(stub).to have_been_requested
    end
  end

  describe ".from_config" do
    it "builds a client from Rails configuration" do
      expect(described_class.from_config).to be_a(described_class)
    end

    it "refuses to start without an API key" do
      config = ActiveSupport::OrderedOptions.new.merge!(api_key: "", api_url: LagoHelpers::BASE_URL)

      expect { described_class.from_config(config) }.to raise_error(ArgumentError, /LAGO_API_KEY/)
    end
  end

  describe "#customer" do
    it "sends the API key and returns the customer" do
      stub = stub_lago("customers/acme", body: { customer: customer_payload })
      stub.with(headers: { "Authorization" => "Bearer test-api-key" })

      expect(client.customer("acme")).to include("external_id" => "acme", "name" => "Acme Inc")
      expect(stub).to have_been_requested
    end

    it "escapes external IDs" do
      stub = stub_lago("customers/acme%2Feu", body: { customer: customer_payload(external_id: "acme/eu") })

      client.customer("acme/eu")

      expect(stub).to have_been_requested
    end
  end

  describe "#subscriptions" do
    it "sends filters as Lago query parameters and drops empty ones" do
      stub = stub_lago(
        "subscriptions",
        query: { "external_customer_id" => "acme", "status" => %w[active pending], "per_page" => "100" },
        body: { subscriptions: [subscription_payload] }
      )

      expect(client.subscriptions(external_customer_id: "acme", status: %w[active pending]).size).to eq(1)
      expect(stub).to have_been_requested
    end
  end

  describe "#activity_logs" do
    it "filters by customer and start date, without a page size" do
      stub = stub_lago(
        "activity_logs",
        query: { "external_customer_id" => "acme", "from_date" => "2026-11-01" },
        body: { activity_logs: [{ "activity_type" => "invoice.drafted" }] }
      )

      expect(client.activity_logs(external_customer_id: "acme", from_date: "2026-11-01").size).to eq(1)
      expect(stub).to have_been_requested
    end
  end

  describe "#invoices" do
    it "sends the billing health filters as Lago query parameters" do
      stub = stub_lago(
        "invoices",
        query: { "payment_overdue" => "true", "payment_status" => "failed", "issuing_date_from" => "2026-11-01",
                 "per_page" => "100" },
        body: { invoices: [invoice_payload] }
      )

      client.invoices(payment_overdue: true, payment_status: "failed", issuing_date_from: "2026-11-01")

      expect(stub).to have_been_requested
    end

    it "refuses filters Lago does not know, instead of sending them" do
      expect { client.invoices(overdue: true) }.to raise_error(ArgumentError, /overdue/)
    end
  end

  describe "#wallet_transaction_count" do
    it "reads the total from Lago's pagination metadata" do
      stub_lago("wallets/w-1/wallet_transactions", query: { "transaction_type" => "inbound", "per_page" => "1" },
                                                   body: { wallet_transactions: [], meta: { total_count: 3 } })

      expect(client.wallet_transaction_count("w-1")).to eq(3)
    end
  end

  describe "#wallet and #coupon" do
    it "fetch one object each" do
      stub_lago("wallets/w-1", body: { wallet: { "lago_id" => "w-1" } })
      stub_lago("coupons/spring", body: { coupon: { "code" => "spring" } })

      expect(client.wallet("w-1")).to eq("lago_id" => "w-1")
      expect(client.coupon("spring")).to eq("code" => "spring")
    end
  end

  describe "#plan" do
    it "fetches one plan by its code" do
      stub_lago("plans/pro%20yearly", body: { plan: { "code" => "pro yearly" } })

      expect(client.plan("pro yearly")).to eq("code" => "pro yearly")
    end
  end

  describe "error handling" do
    {
      404 => LagoApi::Error::NotFound,
      401 => LagoApi::Error::Unauthorized,
      403 => LagoApi::Error::Unauthorized,
      422 => LagoApi::Error::RequestFailed,
      429 => LagoApi::Error::RateLimited,
      500 => LagoApi::Error::Unavailable
    }.each do |status, error_class|
      it "raises #{error_class.name.demodulize} on HTTP #{status}" do
        stub_lago("customers/acme", status:, body: { error: "nope" })

        expect { client.customer("acme") }.to raise_error(error_class) { |error| expect(error.status).to eq(status) }
      end
    end

    it "raises Unavailable on timeouts" do
      stub_request(:get, "#{LagoHelpers::BASE_URL}customers/acme").to_timeout

      expect { client.customer("acme") }.to raise_error(LagoApi::Error::Unavailable)
    end

    it "never puts the API key in error messages" do
      stub_lago("customers/acme", status: 401, body: {})

      expect { client.customer("acme") }.to(raise_error do |error|
        expect(error.message).not_to include("test-api-key")
      end)
    end
  end

  describe "retries" do
    it "retries transient failures before giving up" do
      stub_request(:get, "#{LagoHelpers::BASE_URL}customers/acme")
        .to_return({ status: 503 }, { status: 200, body: { customer: customer_payload }.to_json,
                                      headers: { "Content-Type" => "application/json" } })

      expect(lago_client(retries: 1).customer("acme")).to include("external_id" => "acme")
    end
  end
end
