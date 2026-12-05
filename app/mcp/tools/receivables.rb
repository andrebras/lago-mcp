# frozen_string_literal: true

module Tools
  # Overdue balance and invoice collection by payment status, from Lago's analytics endpoints.
  class Receivables < BaseTool
    DEFAULT_MONTHS = 12
    # premium: needs a Lago premium licence. per_customer: the endpoint accepts external_customer_id.
    SECTIONS = {
      overdue_balance: { premium: false, per_customer: true },
      invoice_collection: { premium: true, per_customer: false }
    }.freeze

    read_only "Receivables"
    description <<~TEXT.squish
      Money customers owe us, for finance: the overdue balance per month of payment due date (unpaid amounts on
      invoices past their due date, with totals per currency), and invoice collection: finalized invoices per
      month issued, counted and summed by payment status (succeeded, pending, failed) with the share collected.
      Amounts in the data are integer cents. Lago refreshes analytics once a day, around midnight UTC, so today's
      payments may not show yet. Invoice collection needs a Lago premium licence; without one the answer says so
      and still shows the overdue balance. The customer filter applies to the overdue balance only.
    TEXT
    input_schema(
      properties: {
        months: { type: "integer", minimum: 1, maximum: 36,
                  description: "Months to cover, counting back from the current month (default 12)" },
        currency: { type: "string", pattern: "^[A-Z]{3}$", description: "Only this currency (ISO 4217, e.g. EUR)" },
        external_customer_id: { type: "string", minLength: 1,
                                description: "Only this customer (overdue balance only; Lago has no such filter " \
                                             "for invoice collection)" }
      }
    )

    class << self
      private

      def execute(lago:, months: DEFAULT_MONTHS, currency: nil, external_customer_id: nil)
        filters = { months:, currency:, external_customer_id: }
        sections, failures = fetch_sections(lago, filters)
        report = ReceivablesPresenter.new(sections, failures:, filters:)

        ToolResult.new(text: report.to_text, data: report.to_data)
      end

      # Each section is fetched on its own, so a premium-only endpoint does not hide the other.
      def fetch_sections(lago, filters)
        sections = {}
        failures = {}
        SECTIONS.each do |name, options|
          sections[name] = lago.public_send(name, **section_params(filters, options))
        rescue LagoApi::Error::Unauthorized, LagoApi::Error::RequestFailed => e
          failures[name] = failure_message(e, options)
        end
        raise LagoApi::Error::RequestFailed, all_failed(failures) if sections.empty?

        [sections, failures]
      end

      def all_failed(failures)
        failures.map { |name, message| "#{ReceivablesPresenter::LABELS.fetch(name)}: #{message}" }.join(" ")
      end

      def section_params(filters, options)
        options[:per_customer] ? filters : filters.except(:external_customer_id)
      end

      def failure_message(error, options)
        return error.message unless options[:premium]

        "#{error.message} This analytics endpoint needs a Lago premium licence, which may be the cause."
      end
    end
  end
end
