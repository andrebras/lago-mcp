# frozen_string_literal: true

require "rails_helper"

RSpec.describe McpServerFactory do
  subject(:server) { described_class.build(principal: "rspec", client: lago_client) }

  let(:listed_tools) { server.handle({ jsonrpc: "2.0", id: 1, method: "tools/list" }).dig(:result, :tools) }

  it "offers the read-only Lago tools" do
    expect(listed_tools.pluck(:name)).to contain_exactly(
      "find_customer", "customer_overview", "customer_timeline", "explain_invoice", "list_subscriptions",
      "get_subscription", "current_usage", "upcoming_invoice", "plan_catalog", "billing_health", "revenue_report",
      "receivables", "credits_and_liabilities", "period_close", "metric_catalog", "webhook_status", "invoice_links",
      "trace_event", "preview_plan_change"
    )
  end

  it "offers diff_environments only when a comparison environment is configured" do
    compared = described_class.build(principal: "rspec", client: lago_client,
                                     comparison: { lago: lago_client, environment: "PROD" })
    names = compared.handle({ jsonrpc: "2.0", id: 1, method: "tools/list" }).dig(:result, :tools).pluck(:name)

    expect(listed_tools.pluck(:name)).not_to include("diff_environments")
    expect(names).to include("diff_environments")
  end

  it "offers only the tools of the given groups" do
    support = described_class.build(principal: "rspec", groups: ["support"], client: lago_client)
    names = support.handle({ jsonrpc: "2.0", id: 1, method: "tools/list" }).dig(:result, :tools).pluck(:name)

    expect(names).to include("customer_overview")
    expect(names).not_to include("revenue_report")
  end

  it "offers only the prompts whose tools the groups offer" do
    finance = described_class.build(principal: "rspec", groups: ["finance"], client: lago_client)
    names = finance.handle({ jsonrpc: "2.0", id: 1, method: "prompts/list" }).dig(:result, :prompts).pluck(:name)

    expect(names).to contain_exactly("explain_charge", "weekly_billing_health")
  end

  it "refuses a comparison environment with the same label" do
    expect { described_class.build(principal: "rspec", client: lago_client, comparison: { environment: "TEST" }) }
      .to raise_error(McpServerFactory::ConfigurationError, /must differ/)
  end

  it "marks every tool as read-only and non-destructive" do
    expect(listed_tools.pluck(:annotations)).to all(include(readOnlyHint: true, destructiveHint: false))
  end

  it "runs tools against the configured environment" do
    stub_lago("customers/acme", body: { customer: customer_payload })

    result = server.handle(
      { jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "find_customer", arguments: { query: "acme" } } }
    )

    expect(result.dig(:result, :content, 0, :text)).to start_with("[TEST]")
  end

  describe "write mode" do
    let(:tool_names) { listed_tools.pluck(:name) }

    it "is off by default: no write tool and no apply_change" do
      expect(tool_names).not_to include("apply_change", "fake_write", "customer_portal_link")
      expect(server.title).to eq("Lago (read-only)")
      expect(server.instructions).to include("Nothing here can change billing data.")
    end

    context "when switched on" do
      subject(:server) { described_class.build(principal: "rspec", client: lago_client, write: write_mode) }

      it "adds the write tools, customer_portal_link and apply_change, marked as not read-only" do
        write_tools = listed_tools.select { |tool| tool[:name].in?(%w[fake_write customer_portal_link apply_change]) }

        expect(write_tools.size).to eq(3)
        expect(write_tools.pluck(:annotations)).to all(include(readOnlyHint: false))
      end

      it "offers the write tools whatever the tool groups" do
        support = described_class.build(principal: "rspec", groups: ["support"], client: lago_client, write: write_mode)
        names = support.handle({ jsonrpc: "2.0", id: 1, method: "tools/list" }).dig(:result, :tools).pluck(:name)

        expect(names).to include("fake_write", "customer_portal_link", "apply_change")
        expect(names).not_to include("revenue_report")
      end

      it "shows write mode in the title and the instructions" do
        expect(server.title).to eq("Lago (write mode)")
        expect(server.instructions).to start_with("[TEST] write mode.").and include("explicitly confirm")
      end
    end
  end

  describe ".environment_label" do
    it "refuses to start without LAGO_ENVIRONMENT" do
      config = ActiveSupport::OrderedOptions.new.merge!(environment: " ")

      expect { described_class.environment_label(config) }
        .to raise_error(McpServerFactory::ConfigurationError, /LAGO_ENVIRONMENT/)
    end
  end

  describe ".comparison_from_config" do
    def compare_config(**values)
      ActiveSupport::OrderedOptions.new.merge!(api_url: "https://lago-compare.test/api/v1/", **values)
    end

    it "is off without LAGO_COMPARE_API_KEY" do
      expect(described_class.comparison_from_config).to be_nil
    end

    it "builds a labelled client for the comparison environment" do
      comparison = described_class.comparison_from_config(compare_config(api_key: "key", environment: " prod "))

      expect(comparison).to include(environment: "PROD", lago: an_instance_of(LagoApi::Client))
    end

    it "refuses a comparison key without LAGO_COMPARE_ENVIRONMENT" do
      expect { described_class.comparison_from_config(compare_config(api_key: "key", environment: "")) }
        .to raise_error(McpServerFactory::ConfigurationError, /LAGO_COMPARE_ENVIRONMENT/)
    end
  end
end
