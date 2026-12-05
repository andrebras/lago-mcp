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
  let(:credit_note) do
    { "number" => "ACM-CN-001", "lago_invoice_id" => invoice["lago_id"], "reason" => "order_change",
      "credit_status" => "available", "refund_status" => nil, "total_amount_cents" => 1_000, "currency" => "EUR" }
  end

  before do
    stub_lago("invoices/#{invoice["lago_id"]}", body: { invoice: })
    stub_lago("credit_notes", body: { credit_notes: [credit_note] })
  end

  it "explains an invoice found by its Lago ID" do
    text = text_of(call_tool(described_class, invoice: invoice["lago_id"]))

    expect(text).to include("Invoice ACM-202611-001 (subscription) for Acme Inc")
    expect(text).to include("Usage charges (EUR 25.00):\n- API calls: 2000.0 unit(s) → EUR 25.00")
    expect(text).to include("- Coupons: -EUR 5.00", "- VAT PT (23.0%): EUR 23.00")
    expect(text).to include("Total: EUR 123.00")
  end

  it "lists the credit notes issued against the invoice" do
    other = credit_note.merge("number" => "ACM-CN-002", "lago_invoice_id" => "another-invoice")
    stub_lago("credit_notes",
              query: { "external_customer_id" => "acme", "invoice_number" => "ACM-202611-001", "per_page" => "100" },
              body: { credit_notes: [credit_note, other] })

    response = call_tool(described_class, invoice: invoice["lago_id"])

    expect(text_of(response)).to include("Credit notes:\n- ACM-CN-001 · reason order_change · credit available · " \
                                         "EUR 10.00")
    expect(text_of(response)).not_to include("ACM-CN-002")
    expect(response.structured_content[:credit_notes].pluck("number")).to eq(["ACM-CN-001"])
  end

  it "still explains the invoice when Lago cannot return its credit notes" do
    stub_lago("credit_notes", status: 403, body: {})

    response = call_tool(described_class, invoice: invoice["lago_id"])

    expect(response).not_to be_error
    expect(text_of(response)).to include("Credit notes: unavailable")
  end

  it "skips the credit note lookup for an invoice without a number" do
    unnumbered = invoice.merge("number" => nil)
    stub_lago("invoices/#{invoice["lago_id"]}", body: { invoice: unnumbered })

    text = text_of(call_tool(described_class, invoice: invoice["lago_id"]))

    expect(text).to include("Credit notes: none")
    expect(a_request(:get, /credit_notes/)).not_to have_been_made
  end

  it "finds an invoice by its number" do
    stub_lago("invoices", query: hash_including("search_term" => "ACM-202611-001"), body: { invoices: [invoice] })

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
