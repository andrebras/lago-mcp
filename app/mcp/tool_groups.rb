# frozen_string_literal: true

# Tool groups by role, so each kind of user only sees the read-only tools they need. A server offers the union of
# its groups (LAGO_MCP_TOOL_GROUPS, default "all"); later, per-user sign-in can pass groups per person instead.
#
# Groups list tool names, not classes, so a name whose tool is not registered (not merged yet, or offered only
# with optional configuration) is simply left out. Write tools are not governed by groups: write mode
# (LAGO_MCP_WRITE) alone decides whether they are offered.
module ToolGroups
  SUPPORT = %w[
    find_customer customer_overview customer_timeline explain_invoice list_subscriptions get_subscription
    current_usage upcoming_invoice plan_catalog invoice_links
  ].freeze

  FINANCE = %w[
    find_customer customer_overview explain_invoice revenue_report receivables credits_and_liabilities
    period_close billing_health plan_catalog
  ].freeze

  # nil: every read-only tool the server registers. Developers see everything, including diagnostics such as
  # customer_timeline, diff_environments, trace_event, metric_catalog and webhook_status.
  GROUPS = { "support" => SUPPORT, "finance" => FINANCE, "developer" => nil, "all" => nil }.freeze

  module_function

  # "support, finance" -> ["support", "finance"]. Refuses unknown groups, so a typo never starts a server with
  # the wrong tools.
  def parse(value)
    groups = value.to_s.split(",").map { |group| group.strip.downcase }.reject(&:empty?).uniq
    unknown = groups - GROUPS.keys
    raise McpServerFactory::ConfigurationError, "LAGO_MCP_TOOL_GROUPS is empty" if groups.empty?
    if unknown.any?
      raise McpServerFactory::ConfigurationError,
            "Unknown tool group(s) in LAGO_MCP_TOOL_GROUPS: #{unknown.join(", ")} (known: #{GROUPS.keys.join(", ")})"
    end

    groups
  end

  def from_config(config = Rails.configuration.x.mcp)
    parse(config.tool_groups)
  end

  # The tools out of `tools` that any of `groups` includes, in their original order.
  def filter(tools, groups)
    names = groups.map { |group| GROUPS.fetch(group) }
    return tools if names.include?(nil)

    allowed = names.flatten
    tools.select { |tool| allowed.include?(tool.tool_name) }
  end

  # The prompts or resources out of `items` whose tools (tools_used) are all among the offered `tools`, so groups
  # narrow them too: a prompt never asks for a tool the server hides, and a resource never serves one.
  def usable(items, tools)
    names = tools.map(&:tool_name)
    items.select { |item| (item.tools_used - names).empty? }
  end
end
