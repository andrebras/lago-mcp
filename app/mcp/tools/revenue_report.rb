# frozen_string_literal: true

module Tools
  # Monthly MRR, gross revenue and invoiced usage from Lago's analytics endpoints.
  class RevenueReport < BaseTool
    DEFAULT_MONTHS = 12
    # premium: needs a Lago premium licence. per_customer: the endpoint accepts external_customer_id.
    SECTIONS = {
      mrr: { premium: true, per_customer: false },
      gross_revenue: { premium: false, per_customer: true },
      invoiced_usage: { premium: true, per_customer: false }
    }.freeze

    read_only "Revenue report"
    description <<~TEXT.squish
      Monthly revenue for finance: MRR (monthly recurring revenue from subscription fees), gross revenue
      (finalized invoice totals) and invoiced usage (usage-based fees already invoiced), per month and currency,
      optionally broken down by billable metric. Amounts in the data are integer cents. Use it for revenue trends
      and month-on-month questions. Lago refreshes analytics once a day, around midnight UTC, so today's changes
      may not show yet. MRR and invoiced usage need a Lago premium licence; without one the report says so and
      still shows gross revenue. The customer filter applies to gross revenue only.
    TEXT
    input_schema(
      properties: {
        months: { type: "integer", minimum: 1, maximum: 36,
                  description: "Months to cover, counting back from the current month (default 12)" },
        currency: { type: "string", pattern: "^[A-Z]{3}$", description: "Only this currency (ISO 4217, e.g. EUR)" },
        external_customer_id: { type: "string", minLength: 1,
                                description: "Only this customer (gross revenue only; Lago has no such filter " \
                                             "for MRR and invoiced usage)" },
        usage_by_billable_metric: { type: "boolean",
                                    description: "Break invoiced usage down by billable metric (default false)" }
      }
    )

    class << self
      private

      def execute(lago:, months: DEFAULT_MONTHS, currency: nil, external_customer_id: nil,
                  usage_by_billable_metric: false)
        filters = { months:, currency:, external_customer_id: }
        sections, failures = fetch_sections(lago, filters)
        report = RevenueReportPresenter.new(sections, failures:, filters:, usage_by_billable_metric:)

        ToolResult.new(text: report.to_text, data: report.to_data)
      end

      # Each section is fetched on its own, so a premium-only endpoint does not hide the others.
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
        failures.map { |name, message| "#{RevenueReportPresenter::LABELS.fetch(name)}: #{message}" }.join(" ")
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
