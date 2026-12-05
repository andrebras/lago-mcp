# frozen_string_literal: true

module Tools
  # What happened to one customer, and in what order: invoices, subscription changes and Lago activity logs.
  class CustomerTimeline < BaseTool
    DEFAULT_DAYS = 30
    DEFAULT_LIMIT = 50
    SUBSCRIPTION_STATUSES = %w[active pending terminated canceled incomplete].freeze
    NO_ACTIVITY_LOGS = "Activity logs are not available on this Lago plan or for this API key " \
                       "(they need a Lago premium licence and the activity_log read permission), " \
                       "so this timeline shows invoices and subscriptions only."

    INVALID_SINCE = ToolResult.new(text: "since must be a date like 2026-11-01.", data: { error: "invalid_since" })

    read_only "Customer timeline"
    description <<~TEXT.squish
      What happened to one customer, and in what order: invoices issued (with status and payment status),
      subscriptions started, changed plan, terminated or canceled, and Lago activity logs (who or what changed
      billing objects). One list sorted by time, oldest first. Use it to reconstruct a customer's billing history
      or investigate a complaint. Activity logs need a Lago premium licence and are kept 30 days on Premium
      (full history needs Enterprise with an add-on); without them the tool still returns invoices and
      subscriptions and says so. Needs the customer's external ID (use find_customer to get it).
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", minLength: 1, description: "The customer's external ID" },
        since: { type: "string", format: "date", description: "Start date, YYYY-MM-DD (default: 30 days ago)" },
        limit: { type: "integer", minimum: 1, maximum: 200, description: "Maximum events, latest kept (default 50)" }
      },
      required: ["external_customer_id"]
    )

    class << self
      private

      def execute(lago:, external_customer_id:, since: nil, limit: DEFAULT_LIMIT)
        from = parse_since(since)
        return INVALID_SINCE unless from

        lago.customer(external_customer_id)
        events, logs_available = collect(lago, external_customer_id, from)
        shown = events.last(limit)
        data = { external_customer_id:, since: from.to_date.iso8601, activity_logs_available: logs_available,
                 total_events: events.size, events: shown.map { |event| as_data(event) } }

        ToolResult.new(text: render(external_customer_id, from, shown, events.size, logs_available), data:)
      end

      def as_data(event)
        event.except(:shown_at).merge(at: event[:at].iso8601)
      end

      def parse_since(since)
        since.nil? ? DEFAULT_DAYS.days.ago.beginning_of_day : Date.iso8601(since).in_time_zone
      rescue Date::Error
        nil
      end

      def collect(lago, id, from)
        invoices = lago.invoices(external_customer_id: id, issuing_date_from: from.to_date.iso8601)
        subscriptions = lago.subscriptions(external_customer_id: id, status: SUBSCRIPTION_STATUSES)
        logs = activity_logs(lago, id, from)
        events = TimelineEvents.from_invoices(invoices) + TimelineEvents.from_subscriptions(subscriptions) +
                 TimelineEvents.from_activity_logs(logs || [])

        [events.select { |event| event[:at] >= from }.sort_by { |event| event[:at] }, !logs.nil?]
      end

      # Called after the other requests, so a bad API key has already failed there: a refusal here means the
      # plan or the key's permissions do not include activity logs.
      def activity_logs(lago, id, from)
        lago.activity_logs(external_customer_id: id, from_date: from.iso8601)
      rescue LagoApi::Error::Unauthorized, LagoApi::Error::NotFound
        nil
      end

      def render(id, from, events, total, logs_available)
        header = "Timeline for #{id} since #{from.to_date.iso8601}: " \
                 "#{events.empty? ? "nothing happened." : "#{showing(events.size, total)}, oldest first"}"
        lines = events.map { |event| "- #{event[:shown_at]} · #{event[:kind]} · #{event[:description]}" }
        [header, *lines, (NO_ACTIVITY_LOGS unless logs_available)].compact.join("\n")
      end

      def showing(count, total)
        count == total ? "#{total} event(s)" : "latest #{count} of #{total} events"
      end
    end
  end
end
