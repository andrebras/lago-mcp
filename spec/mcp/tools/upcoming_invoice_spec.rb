# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::UpcomingInvoice do
  let(:usage) do
    { "from_datetime" => "2026-12-01T00:00:00Z", "to_datetime" => "2026-12-31T23:59:59Z",
      "currency" => "EUR", "amount_cents" => 2_500, "charges_usage" => [] }
  end

  before do
    stub_lago("subscriptions", query: hash_including("external_customer_id" => "acme"),
                               body: { subscriptions: [subscription_payload(plan_amount_cents: 4_900)] })
    stub_lago("customers/acme/current_usage", query: { "external_subscription_id" => "acme-pro" },
                                              body: { customer_usage: usage })
  end

  it "estimates the next invoice from the plan fee and projected usage" do
    projection = { customer_projected_usage: { "projected_amount_cents" => 6_000 } }
    stub_lago("customers/acme/projected_usage", query: { "external_subscription_id" => "acme-pro" }, body: projection)

    expect(text_of(call_tool(described_class, external_customer_id: "acme"))).to eq(<<~TEXT.chomp)
      [TEST] Estimate only, before tax. #{described_class::NOT_INCLUDED}

      Subscription acme-pro (plan pro_monthly), period 2026-12-01 to 2026-12-31:
      - Base plan fee: EUR 49.00
      - Usage so far: EUR 25.00
      - Projected usage for the period: EUR 60.00
      - Estimated total (plan fee + projected usage): EUR 109.00
    TEXT
  end

  it "falls back to usage so far when Lago has no projection" do
    stub_lago("customers/acme/projected_usage", status: 405, body: { code: "premium_integration_missing" })

    response = call_tool(described_class, external_customer_id: "acme")
    text = text_of(response)

    expect(text).to include("- Projected usage for the period: not available")
    expect(text).to include("- Estimated total (plan fee + usage so far, no projection available): EUR 74.00")
    expect(response.structured_content.dig(:estimates, 0, :projection_unavailable_reason)).to include("HTTP 405")
  end

  it "leaves the plan fee out of the total when Lago does not return it" do
    stub_lago("subscriptions", query: hash_including("external_customer_id" => "acme"),
                               body: { subscriptions: [subscription_payload] })
    stub_lago("customers/acme/projected_usage", status: 404, body: {})

    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("- Base plan fee: n/a")
    expect(text).to include("- Estimated total (usage so far, no projection available): EUR 25.00")
  end

  it "says when there is nothing to estimate" do
    stub_lago("subscriptions", query: hash_including("external_customer_id" => "bob"), body: { subscriptions: [] })

    expect(text_of(call_tool(described_class, external_customer_id: "bob")))
      .to eq("[TEST] bob has no active subscriptions.")
  end
end
