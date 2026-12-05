# frozen_string_literal: true

module Tools
  # Which webhook endpoints Lago sends events to. Lago's API has no record of delivery attempts.
  class WebhookStatus < BaseTool
    NO_DELIVERY_API = "Lago's API does not expose webhook delivery attempts or failures, so this answer cannot " \
                      "say whether webhooks were delivered. Check that in the Lago app (where your Lago version " \
                      "shows webhook logs) or in the receiving system's logs."
    UNSAFE_URL = "(URL not shown: it could not be read safely)"

    read_only "Webhook endpoints"
    description <<~TEXT.squish
      The webhook endpoints configured in this Lago environment: where Lago sends its webhooks
      (scheme and host only; the path and query string are hidden because they often hold tokens), the
      signature algorithm, and which event types each one receives. Use it for "where do Lago
      webhooks go?" or "is anything subscribed to invoice.created?". It cannot show delivery
      attempts or failures: Lago's API has no endpoint for them.
    TEXT
    input_schema(properties: {})

    class << self
      private

      def execute(lago:)
        endpoints = lago.webhook_endpoints.map { |endpoint| summarize(endpoint) }

        ToolResult.new(text: render(endpoints), data: { webhook_endpoints: endpoints, delivery_attempts: nil })
      end

      # Only these fields leave the tool: never signing keys, and never the URL's path, query string or credentials.
      def summarize(endpoint)
        {
          lago_id: endpoint["lago_id"], name: endpoint["name"], url: safe_url(endpoint["webhook_url"]),
          signature_algo: endpoint["signature_algo"], event_types: endpoint["event_types"],
          created_at: endpoint["created_at"]
        }
      end

      def safe_url(url)
        uri = URI.parse(url.to_s)
        return UNSAFE_URL if uri.host.blank?

        "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
      rescue URI::InvalidURIError
        UNSAFE_URL
      end

      def render(endpoints)
        if endpoints.empty?
          return "No webhook endpoints are configured, so Lago sends no webhooks.\n\n#{NO_DELIVERY_API}"
        end

        lines = endpoints.map do |endpoint|
          events = endpoint[:event_types].nil? ? "all event types" : endpoint[:event_types].join(", ").presence
          label = endpoint[:name].present? ? "#{endpoint[:name]}: " : ""
          "- #{label}#{endpoint[:url]} (signature #{endpoint[:signature_algo] || "-"}, " \
            "since #{Formatting.date(endpoint[:created_at])}) receives #{events || "no event types"}"
        end
        "#{endpoints.size} webhook endpoint(s):\n#{lines.join("\n")}\n\n#{NO_DELIVERY_API}"
      end
    end
  end
end
