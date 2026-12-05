# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::VoidInvoice do
  let(:invoice_id) { invoice_payload["lago_id"] }
  let(:unpaid) { invoice_payload(payment_status: "pending") }

  def preview
    call_write_tool(described_class, invoice_id:)
  end

  it "is marked as destructive" do
    expect(described_class.annotations.to_h).to include(readOnlyHint: false, destructiveHint: true)
  end

  it "previews voiding an unpaid invoice without writing" do
    stub_lago("invoices/#{invoice_id}", body: { invoice: unpaid })

    expect(text_of(preview)).to start_with(<<~TEXT.chomp)
      [TEST] Invoice ACM-202611-001 · customer acme · issued 2026-11-01 · EUR 123.00 · finalized / payment pending
      Change: void it. The customer no longer owes EUR 123.00. No credit note is created.
      This cannot be undone.
    TEXT
    expect(a_write_request).not_to have_been_made
  end

  it "refuses a paid invoice" do
    stub_lago("invoices/#{invoice_id}", body: { invoice: invoice_payload })

    response = preview

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("only voids finalized invoices that are not paid")
  end

  it "voids the invoice after confirmation" do
    stub_lago("invoices/#{invoice_id}", body: { invoice: unpaid })
    write = stub_lago_write(:post, "invoices/#{invoice_id}/void", body: { invoice: unpaid.merge("status" => "voided") })

    response = apply_preview(preview)

    expect(text_of(response)).to eq("[TEST] Done. Invoice ACM-202611-001 is now voided.")
    expect(write).to have_been_requested
  end
end
