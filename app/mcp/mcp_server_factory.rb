# frozen_string_literal: true

# Builds the MCP server: the read-only Lago tools, bound to one Lago environment and one caller.
# An optional comparison environment (LAGO_COMPARE_*) adds the diff_environments tool, and only that tool reads it.
# Tool groups (LAGO_MCP_TOOL_GROUPS, see ToolGroups) narrow the read tools to what a role needs, and the prompts
# and resources to those whose tools are offered.
# In write mode (LAGO_MCP_WRITE=true) it also offers the write tools and apply_change, whatever the groups.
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
    Tools::PeriodClose,
    Tools::MetricCatalog,
    Tools::WebhookStatus,
    Tools::InvoiceLinks,
    Tools::TraceEvent,
    Tools::PreviewPlanChange
  ].freeze

  # Resources a client can attach as context; each serves what a read-only tool returns.
  RESOURCES = [Resources::Catalog].freeze
  RESOURCE_TEMPLATES = [Resources::Customer].freeze

  # Ready-made requests people pick in their client; each only tells the model which tools to call.
  PROMPTS = [Prompts::ExplainCharge, Prompts::PreflightPlanChange, Prompts::WeeklyBillingHealth].freeze

  INSTRUCTIONS = <<~TEXT.squish
    Access to Lago billing data for one environment, shown at the start of every answer
    (for example [PROD]). Start with find_customer when you only know a name or email. Amounts are in the
    invoice or plan currency. When diff_environments is offered, it also reads the pricing catalog of a second
    environment, named in its answer.
  TEXT

  # Tools that change billing data, offered only in write mode. Each one previews; apply_change writes.
  WRITE_TOOLS = [
    Tools::ChangeSubscription,
    Tools::IssueCreditNote,
    Tools::VoidInvoice,
    Tools::RetryInvoicePayment,
    Tools::ApplyCoupon,
    Tools::TopUpWallet
  ].freeze

  # Offered only in write mode too, but they hand out something sensitive instead of changing data, so they have
  # no preview and do not go through apply_change.
  WRITE_MODE_TOOLS = [Tools::CustomerPortalLink].freeze

  WRITE_INSTRUCTIONS = <<~TEXT.squish
    Write mode is on. Tools that are not marked read-only only preview a change and return a confirmation
    token; nothing changes until apply_change is called with it. Show every preview to the person you work
    with, and call apply_change only after they explicitly confirm that exact change. The exception is
    customer_portal_link: it returns a sensitive link directly. Call it only when the person asks for that link.
  TEXT

  # How the server reaches Lago, and whether write mode is on. Each part defaults to the configuration.
  # comparison: nil, or { lago:, environment: } for the second environment (see .comparison_from_config).
  # write: a WriteMode, or nil when write mode is off.
  Settings = Data.define(:client, :environment, :comparison, :write) do
    def initialize(client: LagoApi::Client.from_config, environment: McpServerFactory.environment_label,
                   comparison: McpServerFactory.comparison_from_config, write: WriteMode.from_config)
      if comparison && comparison[:environment] == environment
        raise ConfigurationError, "LAGO_COMPARE_ENVIRONMENT must differ from LAGO_ENVIRONMENT (both are #{environment})"
      end

      super
    end
  end

  # principal: who is calling, recorded in the audit log ("stdio", "http-token", later the signed-in user).
  # groups: tool group names (see ToolGroups); per-user sign-in will pass the signed-in person's groups.
  # settings: client:, environment:, comparison: and write: (see Settings), each optional.
  def self.build(principal:, groups: ToolGroups.from_config, **settings)
    settings = Settings.new(**settings)
    offered = tools(settings.comparison, settings.write, groups)
    MCP::Server.new(
      name: "lago-mcp",
      title: settings.write ? "Lago (write mode)" : "Lago (read-only)",
      version: LagoMcp::VERSION,
      instructions: instructions(settings.environment, settings.write),
      tools: offered,
      resources: ToolGroups.usable(RESOURCES, offered),
      resource_templates: ToolGroups.usable(RESOURCE_TEMPLATES, offered),
      prompts: ToolGroups.usable(PROMPTS, offered),
      server_context: server_context(principal, settings)
    )
  end

  # The read tools of the given groups (diff_environments too when a comparison environment is set), then the
  # write tools and write-mode tools only in write mode. Groups never filter those: write mode alone decides.
  def self.tools(comparison, write, groups)
    tools = ToolGroups.filter(comparison ? TOOLS + [Tools::DiffEnvironments] : TOOLS, groups)
    write ? tools + write.tools + WRITE_MODE_TOOLS + [Tools::ApplyChange] : tools
  end

  def self.instructions(environment, write)
    return "Read-only. #{INSTRUCTIONS} Nothing here can change billing data." unless write

    "[#{environment}] write mode. #{INSTRUCTIONS} #{WRITE_INSTRUCTIONS}"
  end

  def self.server_context(principal, settings)
    { lago: settings.client, environment: settings.environment, principal:, comparison: settings.comparison }
      .merge(write_context(settings.write))
  end

  def self.write_context(write)
    return {} unless write

    { write: write.client, estimates: write.estimates, tokens: write.tokens, write_tools: write.tools }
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
