# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::PreviewPlanChange do
  include ActiveSupport::Testing::TimeHelpers

  let(:subscription) do
    subscription_payload(
      plan_amount_cents: 10_000, plan_amount_currency: "EUR",
      plan: { "code" => "pro_monthly", "interval" => "monthly", "pay_in_advance" => true },
      current_billing_period_started_at: "2026-12-01T00:00:00Z",
      current_billing_period_ending_at: "2026-12-31T23:59:59Z"
    )
  end
  let(:enterprise) do
    { "code" => "enterprise", "amount_cents" => 20_000, "amount_currency" => "EUR", "interval" => "monthly" }
  end

  before { travel_to(Time.utc(2026, 12, 15, 9)) }

  def stub_change(subscription: self.subscription, target: enterprise)
    stub_lago("subscriptions", body: { subscriptions: [subscription] })
    stub_lago("subscriptions/acme-pro", body: { subscription: })
    stub_lago("plans/#{target["code"]}", body: { plan: target })
  end

  def preview(**arguments)
    call_tool(described_class, external_customer_id: "acme", target_plan_code: "enterprise", **arguments)
  end

  it "estimates a prorated upgrade for the rest of the period" do
    stub_change

    response = preview
    text = text_of(response)

    expect(text).to include(
      "Estimate only, before tax. Subscription acme-pro: pro_monthly (EUR 100.00 per monthly) to enterprise " \
      "(EUR 200.00 per monthly). Billing: calendar, current period 2026-12-01 to 2026-12-31.",
      "For the remaining 17 of 31 days, the fixed fee difference this period is about EUR 54.84.",
      "paid in advance, so Lago would credit the unused days", "Not included: usage charges"
    )
    expect(response.structured_content[:estimate]).to include(kind: "upgrade", prorated_difference_cents: 5_484)
  end

  it "explains the timing for a plan paid in arrears, and a pending change" do
    stub_change(subscription: subscription.merge("plan" => subscription["plan"].merge("pay_in_advance" => false),
                                                 "next_plan_code" => "basic", "downgrade_plan_date" => "2026-12-31"))

    expect(text_of(preview)).to include("paid in arrears", "a change to basic is already pending (on 2026-12-31)")
  end

  it "explains a downgrade, an upgrade it cannot prorate, the same plan and other currencies" do
    stub_change(target: enterprise.merge("code" => "small", "amount_cents" => 5_000))
    expect(text_of(preview(target_plan_code: "small")))
      .to include("This is a downgrade", "From then on the fixed fee is EUR 50.00 per monthly")

    stub_change(target: enterprise.merge("interval" => "yearly", "amount_cents" => 200_000))
    expect(text_of(preview)).to include("No prorated figure: the plans bill on different intervals.")

    stub_change(target: enterprise.merge("code" => "pro_monthly"))
    expect(text_of(preview(target_plan_code: "pro_monthly"))).to include("already on pro_monthly")

    stub_change(target: enterprise.merge("amount_currency" => "USD"))
    expect(text_of(preview)).to include("No estimate: the plans are in different currencies.")
  end

  it "uses the subscription it is given, and refuses one of another customer" do
    stub = stub_lago("subscriptions/other", body: { subscription: subscription.merge("external_id" => "other") })
    stub_lago("plans/enterprise", body: { plan: enterprise })
    expect(text_of(preview(external_subscription_id: "other"))).to include("Subscription other:")
    expect(stub).to have_been_requested

    stub_lago("subscriptions/theirs", body: { subscription: subscription.merge("external_customer_id" => "globex") })
    expect(preview(external_subscription_id: "theirs").error?).to be(true)
  end

  it "asks which subscription when there are several, and says when there is none" do
    stub_lago("subscriptions", body: { subscriptions: [subscription, subscription.merge("external_id" => "acme-2")] })
    expect(text_of(preview)).to include("several active subscriptions (acme-pro, acme-2)")

    stub_lago("subscriptions", body: { subscriptions: [] })
    response = preview
    expect(text_of(response)).to include("acme has no active subscription to change.")
    expect(response.structured_content[:active_subscription_ids]).to eq([])
  end
end
