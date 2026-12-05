# frozen_string_literal: true

# Estimates what moving a subscription to another plan costs in the current billing period, following Lago's
# documented rules (https://getlago.com/docs/guide/subscriptions/upgrades-downgrades):
#
# * a change is an upgrade when the new plan's yearly fee is equal or higher, a downgrade otherwise;
# * an upgrade applies at once and both plans' fees are prorated by day over the current period;
# * a downgrade waits until the end of the current period, so this period's fee does not change.
#
# Plain arithmetic on two fixed fees; it calls nothing. Amounts are integer cents, dates are UTC.
class PlanChangeEstimate
  YEARLY_FACTOR = { "weekly" => 52, "monthly" => 12, "quarterly" => 4, "semiannual" => 2, "yearly" => 1 }.freeze

  # A plan's fixed fee as the estimate sees it.
  Fee = Data.define(:code, :amount_cents, :currency, :interval) do
    # The subscription's own fee (which includes any override), else its plan's catalog fee.
    def self.of_subscription(subscription)
      plan = subscription["plan"] || {}
      new(code: subscription["plan_code"], amount_cents: subscription["plan_amount_cents"] || plan["amount_cents"],
          currency: subscription["plan_amount_currency"] || plan["amount_currency"], interval: plan["interval"])
    end

    def self.of_plan(plan)
      new(code: plan["code"], amount_cents: plan["amount_cents"], currency: plan["amount_currency"],
          interval: plan["interval"])
    end

    def known?
      !amount_cents.nil? && currency.present?
    end

    def yearly_cents
      factor = YEARLY_FACTOR[interval]
      factor && (amount_cents.to_i * factor)
    end
  end

  def initialize(current:, target:, period_start:, period_end:, today:)
    @current = current
    @target = target
    @period_start = period_start
    @period_end = period_end
    @today = today
  end

  def call
    return { kind: "same_plan" } if current.code == target.code
    return { kind: "not_comparable", reason: "Lago did not return a plan's fee or currency" } unless fees_known?
    return { kind: "not_comparable", reason: "the plans are in different currencies" } if currency_differs?
    return { kind: "not_comparable", reason: "a plan has an unknown billing interval" } unless yearly_known?
    return { kind: "downgrade", applies_on: period_end } if target.yearly_cents < current.yearly_cents

    upgrade
  end

  private

  attr_reader :current, :target, :period_start, :period_end, :today

  def fees_known?
    current.known? && target.known?
  end

  def currency_differs?
    current.currency != target.currency
  end

  def yearly_known?
    current.yearly_cents && target.yearly_cents
  end

  def upgrade
    return { kind: "upgrade", prorated: false, reason: "the plans bill on different intervals" } if interval_differs?
    return { kind: "upgrade", prorated: false, reason: "Lago did not return the current billing period" } unless period?

    { kind: "upgrade", prorated: true, total_days:, remaining_days:,
      prorated_difference_cents: prorate(target.amount_cents.to_i - current.amount_cents.to_i) }
  end

  def interval_differs?
    current.interval != target.interval
  end

  def period?
    period_start && period_end && period_end >= period_start
  end

  def total_days
    (period_end - period_start).to_i + 1
  end

  # Days from today to the end of the period, both included (the day of the change counts for the new plan).
  def remaining_days
    ((period_end - today).to_i + 1).clamp(0, total_days)
  end

  def prorate(cents)
    (BigDecimal(cents) * remaining_days / total_days).round(0, BigDecimal::ROUND_HALF_UP).to_i
  end
end
