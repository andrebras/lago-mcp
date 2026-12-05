# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::Receivables do
  def entry(month, amount_cents, currency = "EUR", **extra)
    { "month" => "#{month}-01T00:00:00.000Z", "amount_cents" => amount_cents, "currency" => currency }
      .merge(extra.stringify_keys)
  end

  def collection_entry(month, status, count, amount_cents)
    entry(month, amount_cents, payment_status: status, invoices_count: count)
  end

  context "when both analytics endpoints answer" do
    before do
      stub_lago("analytics/overdue_balance", query: {}, body: { overdue_balances: [
                  entry("2026-10", 1_000, lago_invoice_ids: %w[inv-1], billing_entity_id: "be-1"),
                  entry("2026-10", 500, lago_invoice_ids: %w[inv-2 inv-3], billing_entity_id: "be-2"),
                  entry("2026-11", 200, "USD", lago_invoice_ids: %w[inv-4])
                ] })
      stub_lago("analytics/invoice_collection", query: { "months" => "12" }, body: { invoice_collections: [
                  { "month" => "2026-10-01T00:00:00.000Z", "payment_status" => nil, "currency" => nil,
                    "invoices_count" => 0, "amount_cents" => 0 },
                  collection_entry("2026-11", "succeeded", 9, 9_000), collection_entry("2026-11", "pending", 1, 1_000)
                ] })
    end

    it "sums the overdue balance of every due date per month and currency, with totals per currency" do
      response = call_tool(described_class)
      overdue = response.structured_content[:overdue_balance]

      expect(text_of(response)).to include("every due date):\n- due 2026-10 · EUR 15.00 (3 invoice(s))")
      expect(text_of(response)).to include("Total overdue: EUR 15.00, USD 2.00")
      expect(overdue.first).to include(month: "2026-10", currency: "EUR", amount_cents: 1_500, invoices_count: 3)
      expect(text_of(response)).to include("refreshes analytics once a day, around midnight UTC")
    end

    it "shows invoice collection by payment status with the share collected" do
      response = call_tool(described_class)
      row = response.structured_content[:invoice_collection].sole

      expect(text_of(response)).to include(
        "- 2026-11 · EUR · succeeded EUR 90.00 (9) · pending EUR 10.00 (1) · failed EUR 0.00 (0) · 90.0% collected"
      )
      expect(row[:by_payment_status]["failed"]).to eq(invoices_count: 0, amount_cents: 0)
    end
  end

  it "keeps the overdue balance when invoice collection is refused, and filters only the overdue balance" do
    overdue = stub_lago("analytics/overdue_balance", query: { "months" => "3", "external_customer_id" => "acme" },
                                                     body: { overdue_balances: [] })
    stub_lago("analytics/invoice_collection", query: { "months" => "3" }, status: 403, body: {})

    response = call_tool(described_class, months: 3, external_customer_id: "acme")

    expect(text_of(response)).to include("Overdue balance (due in the last 3 month(s)): none")
    expect(text_of(response)).to include("- Invoice collection: Lago refused the API key", "premium licence")
    expect(text_of(response)).to include("customer acme (overdue balance only")
    expect(overdue).to have_been_requested
  end

  it "does not blame the licence when the overdue balance is rejected" do
    stub_lago("analytics/overdue_balance", status: 422, body: {})
    stub_lago("analytics/invoice_collection", body: { invoice_collections: [] })

    response = call_tool(described_class)

    expect(text_of(response)).to include("Invoice collection, last 12 month(s): no finalized invoices")
    expect(text_of(response)).to match(/- Overdue balance: Lago rejected the request .* \(HTTP 422\)\.\n/)
    expect(response.structured_content[:overdue_balance]).to be_nil
  end

  it "answers with an error when neither section is available" do
    stub_lago("analytics/overdue_balance", status: 401, body: {})
    stub_lago("analytics/invoice_collection", status: 405, body: {})

    response = call_tool(described_class)

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("Overdue balance: Lago refused", "Invoice collection: Lago rejected")
  end
end
