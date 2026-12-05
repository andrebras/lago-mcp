# frozen_string_literal: true

require "rails_helper"

RSpec.describe ToolGroups do
  def names_for(*groups, tools: McpServerFactory::TOOLS)
    described_class.filter(tools, groups).map(&:tool_name)
  end

  describe ".parse" do
    it "reads a comma-separated list, ignoring case, spaces and repeats" do
      expect(described_class.parse(" Support, finance,support ")).to eq(%w[support finance])
    end

    it "refuses unknown groups" do
      expect { described_class.parse("support,sales") }
        .to raise_error(McpServerFactory::ConfigurationError, /Unknown tool group\(s\) in LAGO_MCP_TOOL_GROUPS: sales/)
    end

    it "refuses an empty list" do
      expect { described_class.parse(" , ") }.to raise_error(McpServerFactory::ConfigurationError, /empty/)
    end
  end

  it "reads the groups from configuration" do
    expect(described_class.from_config(ActiveSupport::OrderedOptions.new.merge!(tool_groups: "finance")))
      .to eq(["finance"])
  end

  describe ".filter" do
    it "gives support the customer-facing tools" do
      expect(names_for("support")).to include("find_customer", "explain_invoice", "upcoming_invoice")
      expect(names_for("support")).not_to include("revenue_report", "receivables", "billing_health")
    end

    it "gives finance the money tools" do
      expect(names_for("finance")).to include("revenue_report", "receivables", "billing_health", "explain_invoice")
      expect(names_for("finance")).not_to include("customer_timeline", "current_usage")
    end

    it "offers the union of several groups" do
      expect(names_for("support", "finance")).to include("customer_timeline", "revenue_report")
    end

    it "gives developer and all every registered tool, including diff_environments" do
      tools = McpServerFactory::TOOLS + [Tools::DiffEnvironments]

      expect(names_for("developer", tools:)).to eq(tools.map(&:tool_name))
      expect(names_for("all", tools:)).to eq(tools.map(&:tool_name))
    end
  end

  describe ".usable" do
    it "keeps a prompt only when every tool it always names is offered" do
      offered = [Tools::BillingHealth, Tools::Receivables]

      expect(described_class.usable(McpServerFactory::PROMPTS, offered)).to eq([Prompts::WeeklyBillingHealth])
    end

    it "keeps a resource only when the tool it serves is offered" do
      offered = [Tools::CustomerOverview]

      expect(described_class.usable(McpServerFactory::RESOURCES, offered)).to eq([])
      expect(described_class.usable(McpServerFactory::RESOURCE_TEMPLATES, offered)).to eq([Resources::Customer])
    end
  end
end
