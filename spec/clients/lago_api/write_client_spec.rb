# frozen_string_literal: true

require "rails_helper"

RSpec.describe LagoApi::WriteClient do
  subject(:client) { write_client }

  describe "allowed write endpoints" do
    # Every Lago write lago-mcp can make is listed here. Adding one needs a deliberate change to this list.
    it "exposes exactly the reviewed write endpoints" do
      expect(described_class.public_instance_methods(false)).to contain_exactly(
        :change_plan, :terminate_subscription, :void_invoice, :retry_invoice_payment, :create_credit_note,
        :apply_coupon, :top_up_wallet
      )
    end
  end

  describe "customer credit endpoints" do
    it "applies a coupon with its own settings" do
      stub = stub_lago_write(:post, "applied_coupons", body: { applied_coupon: { "coupon_code" => "spring" } })
             .with(body: { applied_coupon: { external_customer_id: "acme", coupon_code: "spring" } }.to_json)

      expect(client.apply_coupon(external_customer_id: "acme", coupon_code: "spring")).to eq("coupon_code" => "spring")
      expect(stub).to have_been_requested
    end

    it "tops up a wallet with credits as strings" do
      stub = stub_lago_write(:post, "wallet_transactions", body: { wallet_transactions: [] })
             .with(body: { wallet_transaction: { wallet_id: "w-1", paid_credits: "10", granted_credits: "0" } }.to_json)

      expect(client.top_up_wallet(wallet_id: "w-1", paid_credits: "10", granted_credits: "0")).to eq([])
      expect(stub).to have_been_requested
    end
  end

  describe "invoice endpoints" do
    it "voids an invoice without a body, so Lago creates no credit note" do
      stub = stub_lago_write(:post, "invoices/inv-1/void", body: { invoice: invoice_payload(status: "voided") })
             .with { |request| request.body.blank? }

      expect(client.void_invoice("inv-1")).to include("status" => "voided")
      expect(stub).to have_been_requested
    end

    it "retries an invoice payment" do
      stub = stub_request(:post, "#{LagoHelpers::BASE_URL}invoices/inv-1/retry_payment").to_return(status: 200)

      client.retry_invoice_payment("inv-1")

      expect(stub).to have_been_requested
    end

    it "creates a credit note" do
      body = { credit_note: { invoice_id: "inv-1", reason: "other", items: [{ fee_id: "fee-1", amount_cents: 100 }],
                              credit_amount_cents: 123, refund_amount_cents: 0 } }
      stub = stub_lago_write(:post, "credit_notes", body: { credit_note: { "number" => "CN-1" } })
             .with(body: body.to_json)

      expect(client.create_credit_note(**body[:credit_note])).to eq("number" => "CN-1")
      expect(stub).to have_been_requested
    end
  end

  describe "#change_plan" do
    it "assigns the new plan to the existing subscription" do
      stub = stub_lago_write(:post, "subscriptions", body: { subscription: subscription_payload })
             .with(body: { subscription: { external_customer_id: "acme", external_id: "acme-pro",
                                           plan_code: "pro_yearly" } }.to_json)

      client.change_plan(external_customer_id: "acme", external_id: "acme-pro", plan_code: "pro_yearly")

      expect(stub).to have_been_requested
    end
  end

  describe "#terminate_subscription" do
    it "terminates the active subscription" do
      stub = stub_lago_write(:delete, "subscriptions/acme%2Fpro", body: { subscription: subscription_payload })

      client.terminate_subscription("acme/pro")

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

  describe "requests" do
    it "sends JSON bodies with the API key" do
      stub = stub_lago_write(:post, "things", body: { thing: { "id" => 1 } })
             .with(body: { thing: { name: "x" } }.to_json, headers: { "Authorization" => "Bearer test-api-key" })

      expect(client.send(:post, "things", { thing: { name: "x" } })).to eq("thing" => { "id" => 1 })
      expect(stub).to have_been_requested
    end

    it "sends DELETE parameters in the query string" do
      stub = stub_request(:delete, "#{LagoHelpers::BASE_URL}things/1").with(query: { "status" => "active" })
                                                                      .to_return(status: 200, body: "{}")

      client.send(:delete, "things/1", { status: "active", ignored: nil })

      expect(stub).to have_been_requested
    end

    it "never retries, even on a server error" do
      stub = stub_lago_write(:post, "things", status: 503, body: {})

      expect { client.send(:post, "things") }.to raise_error(LagoApi::Error::Unavailable)
      expect(stub).to have_been_requested.once
    end

    it "says the outcome is unknown on a timeout" do
      stub_request(:post, "#{LagoHelpers::BASE_URL}things").to_timeout

      expect { client.send(:post, "things") }.to raise_error(described_class::OutcomeUnknown, /may or may not/)
    end
  end
end
