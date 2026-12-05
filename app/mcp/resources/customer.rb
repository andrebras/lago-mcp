# frozen_string_literal: true

module Resources
  # lago://customer/{external_id}: the customer_overview snapshot of one customer, for clients that attach
  # resources as context.
  class Customer < MCP::ResourceTemplate
    extend Reading

    TOOL = Tools::CustomerOverview

    uri_template "lago://customer/{external_id}"
    resource_template_name "customer"
    title "Customer overview"
    description <<~TEXT.squish
      Billing snapshot for one customer, the same as the customer_overview tool: details, subscriptions, current
      usage, wallets, coupons, recent invoices and the unpaid balance. Percent-encode the external ID.
    TEXT
    mime_type "text/plain"

    # Template values arrive percent-encoded; Lago knows the customer by the decoded external ID.
    # A malformed escape (such as "%zz") names no customer.
    def self.contents(server_context:, external_id:)
      uri = "lago://customer/#{external_id}"
      decoded = begin
        URI.decode_uri_component(external_id)
      rescue ArgumentError
        raise MCP::Server::ResourceNotFoundError, uri
      end
      read_tool(server_context, uri:, tool: TOOL, arguments: { external_customer_id: decoded })
    end
  end
end
