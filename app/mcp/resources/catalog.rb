# frozen_string_literal: true

module Resources
  # lago://catalog: the pricing catalog (plans, add-ons, coupons), the same as the plan_catalog tool.
  class Catalog < MCP::Resource
    extend Reading

    TOOL = Tools::PlanCatalog

    uri "lago://catalog"
    resource_name "catalog"
    title "Plan catalog"
    description "The pricing catalog of this Lago environment: plans, add-ons and coupons (plan_catalog tool)."
    mime_type "text/plain"

    def self.contents(server_context:)
      read_tool(server_context, uri:, tool: TOOL)
    end
  end
end
