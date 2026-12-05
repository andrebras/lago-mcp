# frozen_string_literal: true

# Renders Lago's overdue balance and invoice collection analytics (see Tools::Receivables).
class ReceivablesPresenter
  LABELS = { overdue_balance: "Overdue balance", invoice_collection: "Invoice collection" }.freeze
  PAYMENT_STATUSES = %w[succeeded pending failed].freeze
  REFRESH_NOTE = "Lago refreshes analytics once a day, around midnight UTC, so changes made today may not show yet."

  def initialize(sections, failures:, filters:)
    @sections = sections
    @failures = failures
    @filters = filters
  end

  def to_text
    [header, overdue_text, collection_text, unavailable, REFRESH_NOTE].compact.join("\n\n")
  end

  def to_data
    { overdue_period_months: filters[:months], collection_period_months: collection_months,
      currency: filters[:currency],
      external_customer_id: filters[:external_customer_id],
      overdue_balance: overdue, overdue_totals_cents: overdue_totals, invoice_collection: collection,
      unavailable: failures, analytics_refreshed: "daily, around 00:00 UTC" }
  end

  private

  attr_reader :sections, :failures, :filters

  # Months without data come back with a null currency (or payment status); they carry nothing to add.
  def entries(section)
    Array(sections[section]).reject { |entry| entry["currency"].nil? || entry["amount_cents"].nil? }
  end

  # Lago returns one row per billing entity, so rows for the same month and currency are merged.
  def overdue
    return unless sections.key?(:overdue_balance)

    @overdue ||= merge_by_month(entries(:overdue_balance)) do |rows|
      ids = rows.flat_map { |row| Array(row["lago_invoice_ids"]) }.uniq
      { amount_cents: rows.sum { |row| row["amount_cents"] }, invoices_count: ids.size, lago_invoice_ids: ids }
    end
  end

  def overdue_totals
    overdue && Formatting.totals_by_currency(overdue, amount_key: :amount_cents, currency_key: :currency)
  end

  def collection
    return unless sections.key?(:invoice_collection)

    rows = entries(:invoice_collection).reject { |entry| entry["payment_status"].nil? }
    @collection ||= merge_by_month(rows) { |group| { by_payment_status: by_status(group) } }
  end

  def merge_by_month(entries)
    entries.group_by { |entry| [entry["month"].to_s[0, 7], entry["currency"]] }
           .map { |(month, currency), group| { month:, currency: }.merge(yield(group)) }
           .sort_by { |row| [row[:month], row[:currency]] }
  end

  def by_status(group)
    PAYMENT_STATUSES.index_with do |status|
      matching = group.select { |entry| entry["payment_status"] == status }
      { invoices_count: matching.sum { |entry| entry["invoices_count"].to_i },
        amount_cents: matching.sum { |entry| entry["amount_cents"] } }
    end
  end

  def header
    customer = filters[:external_customer_id]
    customer_note = customer ? ", customer #{customer} (overdue balance only; collection covers everyone)" : ""
    "Receivables, #{filters[:currency] || "all currencies"}#{customer_note}:"
  end

  def collection_months
    filters[:months] || Tools::Receivables::DEFAULT_MONTHS
  end

  def overdue_scope
    filters[:months] ? "due in the last #{filters[:months]} month(s)" : "every due date"
  end

  def overdue_text
    return if overdue.nil?
    return "Overdue balance (#{overdue_scope}): none" if overdue.empty?

    lines = overdue.map do |row|
      "- due #{row[:month]} · #{Formatting.money(row[:amount_cents], row[:currency])} " \
        "(#{row[:invoices_count]} invoice(s))"
    end
    totals = overdue_totals.map { |currency, cents| Formatting.money(cents, currency) }.join(", ")
    "Overdue balance (still unpaid, by month of payment due date, #{overdue_scope}):\n#{lines.join("\n")}\n" \
      "Total overdue: #{totals}"
  end

  def collection_text
    return if collection.nil?

    title = "Invoice collection, last #{collection_months} month(s)"
    return "#{title}: no finalized invoices" if collection.empty?

    "#{title} (finalized invoices by month issued and payment status):\n" \
      "#{collection.map { |row| collection_line(row) }.join("\n")}"
  end

  def collection_line(row)
    statuses = row[:by_payment_status].map do |status, values|
      "#{status} #{Formatting.money(values[:amount_cents], row[:currency])} (#{values[:invoices_count]})"
    end
    "- #{row[:month]} · #{row[:currency]} · #{statuses.join(" · ")}#{collected_share(row)}"
  end

  def collected_share(row)
    total = row[:by_payment_status].values.sum { |values| values[:amount_cents] }
    return "" unless total.positive?

    " · #{(row[:by_payment_status]["succeeded"][:amount_cents] * 100.0 / total).round(1)}% collected"
  end

  def unavailable
    return if failures.empty?

    "Not available:\n#{failures.map { |section, message| "- #{LABELS.fetch(section)}: #{message}" }.join("\n")}"
  end
end
