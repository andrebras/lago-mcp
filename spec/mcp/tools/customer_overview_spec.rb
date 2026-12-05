# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::CustomerOverview do
  before do
    stub_lago("customers/acme", body: { customer: customer_payload })
    stub_lago("subscriptions", body: { subscriptions: [subscription_payload] })
    stub_lago("wallets", body: {
                wallets: [
                  { "name" => "Prepaid", "status" => "active", "balance_cents" => 5_000, "currency" => "EUR",
                    "credits_balance" => "50.0" },
                  { "name" => "Old", "status" => "terminated", "balance_cents" => 0, "currency" => "EUR" }
                ]
              })
    stub_lago("applied_coupons", body: { applied_coupons: [] })
    stub_lago("invoices", query: hash_including("per_page" => "5"), body: { invoices: [invoice_payload] })
    stub_lago("invoices", query: hash_including("status" => "finalized"), body: {
                invoices: [
                  invoice_payload(payment_status: "pending", total_amount_cents: 12_300),
                  invoice_payload(payment_status: "failed", total_amount_cents: 1_000),
                  invoice_payload(payment_status: "succeeded", total_amount_cents: 99_999)
                ]
              })
  end

  it "summarises the customer's billing state" do
    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("Customer: Acme Inc (external_id: acme)", "pro_monthly · active · billed calendar")
    expect(text).to include("Prepaid: EUR 50.00")
    expect(text).not_to include("Old:")
    expect(text).to include("Unpaid balance: EUR 133.00 across 2 invoice(s)")
  end

  it "returns the same snapshot as structured content" do
    response = call_tool(described_class, external_customer_id: "acme")

    expect(response.structured_content).to include(environment: "TEST")
    expect(response.structured_content[:unpaid_invoices].size).to eq(2)
  end
end
