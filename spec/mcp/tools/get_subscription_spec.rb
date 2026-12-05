# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::GetSubscription do
  let(:full_subscription) do
    subscription_payload(
      subscription_at: "2025-03-01T00:00:00Z",
      plan_amount_cents: 4_900,
      plan_amount_currency: "EUR",
      plan: { "code" => "pro_monthly", "name" => "Pro", "interval" => "monthly" },
      trial_ended_at: "2025-03-15T00:00:00Z",
      current_billing_period_started_at: "2026-12-01T00:00:00Z",
      current_billing_period_ending_at: "2026-12-31T23:59:59Z",
      next_plan_code: "basic",
      downgrade_plan_date: "2026-12-31"
    )
  end

  it "shows the subscription in full" do
    stub_lago("subscriptions/acme-pro", body: { subscription: full_subscription })

    text = text_of(call_tool(described_class, external_id: "acme-pro"))

    expect(text).to eq(<<~TEXT.chomp)
      [TEST] Subscription acme-pro (active) · customer acme
      Plan: pro_monthly (Pro) · monthly · EUR 49.00 base fee
      Billing: calendar · current period 2026-12-01 to 2026-12-31
      Dates: subscribed 2025-03-01 · started 2025-03-01 · ends - · terminated -
      Trial ended 2025-03-15
      Pending plan change: to basic on 2026-12-31
    TEXT
  end

  it "passes the status to Lago and falls back to the plan object" do
    sub = subscription_payload(
      status: "terminated", plan_code: nil, billing_time: nil, terminated_at: "2026-10-31T00:00:00Z",
      plan: { "code" => "pro_monthly", "amount_cents" => 4_900, "amount_currency" => "EUR" }
    )
    stub = stub_lago("subscriptions/acme-pro", query: { "status" => "terminated" }, body: { subscription: sub })

    text = text_of(call_tool(described_class, external_id: "acme-pro", status: "terminated"))

    expect(stub).to have_been_requested
    expect(text).to include("Plan: pro_monthly · - · EUR 49.00 base fee\nBilling: -\n")
    expect(text).to end_with("terminated 2026-10-31")
  end

  it "copes with a subscription without a plan object" do
    stub_lago("subscriptions/acme-pro", body: { subscription: subscription_payload })

    text = text_of(call_tool(described_class, external_id: "acme-pro"))

    expect(text).to include("Plan: pro_monthly · - · n/a base fee")
  end

  it "reports a missing subscription" do
    stub_lago("subscriptions/nope", status: 404, body: {})

    response = call_tool(described_class, external_id: "nope")

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("Lago has no object at subscriptions/nope")
  end
end
