# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::ExplainInvoice do
  let(:invoice) do
    invoice_payload(
      coupons_amount_cents: 500,
      fees: [
        fee_payload(name: "Pro plan", type: "subscription", units: "1.0", amount_cents: 8_000),
        fee_payload(name: "API calls", type: "charge", units: "2000.0", amount_cents: 2_500)
      ],
      applied_taxes: [{ "tax_name" => "VAT PT", "tax_rate" => 23.0, "amount_cents" => 2_300 }]
    )
  end

  it "explains an invoice found by its Lago ID" do
    stub_lago("invoices/#{invoice['lago_id']}", body: { invoice: })

    text = text_of(call_tool(described_class, invoice: invoice["lago_id"]))

    expect(text).to include("Invoice ACM-202611-001 (subscription) for Acme Inc")
    expect(text).to include("- API calls [charge]: 2000.0 unit(s) → EUR 25.00")
    expect(text).to include("- Coupons: -EUR 5.00", "- VAT PT (23.0%): EUR 23.00")
    expect(text).to include("Total: EUR 123.00")
  end

  it "finds an invoice by its number" do
    stub_lago("invoices", query: hash_including("search_term" => "ACM-202611-001"), body: { invoices: [invoice] })
    stub_lago("invoices/#{invoice['lago_id']}", body: { invoice: })

    response = call_tool(described_class, invoice: "ACM-202611-001")

    expect(response.structured_content[:invoice]).to include("number" => "ACM-202611-001")
  end

  it "reports an unknown invoice number as a tool error" do
    stub_lago("invoices", body: { invoices: [] })

    response = call_tool(described_class, invoice: "NOPE-1")

    expect(response).to be_error
    expect(text_of(response)).to include("No invoice numbered NOPE-1")
  end
end
