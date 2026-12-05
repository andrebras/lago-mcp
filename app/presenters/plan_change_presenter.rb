# frozen_string_literal: true

# Turns a PlanChangeEstimate result into text for people.
class PlanChangePresenter
  ASSUMPTIONS = "Assumptions: dates are UTC, the day of the change counts for the new plan, amounts are rounded to " \
                "the cent, and the current fee is the subscription's own plan amount (including any override)."
  TIMING = {
    true => "The current plan is paid in advance, so Lago would credit the unused days of the old plan (credit " \
            "note) and charge the new plan for the remaining days.",
    false => "The current plan is paid in arrears, so Lago would invoice the old plan's used days now and the new " \
             "plan's remaining days at the end of the period."
  }.freeze

  def initialize(subscription, target, estimate)
    @subscription = subscription
    @target = target
    @estimate = estimate
  end

  def to_text
    [header, verdict, pending, ASSUMPTIONS, Tools::PreviewPlanChange::EXCLUDED].compact.join("\n")
  end

  private

  attr_reader :subscription, :target, :estimate

  def header
    "Estimate only, before tax. Subscription #{subscription["external_id"]}: #{subscription["plan_code"]} " \
      "(#{current_fee}) to #{target["code"]} (#{target_fee}). Billing: #{subscription["billing_time"] || "-"}, " \
      "current period #{Formatting.date(subscription["current_billing_period_started_at"])} to " \
      "#{Formatting.date(subscription["current_billing_period_ending_at"])}."
  end

  def verdict
    case estimate[:kind]
    when "same_plan" then "The subscription is already on #{target["code"]}; nothing would change."
    when "not_comparable" then "No estimate: #{estimate[:reason]}."
    when "downgrade"
      "This is a downgrade (lower yearly fee). Lago applies it at the end of the current period " \
      "(#{estimate[:applies_on]}), so this period's fee does not change. From then on the fixed fee is #{target_fee}."
    else upgrade
    end
  end

  def upgrade
    intro = "This is an upgrade (equal or higher yearly fee), which Lago applies at once."
    return "#{intro} No prorated figure: #{estimate[:reason]}." unless estimate[:prorated]

    "#{intro} For the remaining #{estimate[:remaining_days]} of #{estimate[:total_days]} days, the fixed fee " \
      "difference this period is about #{money(estimate[:prorated_difference_cents], target["amount_currency"])}. " \
      "#{TIMING.fetch(subscription.dig("plan", "pay_in_advance") == true)}"
  end

  def pending
    return if subscription["next_plan_code"].blank?

    "Note: a change to #{subscription["next_plan_code"]} is already pending " \
      "(on #{Formatting.date(subscription["downgrade_plan_date"])})."
  end

  def current_fee
    current = PlanChangeEstimate::Fee.of_subscription(subscription)
    fee(current.amount_cents, current.currency, current.interval)
  end

  def target_fee
    fee(target["amount_cents"], target["amount_currency"], target["interval"])
  end

  def fee(cents, currency, interval)
    "#{money(cents, currency)} per #{interval || "-"}"
  end

  def money(cents, currency)
    Formatting.money(cents, currency)
  end
end
