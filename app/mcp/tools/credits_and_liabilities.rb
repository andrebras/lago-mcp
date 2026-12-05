# frozen_string_literal: true

module Tools
  # Money owed to customers: wallet balances, credit notes issued in a period and active coupons.
  class CreditsAndLiabilities < BaseTool
    MAX_PAGES = 5
    MAX_RECORDS = MAX_PAGES * LagoApi::Client::MAX_PER_PAGE
    INVALID_DATES = "Dates must be YYYY-MM-DD, with issuing_date_from on or before issuing_date_to."
    WALLETS_HINT = "Older Lago versions only list wallets for one customer; try again with external_customer_id."

    read_only "Credits and liabilities"
    description <<~TEXT.squish
      What the business owes its customers, for finance, with totals per currency: prepaid credit left in active
      wallets, credit notes issued in a period (total, credited, refunded, and credit still available to use), and
      active coupons (with the value left on one-off fixed-amount coupons). Organization-wide by default, or for one
      customer. Amounts in the data are integer cents. Each list reads at most #{MAX_RECORDS} records; when a list
      is longer, the answer says so and its totals are partial.
    TEXT
    input_schema(
      properties: {
        issuing_date_from: { type: "string", format: "date",
                             description: "Credit notes issued on or after this date, YYYY-MM-DD " \
                                          "(default: first day of the current month)" },
        issuing_date_to: { type: "string", format: "date",
                           description: "Credit notes issued on or before this date, YYYY-MM-DD (default: today)" },
        external_customer_id: { type: "string", minLength: 1, description: "Only this customer" }
      }
    )

    class << self
      private

      def execute(lago:, issuing_date_from: nil, issuing_date_to: nil, external_customer_id: nil)
        period = parse_period(issuing_date_from, issuing_date_to)
        return ToolResult.new(text: INVALID_DATES, data: { error: INVALID_DATES }) unless period

        sections, failures = fetch_sections(lago, period, external_customer_id)
        report = CreditsAndLiabilitiesPresenter.new(sections, failures:, period:, external_customer_id:)
        ToolResult.new(text: report.to_text, data: report.to_data)
      end

      def parse_period(from, to)
        from = from ? Date.iso8601(from) : Date.current.beginning_of_month
        to = to ? Date.iso8601(to) : Date.current
        from..to if from <= to
      rescue Date::Error
        nil
      end

      # Each list is read on its own, so one refused list does not hide the others.
      def fetch_sections(lago, period, customer)
        sections = {}
        failures = {}
        requests(lago, period, customer).each do |name, request|
          sections[name] = request.call
        rescue LagoApi::Error::Unauthorized, LagoApi::Error::RequestFailed => e
          failures[name] = failure_message(name, e, customer)
        end
        raise LagoApi::Error::RequestFailed, all_failed(failures) if sections.empty?

        [sections, failures]
      end

      # A rejected organization-wide wallet list (not a refused key) points to a Lago version without it.
      def failure_message(name, error, customer)
        hint = name == :wallets && customer.nil? && error.is_a?(LagoApi::Error::RequestFailed)
        hint ? "#{error.message} #{WALLETS_HINT}" : error.message
      end

      def all_failed(failures)
        failures.map { |name, message| "#{CreditsAndLiabilitiesPresenter::LABELS.fetch(name)}: #{message}" }.join(" ")
      end

      def requests(lago, period, customer)
        {
          wallets: -> { lago.wallet_pages(max_pages: MAX_PAGES, external_customer_id: customer) },
          credit_notes: lambda {
            lago.credit_note_pages(max_pages: MAX_PAGES, issuing_date_from: period.first.iso8601,
                                   issuing_date_to: period.last.iso8601, external_customer_id: customer)
          },
          coupons: lambda {
            lago.applied_coupon_pages(max_pages: MAX_PAGES, status: "active", external_customer_id: customer)
          }
        }
      end
    end
  end
end
