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
