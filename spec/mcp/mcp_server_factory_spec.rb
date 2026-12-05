# frozen_string_literal: true

require "rails_helper"

RSpec.describe McpServerFactory do
  subject(:server) { described_class.build(principal: "rspec", client: lago_client) }

  let(:listed_tools) { server.handle({ jsonrpc: "2.0", id: 1, method: "tools/list" }).dig(:result, :tools) }

  it "offers the read-only Lago tools" do
    expect(listed_tools.pluck(:name)).to contain_exactly(
      "find_customer", "customer_overview", "customer_timeline", "explain_invoice", "list_subscriptions",
      "get_subscription", "current_usage", "upcoming_invoice", "plan_catalog", "billing_health"
    )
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

  describe ".environment_label" do
    it "refuses to start without LAGO_ENVIRONMENT" do
      config = ActiveSupport::OrderedOptions.new.merge!(environment: " ")

      expect { described_class.environment_label(config) }
        .to raise_error(McpServerFactory::ConfigurationError, /LAGO_ENVIRONMENT/)
    end
  end
end
