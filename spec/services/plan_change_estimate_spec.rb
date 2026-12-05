# frozen_string_literal: true

require "rails_helper"

RSpec.describe PlanChangeEstimate do
  let(:basic) { described_class::Fee.new(code: "basic", amount_cents: 10_000, currency: "EUR", interval: "monthly") }

  def fee(**overrides)
    basic.with(code: "other", **overrides)
  end

  def estimate(target, current: basic, period_start: Date.new(2026, 12, 1), period_end: Date.new(2026, 12, 31),
               today: Date.new(2026, 12, 15))
    described_class.new(current:, target:, period_start:, period_end:, today:).call
  end

  it "prorates an upgrade over the remaining days, as in Lago's guide (EUR 100 to 200, 17 of 31 days)" do
    expect(estimate(fee(amount_cents: 20_000))).to eq(
      kind: "upgrade", prorated: true, total_days: 31, remaining_days: 17, prorated_difference_cents: 5_484
    )
  end

  it "treats an equal yearly fee as an upgrade, and a lower one as a downgrade at period end" do
    expect(estimate(fee(amount_cents: 120_000, interval: "yearly"))).to include(kind: "upgrade", prorated: false,
                                                                                reason: /different intervals/)
    expect(estimate(fee(amount_cents: 2_000, interval: "weekly"))).to eq(kind: "downgrade",
                                                                         applies_on: Date.new(2026, 12, 31))
  end

  it "gives no figure for the same plan, another currency or an unknown interval" do
    expect(estimate(basic)).to eq(kind: "same_plan")
    expect(estimate(fee(currency: "USD"))).to include(kind: "not_comparable", reason: /currencies/)
    expect(estimate(fee(interval: nil))).to include(kind: "not_comparable", reason: /interval/)
  end

  it "gives no figure when a fee or currency is missing" do
    expect(estimate(fee(amount_cents: nil))).to include(kind: "not_comparable", reason: /fee or currency/)
    expect(estimate(fee(amount_cents: 20_000), current: basic.with(currency: nil))).to include(kind: "not_comparable")
  end

  it "reads a subscription's own fee first, then its plan's" do
    plan = { "amount_cents" => 4_900, "amount_currency" => "EUR", "interval" => "monthly" }

    expect(described_class::Fee.of_subscription({ "plan_code" => "pro", "plan" => plan }))
      .to have_attributes(amount_cents: 4_900, currency: "EUR", interval: "monthly")
    expect(described_class::Fee.of_subscription({ "plan_amount_cents" => 3_000, "plan_amount_currency" => "USD" }))
      .to have_attributes(amount_cents: 3_000, currency: "USD", interval: nil)
  end

  it "gives no prorated figure without a billing period, and never counts days outside it" do
    expect(estimate(fee(amount_cents: 20_000), period_start: nil)).to include(prorated: false, reason: /period/)
    expect(estimate(fee(amount_cents: 20_000), today: Date.new(2027, 1, 5))).to include(remaining_days: 0,
                                                                                        prorated_difference_cents: 0)
  end
end
