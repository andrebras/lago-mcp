# frozen_string_literal: true

module Tools
  # Hands out a customer's Lago portal link. Write mode only: the link itself lets its holder change billing data.
  #
  # It has no preview and no confirmation token, because issuing the link changes nothing in Lago. What it does
  # is hand over access, so it is marked as not read-only and destructive, and every call is audited (the link
  # itself never goes into the log).
  class CustomerPortalLink < BaseTool
    WARNING = "Sensitive link: whoever holds it can open this customer's Lago portal without signing in, update " \
              "the customer's details and top up their wallets. Share it only with the customer, through a channel " \
              "you trust, and do not paste it anywhere else. Lago says the link expires after 12 hours."

    title "Customer portal link"
    annotations(title: "Customer portal link", read_only_hint: false, destructive_hint: true, idempotent_hint: true,
                open_world_hint: true)
    description <<~TEXT.squish
      Write mode only. Returns the link to a customer's Lago customer portal, where the customer can see
      invoices, update their details and top up wallets. The link is SENSITIVE: whoever holds it can do all
      of that without signing in, so call this only when the person you work with asks for the link, and
      tell them to share it only with the customer. Lago needs write permission on customers for the API key.
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", minLength: 1, description: "The customer's external ID" }
      },
      required: ["external_customer_id"]
    )

    class << self
      private

      # Marks the audit line as a link request, and as an issuance once Lago returned the link. The line holds
      # the customer ID, never the link.
      def result_for(server_context, arguments, details)
        details[:phase] = "link_requested"
        result = super
        details[:phase] = "link_issued"
        result
      end

      def execute(lago:, external_customer_id:)
        url = lago.customer_portal_url(external_customer_id)

        ToolResult.new(text: "Customer portal link for #{external_customer_id}: #{url}\n\n#{WARNING}",
                       data: { external_customer_id:, portal_url: url, sensitive: true })
      end
    end
  end
end
