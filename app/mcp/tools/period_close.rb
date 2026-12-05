# frozen_string_literal: true

module Tools
  # One month's finalized invoices and credit notes, totalled for reconciliation with the accounting system.
  class PeriodClose < BaseTool
    INVOICE_PAGES = 10
    CREDIT_NOTE_PAGES = 5
    PER_PAGE = LagoApi::Client::MAX_PER_PAGE
    INVALID_MONTH = "month must be YYYY-MM, for example 2026-11."

    read_only "Period close"
    description <<~TEXT.squish
      Month-end close for finance: every finalized invoice issued in one month with its subtotal, taxes and total,
      taxes per tax rate, and the credit notes issued that month, with totals per currency, laid out to reconcile
      with the accounting system. Defaults to last month. Amounts in the data are integer cents and dates are ISO
      8601. Reads at most #{INVOICE_PAGES * PER_PAGE} invoices and #{CREDIT_NOTE_PAGES * PER_PAGE} credit notes;
      when there are more, the answer says so and its totals are partial.
    TEXT
    input_schema(
      properties: {
        month: { type: "string", pattern: "^\\d{4}-(0[1-9]|1[0-2])$",
                 description: "Month to close, YYYY-MM (default: last month)" }
      }
    )

    class << self
      private

      def execute(lago:, month: nil)
        period = parse_month(month)
        return ToolResult.new(text: INVALID_MONTH, data: { error: INVALID_MONTH }) unless period

        dates = { issuing_date_from: period.first.iso8601, issuing_date_to: period.last.iso8601 }
        invoices = lago.invoice_pages(max_pages: INVOICE_PAGES, status: "finalized", **dates)
        credit_notes = lago.credit_note_pages(max_pages: CREDIT_NOTE_PAGES, **dates)
        report = PeriodClosePresenter.new(period:, invoices:, credit_notes:)

        ToolResult.new(text: report.to_text, data: report.to_data)
      end

      def parse_month(month)
        first = month ? Date.strptime(month, "%Y-%m") : Date.current.prev_month.beginning_of_month
        first.all_month
      rescue Date::Error
        nil
      end
    end
  end
end
