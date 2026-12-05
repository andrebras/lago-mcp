# frozen_string_literal: true

module Tools
  # Is anything wrong with billing right now? Overdue invoices, failed payments, stale drafts, failed invoices.
  class BillingHealth < BaseTool
    DEFAULT_MAX_DRAFT_AGE_DAYS = 7
    # Lago invoice filters for each check, and how serious a hit is.
    CHECKS = {
      overdue: { filter: { payment_overdue: true }, severity: "warning" },
      failed_payments: { filter: { payment_status: "failed" }, severity: "critical" },
      stale_drafts: { filter: { status: "draft" }, severity: "warning" },
      failed_invoices: { filter: { status: "failed" }, severity: "critical" }
    }.freeze
    INVALID_SINCE = ToolResult.new(text: "since must be a date like 2026-11-01.", data: { error: "invalid_since" })

    read_only "Billing health"
    description <<~TEXT.squish
      Is anything wrong with billing right now? Checks every customer for overdue invoices, failed payments,
      draft invoices older than a number of days, and invoices that Lago failed to generate. Returns counts,
      amounts due per currency, the invoices involved and an `alerts` array (empty when billing is healthy), so a
      scheduled agent can alert on it. Each check reads one page of up to 100 invoices; `truncated` says when
      there may be more.
    TEXT
    input_schema(
      properties: {
        since: { type: "string", format: "date",
                 description: "Only invoices issued on or after this date, YYYY-MM-DD" },
        min_overdue_amount_cents: {
          type: "integer", minimum: 0,
          description: "Ignore overdue invoices whose amount due is below this, in cents of the invoice currency " \
                       "(per invoice, default 0)"
        },
        max_draft_age_days: {
          type: "integer", minimum: 0,
          description: "Flag draft invoices created more than this many days ago (default 7)"
        }
      }
    )

    class << self
      private

      def execute(lago:, since: nil, min_overdue_amount_cents: 0, max_draft_age_days: DEFAULT_MAX_DRAFT_AGE_DAYS)
        issuing_date_from = since && parse_date(since)
        return INVALID_SINCE if since && !issuing_date_from

        thresholds = { min_overdue_amount_cents:, max_draft_age_days: }
        checks = CHECKS.to_h { |name, check| [name, run_check(lago, name, check, issuing_date_from, thresholds)] }
        report = BillingHealthPresenter.new(checks, since: issuing_date_from, thresholds:)

        ToolResult.new(text: report.to_text, data: report.to_data)
      end

      def parse_date(value)
        Date.iso8601(value).iso8601
      rescue Date::Error
        nil
      end

      def run_check(lago, name, check, issuing_date_from, thresholds)
        invoices = lago.invoices(**check[:filter], issuing_date_from:)
        {
          severity: check[:severity],
          invoices: invoices.select { |invoice| relevant?(name, invoice, thresholds) },
          truncated: invoices.size >= LagoApi::Client::MAX_PER_PAGE
        }
      end

      def relevant?(name, invoice, thresholds)
        case name
        when :overdue then invoice["total_due_amount_cents"].to_i >= thresholds[:min_overdue_amount_cents]
        when :stale_drafts then older_than?(invoice["created_at"], thresholds[:max_draft_age_days].days.ago)
        else true
        end
      end

      def older_than?(timestamp, cutoff)
        timestamp.present? && Time.zone.parse(timestamp) < cutoff
      end
    end
  end
end
