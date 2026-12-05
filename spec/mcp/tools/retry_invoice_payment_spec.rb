# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::RetryInvoicePayment do
  let(:invoice_id) { invoice_payload["lago_id"] }

  def preview
    call_write_tool(described_class, invoice_id:)
  end

  before { stub_lago("invoices/#{invoice_id}", body: { invoice: invoice_payload(payment_status: "failed") }) }

  it "is not marked as destructive" do
    expect(described_class.annotations.to_h).to include(readOnlyHint: false, destructiveHint: false)
  end

  it "previews the retry without writing" do
    text = text_of(preview)

    expect(text).to include("payment failed\nChange: ask the customer's payment provider to charge EUR 123.00")
    expect(a_write_request).not_to have_been_made
  end

  it "refuses a paid invoice" do
    stub_lago("invoices/#{invoice_id}", body: { invoice: invoice_payload })

    expect(text_of(preview)).to include("Only finalized, unpaid invoices")
  end

  it "retries the payment after confirmation" do
    write = stub_request(:post, "#{LagoHelpers::BASE_URL}invoices/#{invoice_id}/retry_payment").to_return(status: 200)

    response = apply_preview(preview)

    expect(text_of(response)).to include("Lago is retrying the payment of invoice #{invoice_id}")
    expect(write).to have_been_requested
  end

  it "audits the invoice ID" do
    allow(AuditLog).to receive(:record)

    preview

    expect(AuditLog).to have_received(:record)
      .with(hash_including(summary: "retry payment of invoice #{invoice_id}"), redact: [])
  end
end
