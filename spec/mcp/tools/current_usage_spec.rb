# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::CurrentUsage do
  let(:usage) do
    {
      "from_datetime" => "2026-12-01T00:00:00Z",
      "to_datetime" => "2026-12-31T23:59:59Z",
      "currency" => "EUR",
      "amount_cents" => 2_500,
      "charges_usage" => [
        { "units" => "2000.0", "amount_cents" => 2_500,
          "billable_metric" => { "code" => "api", "name" => "API calls" } }
      ]
    }
  end

  it "reports usage for every active subscription" do
    stub_lago("subscriptions", body: { subscriptions: [subscription_payload] })
    stub_lago(
      "customers/acme/current_usage",
      query: { "external_subscription_id" => "acme-pro" },
      body: { customer_usage: usage }
    )

    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("Subscription acme-pro, 2026-12-01 to 2026-12-31: EUR 25.00 before tax")
    expect(text).to include("- API calls: 2000.0 unit(s) → EUR 25.00")
  end

  it "reports one subscription when asked" do
    stub_lago("customers/acme/current_usage", body: { customer_usage: usage.merge("charges_usage" => []) })

    text = text_of(call_tool(described_class, external_customer_id: "acme", external_subscription_id: "acme-pro"))

    expect(text).to include("- no usage yet")
  end

  it "says when there is nothing to report" do
    stub_lago("subscriptions", body: { subscriptions: [] })

    expect(text_of(call_tool(described_class, external_customer_id: "acme")))
      .to eq("[TEST] acme has no active subscriptions.")
  end
end
