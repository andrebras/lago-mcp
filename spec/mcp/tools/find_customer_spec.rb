# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::FindCustomer do
  it "returns the customer whose external ID matches exactly" do
    stub_lago("customers/acme", body: { customer: customer_payload })

    response = call_tool(described_class, query: "acme")

    expect(text_of(response)).to start_with("[TEST] 1 customer(s) match \"acme\"")
    expect(response.structured_content[:customers].first).to include("external_id" => "acme")
  end

  it "falls back to matching names and emails" do
    stub_lago("customers/Acme", status: 404, body: {})
    globex = customer_payload(external_id: "globex", name: "Globex", email: "a@g.test")
    stub_lago("customers", body: { customers: [customer_payload, globex] })

    response = call_tool(described_class, query: "Acme")

    expect(response.structured_content[:customers].pluck("external_id")).to eq(["acme"])
  end

  describe "by Lago ID" do
    let(:lago_id) { customer_payload["lago_id"] }
    let(:others) { Array.new(100) { |i| customer_payload(lago_id: "other-#{i}", external_id: "c#{i}") } }

    before do
      stub_lago("customers/#{lago_id}", status: 404, body: {})
      stub_lago("customers", query: hash_including("search_term" => lago_id), body: { customers: [] })
    end

    it "finds the customer by reading the customer list page by page" do
      stub_lago("customers", query: { "page" => "1", "per_page" => "100" }, body: { customers: others })
      stub_lago("customers", query: { "page" => "2", "per_page" => "100" }, body: { customers: [customer_payload] })

      response = call_tool(described_class, query: lago_id)

      expect(response.structured_content[:customers].pluck("external_id")).to eq(["acme"])
    end

    it "stops at the last page and says how far it looked" do
      stub_lago("customers", query: { "page" => "1", "per_page" => "100" }, body: { customers: others.first(3) })

      text = text_of(call_tool(described_class, query: lago_id))

      expect(text).to include("checked against the first 1000 customers only")
      expect(a_request(:get, /customers\?page=2/)).not_to have_been_made
    end

    it "reads at most ten pages" do
      stub_lago("customers", query: hash_including("page"), body: { customers: others })

      call_tool(described_class, query: lago_id)

      expect(a_request(:get, /customers\?page=/)).to have_been_made.times(10)
    end
  end

  it "says so when nothing matches" do
    stub_lago("customers/nobody", status: 404, body: {})
    stub_lago("customers", body: { customers: [] })

    expect(text_of(call_tool(described_class, query: "nobody"))).to eq("[TEST] No customers match \"nobody\".")
  end

  it "keeps the search text out of the audit log" do
    stub_lago("customers/acme", body: { customer: customer_payload })
    allow(Rails.logger).to receive(:info)

    call_tool(described_class, query: "acme")

    expect(Rails.logger).to have_received(:info).with(a_string_including('"query":"[redacted]"')).once
  end

  it "turns Lago failures into tool errors" do
    stub_lago("customers/acme", status: 401, body: {})

    response = call_tool(described_class, query: "acme")

    expect(response).to be_error
    expect(text_of(response)).to include("Lago refused the API key")
  end
end
