# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::CustomerOverview do
  let(:usage) do
    { "from_datetime" => "2026-12-01T00:00:00Z", "to_datetime" => "2026-12-31T23:59:59Z",
      "currency" => "EUR", "amount_cents" => 2_500, "charges_usage" => [] }
  end

  before do
    stub_lago("customers/acme", body: { customer: customer_payload })
    stub_lago("subscriptions", body: { subscriptions: [subscription_payload] })
    stub_lago("customers/acme/current_usage", body: { customer_usage: usage })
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

  it "shows current usage for each active subscription" do
    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("Current usage this billing period (before tax):\n" \
                            "- acme-pro: EUR 25.00 (2026-12-01 to 2026-12-31)")
  end

  it "skips pending subscriptions and caps the usage calls" do
    subscriptions = Array.new(6) { |i| subscription_payload(external_id: "acme-#{i}") }
    stub_lago("subscriptions", body: { subscriptions: subscriptions + [subscription_payload(status: "pending")] })

    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("(before tax, shown for 5 of 6 subscriptions)")
    expect(a_request(:get, %r{customers/acme/current_usage})).to have_been_made.times(5)
  end

  it "marks usage as unavailable when Lago fails for one subscription" do
    stub_lago("customers/acme/current_usage", status: 500, body: {})

    response = call_tool(described_class, external_customer_id: "acme")

    expect(response).not_to be_error
    expect(text_of(response)).to include("- acme-pro: usage unavailable")
  end

  it "says so when there is no active subscription" do
    stub_lago("subscriptions", body: { subscriptions: [subscription_payload(status: "pending")] })

    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("Current usage this billing period (before tax): none")
  end
end
