# frozen_string_literal: true

# Builds the MCP server: the read-only Lago tools, bound to one Lago environment and one caller.
class McpServerFactory
  # Raised at startup when required configuration is missing.
  class ConfigurationError < StandardError; end

  TOOLS = [
    Tools::FindCustomer,
    Tools::CustomerOverview,
    Tools::CustomerTimeline,
    Tools::ExplainInvoice,
    Tools::ListSubscriptions,
    Tools::GetSubscription,
    Tools::CurrentUsage,
    Tools::UpcomingInvoice,
    Tools::PlanCatalog,
    Tools::BillingHealth
  ].freeze

  INSTRUCTIONS = <<~TEXT.squish
    Read-only access to Lago billing data for one environment, shown at the start of every answer
    (for example [PROD]). Start with find_customer when you only know a name or email. Amounts are in the
    invoice or plan currency. Nothing here can change billing data.
  TEXT

  # principal: who is calling, recorded in the audit log ("stdio", "http-token", later the signed-in user).
  def self.build(principal:, client: LagoApi::Client.from_config, environment: environment_label)
    MCP::Server.new(
      name: "lago-mcp",
      title: "Lago (read-only)",
      version: LagoMcp::VERSION,
      instructions: INSTRUCTIONS,
      tools: TOOLS,
      server_context: { lago: client, environment:, principal: }
    )
  end

  def self.environment_label(config = Rails.configuration.x.lago)
    label = config.environment.to_s.strip
    raise ConfigurationError, "LAGO_ENVIRONMENT is not set (for example: dev or prod)" if label.empty?

    label.upcase
  end
end
