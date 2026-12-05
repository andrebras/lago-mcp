# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::IssueCreditNote do
  let(:invoice_id) { invoice_payload["lago_id"] }
  let(:items) { [{ fee_id: "fee-1", amount_cents: 1_000 }] }
  let(:invoice) do
    invoice_payload(fees: [{ "lago_id" => "fee-1", "item" => { "name" => "Pro plan" }, "amount_cents" => 10_000 }])
  end
  let(:estimate) do
    { "currency" => "EUR", "sub_total_excluding_taxes_amount_cents" => 1_000, "taxes_amount_cents" => 230,
      "max_creditable_amount_cents" => 12_300, "max_refundable_amount_cents" => 12_300,
      "items" => [{ "lago_fee_id" => "fee-1", "amount_cents" => 1_000 }] }
  end

  def preview(**arguments)
    call_write_tool(described_class, invoice_id:, reason: "order_change", items:, **arguments)
  end

  def stub_estimate(body = estimate, status: 200)
    stub_lago_write(:post, "credit_notes/estimate", status:, body: { estimated_credit_note: body })
  end

  before { stub_lago("invoices/#{invoice_id}", body: { invoice: }) }

  it "previews the credit note with Lago's estimate, making no write other than the estimate" do
    stub_estimate

    expect(text_of(preview(refund_amount_cents: 230))).to include(<<~TEXT.chomp)
      Credit note (reason: order_change):
      - Pro plan (fee fee-1): EUR 10.00
      Excluding tax EUR 10.00 · tax EUR 2.30 · total EUR 12.30 (estimated by Lago)
      Refund to the payment method: EUR 2.30 · credit to the customer's balance: EUR 10.00
    TEXT
    expect(a_write_request(estimate: "credit_notes/estimate")).not_to have_been_made
  end

  it "issues the credit note after confirmation, splitting the total into credit and refund" do
    stub_estimate
    write = stub_lago_write(:post, "credit_notes", body: { credit_note: {
                              "number" => "CN-1", "currency" => "EUR", "total_amount_cents" => 1_230,
                              "credit_amount_cents" => 1_000, "refund_amount_cents" => 230
                            } })

    response = apply_preview(preview(refund_amount_cents: 230))

    expect(text_of(response))
      .to eq("[TEST] Done. Credit note CN-1: total EUR 12.30, credit EUR 10.00, refund EUR 2.30.")
    expect(write.with(body: hash_including("credit_note" => hash_including(
      "invoice_id" => invoice_id, "reason" => "order_change", "credit_amount_cents" => 1_000,
      "refund_amount_cents" => 230, "items" => [{ "fee_id" => "fee-1", "amount_cents" => 1_000 }]
    )))).to have_been_requested
  end

  it "refuses a second credit note from the same preview once Lago's limits changed" do
    stub_estimate
    response = preview
    stub_estimate(estimate.merge("max_creditable_amount_cents" => 11_070))

    expect(text_of(apply_preview(response))).to include("changed since the preview")
  end

  it "refuses more than Lago allows on the invoice" do
    stub_estimate(estimate.merge("max_creditable_amount_cents" => 1_000))

    expect(text_of(preview)).to include("more than Lago allows on this invoice (EUR 10.00)")
  end

  it "refuses a refund larger than the total" do
    stub_estimate

    expect(text_of(preview(refund_amount_cents: 5_000))).to include("The refund is more than")
  end

  it "does not preview or issue anything when Lago cannot estimate" do
    stub_estimate({}, status: 405)

    response = preview

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("could not estimate this credit note", "HTTP 405")
  end

  it "names unknown fees generically" do
    stub_lago("invoices/#{invoice_id}", body: { invoice: invoice_payload })
    stub_estimate

    expect(text_of(preview)).to include("- Fee (fee fee-1): EUR 10.00")
  end
end
