# frozen_string_literal: true

# Renders the billing_health checks as text for people and as counts, totals and alerts for automation.
class BillingHealthPresenter
  TITLES = {
    overdue: "Overdue invoices",
    failed_payments: "Failed payments",
    stale_drafts: "Stale draft invoices",
    failed_invoices: "Invoices that failed to generate"
  }.freeze
  LISTED_PER_CHECK = 10
  AMOUNT_KEY = "total_due_amount_cents"

  # checks: { overdue: { severity:, invoices: [...], truncated: true/false }, ... }
  def initialize(checks, since:, thresholds:)
    @checks = checks
    @since = since
    @thresholds = thresholds
  end

  def to_data
    {
      since:, thresholds:, healthy: alerts.empty?,
      counts: checks.transform_values { |check| check[:invoices].size },
      totals: checks.transform_values { |check| totals(check) },
      truncated: checks.transform_values { |check| check[:truncated] },
      alerts:,
      invoices: invoice_summaries
    }
  end

  def to_text
    scope = since ? "Invoices issued since #{since}" : "All invoices"
    return "#{scope}: billing looks healthy, no problems found." if alerts.empty?

    sections = checks.filter_map { |name, check| section(name, check) if check[:invoices].any? }
    "#{scope}: problems found by #{alerts.size} of #{checks.size} checks.\n\n#{sections.join("\n\n")}"
  end

  private

  attr_reader :checks, :since, :thresholds

  def alerts
    @alerts ||= checks.filter_map do |name, check|
      next if check[:invoices].empty?

      { check: name.to_s, severity: check[:severity], count: check[:invoices].size, truncated: check[:truncated],
        totals: totals(check), message: "#{headline(name, check)}." }
    end
  end

  def invoice_summaries
    checks.transform_values { |check| check[:invoices].map { |invoice| summary(invoice) } }
  end

  def totals(check)
    Formatting.totals_by_currency(check[:invoices], amount_key: AMOUNT_KEY)
  end

  def headline(name, check)
    count = check[:invoices].size
    amounts = totals(check).map { |currency, cents| Formatting.money(cents, currency) }.join(", ")
    "#{TITLES.fetch(name)}: #{count}#{"+" if check[:truncated]} (#{amounts} due)"
  end

  def section(name, check)
    shown = check[:invoices].first(LISTED_PER_CHECK)
    lines = shown.map { |invoice| line(invoice) }
    more = check[:invoices].size - shown.size
    lines << "  - and #{more} more" if more.positive?
    "#{headline(name, check)}, #{check[:severity]}:\n#{lines.join("\n")}"
  end

  def line(invoice)
    due = Formatting.money(invoice[AMOUNT_KEY], invoice["currency"])
    "  - #{invoice["number"]} · #{invoice.dig("customer", "external_id")} · #{due} due · " \
      "issued #{Formatting.date(invoice["issuing_date"])} · due #{Formatting.date(invoice["payment_due_date"])} · " \
      "#{invoice["status"]}, payment #{invoice["payment_status"]}"
  end

  def summary(invoice)
    invoice.slice("lago_id", "number", "status", "payment_status", "issuing_date", "payment_due_date", "created_at",
                  "currency", AMOUNT_KEY).merge("external_customer_id" => invoice.dig("customer", "external_id"))
  end
end
