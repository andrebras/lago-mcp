# frozen_string_literal: true

# Sums what the business owes its customers (see Tools::CreditsAndLiabilities), per currency.
class CreditsAndLiabilitiesPresenter
  LARGEST_WALLETS = 10
  LABELS = { wallets: "Wallets", credit_notes: "Credit notes", coupons: "Coupons" }.freeze

  def initialize(sections, failures:, period:, external_customer_id: nil)
    @sections = sections
    @failures = failures
    @period = period
    @customer = external_customer_id
  end

  def to_text
    [header, wallets_text, credit_notes_text, coupons_text, unavailable].compact.join("\n\n")
  end

  def to_data
    { issuing_date_from: period.first.iso8601, issuing_date_to: period.last.iso8601, external_customer_id: customer,
      wallets: wallets, credit_notes: credit_notes, coupons: coupons, unavailable: failures }
  end

  private

  attr_reader :sections, :failures, :period, :customer

  def wallets
    return unless (list = sections[:wallets])

    active = list.records.select { |wallet| wallet["status"] == "active" }
    { active_count: active.size, balance_cents_by_currency: totals(active, "balance_cents"),
      largest: active.max_by(LARGEST_WALLETS) { |wallet| wallet["balance_cents"].to_i }.map { |w| wallet_data(w) },
      **reading(list) }
  end

  def wallet_data(wallet)
    wallet.slice("lago_id", "external_customer_id", "name", "currency", "balance_cents", "credits_balance")
  end

  # Lago filters on dates already; the exact period is checked here as well, since the bounds are not documented.
  def credit_notes
    return unless (list = sections[:credit_notes])

    notes = list.records.select { |note| period.cover?(Date.iso8601(note["issuing_date"].to_s)) }
    available = notes.select { |note| note["credit_status"] == "available" }
    { count: notes.size, total_cents_by_currency: totals(notes, "total_amount_cents"),
      credited_cents_by_currency: totals(notes, "credit_amount_cents"),
      refunded_cents_by_currency: totals(notes, "refund_amount_cents"),
      available_credit_cents_by_currency: totals(available, "balance_amount_cents"), **reading(list) }
  end

  # Only fixed-amount coupons used once have a value left; percentage and recurring coupons are counted.
  def coupons
    return unless (list = sections[:coupons])

    active = list.records.select { |coupon| coupon["status"] == "active" }
    one_off = active.select { |coupon| coupon["amount_currency"].present? && coupon["frequency"] == "once" }
    { active_count: active.size, one_off_fixed_count: one_off.size,
      one_off_fixed_remaining_cents_by_currency: totals(one_off.map { |coupon| remaining(coupon) }, "cents"),
      **reading(list) }
  end

  def remaining(coupon)
    { "currency" => coupon["amount_currency"], "cents" => coupon["amount_cents_remaining"] || coupon["amount_cents"] }
  end

  def totals(records, key)
    Formatting.totals_by_currency(records, amount_key: key)
  end

  def reading(list)
    { records_read: list.records.size, total_count: list.total_count, capped: list.capped }
  end

  def header
    scope = customer ? "customer #{customer}" : "all customers"
    "Credits and liabilities (money owed to customers), #{scope}:"
  end

  def wallets_text
    return unless (data = wallets)

    lines = data[:largest].map do |wallet|
      "- #{wallet["external_customer_id"]} · #{wallet["name"].presence || "Wallet"} · " \
        "#{Formatting.money(wallet["balance_cents"], wallet["currency"])}"
    end
    ["Active wallets: #{data[:active_count]} · prepaid credit left #{amounts(data[:balance_cents_by_currency])}",
     ("Largest balances:\n#{lines.join("\n")}" if lines.any?), capped_note(data, "wallets (all statuses)")]
      .compact.join("\n")
  end

  def credit_notes_text
    return unless (data = credit_notes)

    ["Credit notes issued #{period.first.iso8601} to #{period.last.iso8601}: #{data[:count]} · " \
     "total #{amounts(data[:total_cents_by_currency])}",
     "- credited #{amounts(data[:credited_cents_by_currency])} · " \
     "refunded #{amounts(data[:refunded_cents_by_currency])}",
     "- credit still available to customers: #{amounts(data[:available_credit_cents_by_currency])}",
     capped_note(data, "credit notes")].compact.join("\n")
  end

  def coupons_text
    return unless (data = coupons)

    ["Active coupons: #{data[:active_count]} · value left on #{data[:one_off_fixed_count]} one-off fixed-amount " \
     "coupon(s): #{amounts(data[:one_off_fixed_remaining_cents_by_currency])}",
     "Percentage and recurring coupons have no single amount left, so they are counted but not summed.",
     capped_note(data, "active coupons")].compact.join("\n")
  end

  def amounts(totals)
    totals.empty? ? "none" : totals.map { |currency, cents| Formatting.money(cents, currency) }.join(", ")
  end

  def capped_note(data, what)
    return unless data[:capped]

    "Capped: read the first #{data[:records_read]} of #{data[:total_count]} #{what}, so these totals are partial."
  end

  def unavailable
    return if failures.empty?

    "Not available:\n#{failures.map { |section, message| "- #{LABELS.fetch(section)}: #{message}" }.join("\n")}"
  end
end
