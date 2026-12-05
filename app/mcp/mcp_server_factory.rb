# frozen_string_literal: true

# Builds the MCP server: the read-only Lago tools, bound to one Lago environment and one caller.
# An optional comparison environment (LAGO_COMPARE_*) adds the diff_environments tool, and only that tool reads it.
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
    Tools::BillingHealth,
    Tools::RevenueReport,
    Tools::Receivables,
    Tools::CreditsAndLiabilities,
    Tools::PeriodClose
  ].freeze

  INSTRUCTIONS = <<~TEXT.squish
    Read-only access to Lago billing data for one environment, shown at the start of every answer
    (for example [PROD]). Start with find_customer when you only know a name or email. Amounts are in the
    invoice or plan currency. Nothing here can change billing data. When diff_environments is offered, it also
    reads the pricing catalog of a second environment, named in its answer.
  TEXT

  # principal: who is calling, recorded in the audit log ("stdio", "http-token", later the signed-in user).
  # comparison: nil, or { lago:, environment: } for the second environment (see .comparison_from_config).
  def self.build(principal:, client: LagoApi::Client.from_config, environment: environment_label,
                 comparison: comparison_from_config)
    if comparison && comparison[:environment] == environment
      raise ConfigurationError, "LAGO_COMPARE_ENVIRONMENT must differ from LAGO_ENVIRONMENT (both are #{environment})"
    end

    MCP::Server.new(
      name: "lago-mcp",
      title: "Lago (read-only)",
      version: LagoMcp::VERSION,
      instructions: INSTRUCTIONS,
      tools: comparison ? TOOLS + [Tools::DiffEnvironments] : TOOLS,
      server_context: { lago: client, environment:, principal:, comparison: }
    )
  end

  def self.environment_label(config = Rails.configuration.x.lago)
    label = config.environment.to_s.strip
    raise ConfigurationError, "LAGO_ENVIRONMENT is not set (for example: dev or prod)" if label.empty?

    label.upcase
  end

  # The comparison environment, or nil when LAGO_COMPARE_API_KEY is not set.
  def self.comparison_from_config(config = Rails.configuration.x.lago_compare)
    return if config.api_key.blank?

    label = config.environment.to_s.strip
    raise ConfigurationError, "LAGO_COMPARE_ENVIRONMENT is not set (for example: prod)" if label.empty?

    { lago: LagoApi::Client.new(api_key: config.api_key, base_url: config.api_url), environment: label.upcase }
  end
end
