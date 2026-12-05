# frozen_string_literal: true

# Renders a customer snapshot (see Tools::CustomerOverview) as readable text.
class CustomerOverviewPresenter
  def initialize(snapshot)
    @snapshot = snapshot
  end

  def to_text
    [header, subscriptions, wallets, coupons, unpaid, recent_invoices].join("\n\n")
  end

  private

  attr_reader :snapshot

  def header
    customer = snapshot[:customer]
    "Customer: #{customer["name"].presence || "(no name)"} (external_id: #{customer["external_id"]})\n" \
      "Email: #{customer["email"].presence || "-"} · Currency: #{customer["currency"] || "-"} · " \
      "Customer since: #{Formatting.date(customer["created_at"])}"
  end

  def subscriptions
    section("Subscriptions (active and pending)", snapshot[:subscriptions]) do |sub|
      ending = sub["ending_at"].present? ? ", ends #{Formatting.date(sub["ending_at"])}" : ""
      "#{sub["plan_code"]} · #{sub["status"]} · billed #{sub["billing_time"] || "-"} · " \
        "started #{Formatting.date(sub["started_at"] || sub["subscription_at"])}#{ending} " \
        "(external_id: #{sub["external_id"]})"
    end
  end

  def wallets
    section("Active wallets", snapshot[:wallets]) do |wallet|
      "#{wallet["name"].presence || "Wallet"}: #{Formatting.money(wallet["balance_cents"], wallet["currency"])} " \
        "(#{wallet["credits_balance"]} credits)"
    end
  end

  def coupons
    section("Active coupons", snapshot[:coupons]) do |coupon|
      value = coupon["percentage_rate"] ? "#{coupon["percentage_rate"]}%" : remaining_amount(coupon)
      "#{coupon["coupon_name"] || coupon["coupon_code"]}: #{value} (#{coupon["frequency"] || "once"})"
    end
  end

  def remaining_amount(coupon)
    "#{Formatting.money(coupon["amount_cents_remaining"] || coupon["amount_cents"], coupon["amount_currency"])} left"
  end

  def unpaid
    invoices = snapshot[:unpaid_invoices]
    return "Unpaid balance: none" if invoices.empty?

    totals = Formatting.totals_by_currency(invoices, amount_key: "total_amount_cents")
    amounts = totals.map { |currency, cents| Formatting.money(cents, currency) }.join(", ")
    "Unpaid balance: #{amounts} across #{invoices.size} invoice(s) (latest finalized invoices)"
  end

  def recent_invoices
    section("Recent invoices", snapshot[:recent_invoices]) do |invoice|
      "#{invoice["number"]} · #{Formatting.date(invoice["issuing_date"])} · " \
        "#{Formatting.money(invoice["total_amount_cents"], invoice["currency"])} · " \
        "#{invoice["status"]} / payment #{invoice["payment_status"]}"
    end
  end

  def section(title, records)
    return "#{title}: none" if records.empty?

    "#{title}:\n#{records.map { |record| "- #{yield(record)}" }.join("\n")}"
  end
end
