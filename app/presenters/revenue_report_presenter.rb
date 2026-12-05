# frozen_string_literal: true

# Merges Lago's monthly analytics (see Tools::RevenueReport) into one row per month and currency.
class RevenueReportPresenter
  REFRESH_NOTE = "Lago refreshes analytics once a day, around midnight UTC, so changes made today may not show yet."
  DEFINITIONS = "MRR: subscription fees after taxes and discounts, spread over the months they cover. " \
                "Gross revenue: totals of finalized invoices, with taxes, net of coupons and credit note refunds. " \
                "Invoiced usage: usage-based fees already invoiced, without taxes."
  FIELDS = { mrr: :mrr_cents, gross_revenue: :gross_revenue_cents, invoiced_usage: :invoiced_usage_cents }.freeze
  LABELS = { mrr: "MRR", gross_revenue: "Gross revenue", invoiced_usage: "Invoiced usage" }.freeze

  def initialize(sections, failures:, filters:, usage_by_billable_metric: false)
    @sections = sections
    @failures = failures
    @filters = filters
    @by_metric = usage_by_billable_metric
  end

  def to_text
    [header, body, unavailable, DEFINITIONS, REFRESH_NOTE].compact.join("\n\n")
  end

  def to_data
    { period_months: filters[:months], currency: filters[:currency],
      external_customer_id: filters[:external_customer_id], rows:,
      unavailable: failures, analytics_refreshed: "daily, around 00:00 UTC" }
  end

  private

  attr_reader :sections, :failures, :filters, :by_metric

  def rows
    @rows ||= build_rows.values.sort_by { |row| [row[:month], row[:currency]] }
  end

  # Lago may return several rows for one month and currency (one per billing entity), so amounts are summed.
  def build_rows
    rows = Hash.new { |hash, key| hash[key] = blank_row(*key) }
    FIELDS.each do |section, field|
      each_entry(section) do |entry|
        row = rows[[entry["month"].to_s[0, 7], entry["currency"]]]
        row[field] += entry["amount_cents"]
        count_invoices(row, entry) if section == :gross_revenue
        add_metric(row, entry) if section == :invoiced_usage && by_metric
      end
    end
    rows
  end

  # Months without data come back with a null amount or currency; they carry nothing to add.
  def each_entry(section, &)
    Array(sections[section]).reject { |entry| entry["amount_cents"].nil? || entry["currency"].nil? }.each(&)
  end

  # Amounts of a section that answered start at zero; a section that failed stays nil ("not available").
  def blank_row(month, currency)
    row = { month:, currency: }
    FIELDS.each { |section, field| row[field] = sections.key?(section) ? 0 : nil }
    row[:invoices_count] = sections.key?(:gross_revenue) ? 0 : nil
    row[:invoiced_usage_by_billable_metric] = [] if by_metric
    row
  end

  def count_invoices(row, entry)
    row[:invoices_count] += entry["invoices_count"].to_i
  end

  def add_metric(row, entry)
    metrics = row[:invoiced_usage_by_billable_metric]
    metric = metrics.find { |item| item[:code] == entry["code"] }
    metrics << (metric = { code: entry["code"], amount_cents: 0 }) unless metric
    metric[:amount_cents] += entry["amount_cents"]
  end

  def header
    scope = filters[:currency] || "all currencies"
    customer = filters[:external_customer_id]
    customer_note = customer ? ", customer #{customer} (gross revenue only; MRR and invoiced usage cover everyone)" : ""
    "Revenue report, last #{filters[:months]} month(s), #{scope}#{customer_note}:"
  end

  def body
    return "No revenue recorded in this period." if rows.empty?

    rows.map { |row| row_text(row) }.join("\n")
  end

  def row_text(row)
    money = ->(cents) { cents.nil? ? "n/a" : Formatting.money(cents, row[:currency]) }
    line = "- #{row[:month]} · #{row[:currency]} · MRR #{money.call(row[:mrr_cents])} · " \
           "gross revenue #{money.call(row[:gross_revenue_cents])}#{invoices_note(row)} · " \
           "invoiced usage #{money.call(row[:invoiced_usage_cents])}"
    ([line] + metric_lines(row, money)).join("\n")
  end

  def invoices_note(row)
    row[:invoices_count].nil? ? "" : " (#{row[:invoices_count]} invoice(s))"
  end

  def metric_lines(row, money)
    metrics = Array(row[:invoiced_usage_by_billable_metric]).sort_by { |metric| -metric[:amount_cents] }
    metrics.map { |metric| "  - #{metric[:code]}: #{money.call(metric[:amount_cents])}" }
  end

  def unavailable
    return if failures.empty?

    "Not available:\n#{failures.map { |section, message| "- #{LABELS.fetch(section)}: #{message}" }.join("\n")}"
  end
end
