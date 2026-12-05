# frozen_string_literal: true

require "rails_helper"

RSpec.describe LagoApi::EstimateClient do
  subject(:client) { estimate_client }

  # Every endpoint here must be documented by Lago as storing nothing. Adding one needs that check first.
  it "exposes exactly the reviewed estimate endpoints" do
    expect(described_class.public_instance_methods(false)).to contain_exactly(:credit_note_estimate)
  end

  it "builds a client from Rails configuration" do
    expect(described_class.from_config).to be_a(described_class)
  end

  it "refuses to start without an API key" do
    config = ActiveSupport::OrderedOptions.new.merge!(api_key: "", api_url: LagoHelpers::BASE_URL)

    expect { described_class.from_config(config) }.to raise_error(ArgumentError, /LAGO_API_KEY/)
  end

  describe "#credit_note_estimate" do
    let(:items) { [{ fee_id: "fee-1", amount_cents: 1_000 }] }

    it "asks Lago to estimate a credit note" do
      stub = stub_lago_write(:post, "credit_notes/estimate", body: { estimated_credit_note: { "currency" => "EUR" } })
             .with(body: { credit_note: { invoice_id: "inv-1", items: } }.to_json)

      expect(client.credit_note_estimate(invoice_id: "inv-1", items:)).to eq("currency" => "EUR")
      expect(stub).to have_been_requested
    end

    it "turns Lago failures into readable errors" do
      stub_lago_write(:post, "credit_notes/estimate", status: 405, body: { error: "Method Not Allowed" })

      expect { client.credit_note_estimate(invoice_id: "inv-1", items:) }
        .to raise_error(LagoApi::Error::RequestFailed, /HTTP 405/)
    end
  end
end
