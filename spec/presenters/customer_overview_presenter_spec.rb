# frozen_string_literal: true

require "rails_helper"

RSpec.describe CustomerOverviewPresenter do
  def render(**snapshot)
    empty = { subscriptions: [], current_usage: { active_subscriptions: 0, entries: [] }, wallets: [], coupons: [],
              unpaid_invoices: [], recent_invoices: [] }
    described_class.new({ customer: customer_payload }.merge(empty, snapshot)).to_text
  end

  it "shows when a subscription ends" do
    text = render(subscriptions: [subscription_payload(ending_at: "2027-01-31T00:00:00Z")])

    expect(text).to include("started 2025-03-01, ends 2027-01-31")
  end

  it "shows percentage coupons as a rate and fixed coupons as the amount left" do
    text = render(coupons: [
                    { "coupon_name" => "Launch", "percentage_rate" => "10.0", "frequency" => "recurring" },
                    { "coupon_code" => "welcome", "amount_cents" => 2_000, "amount_cents_remaining" => 500,
                      "amount_currency" => "EUR" }
                  ])

    expect(text).to include("- Launch: 10.0% (recurring)", "- welcome: EUR 5.00 left (once)")
  end

  it "says none for empty sections" do
    expect(render).to include("Subscriptions (active and pending): none", "Unpaid balance: none")
  end
end
