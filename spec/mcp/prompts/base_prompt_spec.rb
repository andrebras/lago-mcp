# frozen_string_literal: true

require "rails_helper"

# Prompts are fetched through the server, the way an MCP client fetches them.
RSpec.describe Prompts::BasePrompt do
  let(:server) { McpServerFactory.build(principal: "rspec", client: lago_client, environment: "TEST") }

  def rpc(method, params = {})
    server.handle({ jsonrpc: "2.0", id: 1, method:, params: })
  end

  def prompt_text(name, arguments = {})
    rpc("prompts/get", { name:, arguments: }).dig(:result, :messages, 0, :content, :text)
  end

  it "lists the prompts with their arguments" do
    prompts = rpc("prompts/list").dig(:result, :prompts)

    expect(prompts.pluck(:name)).to eq(%w[explain_charge preflight_plan_change weekly_billing_health])
    expect(prompts.first[:arguments].pluck(:name, :required)).to eq([["customer", true], ["invoice", false]])
  end

  it "names only tools the server registers" do
    registered = McpServerFactory::TOOLS.map(&:tool_name)

    McpServerFactory::PROMPTS.each do |prompt|
      expect(registered).to include(*prompt.tools_used), "#{prompt.name_value} names an unregistered tool"
    end
  end

  it "has no tools of its own" do
    expect(described_class.tools_used).to eq([])
  end

  describe "explain_charge" do
    it "asks for the invoice when one is given" do
      text = prompt_text("explain_charge", { customer: "acme", invoice: "ACM-001" })

      expect(text).to include('customer "acme" on invoice or amount "ACM-001"', "explain_invoice")
    end

    it "works from recent invoices without one" do
      expect(prompt_text("explain_charge", { customer: "acme" })).to include('customer "acme".')
    end

    it "refuses to run without a customer" do
      expect(rpc("prompts/get", { name: "explain_charge", arguments: {} })[:error])
        .to include(message: "Missing required arguments: customer")
    end
  end

  it "pre-flights a plan change without changing anything" do
    text = prompt_text("preflight_plan_change", { customer: "acme", target_plan: "pro_yearly" })

    expect(text).to include('"pro_yearly"', "do not change anything", "preview_plan_change tool is offered")
  end

  it "builds the weekly billing health report from billing_health and receivables" do
    text = prompt_text("weekly_billing_health")

    expect(text).to include("Call billing_health without since", "Call receivables")
  end
end
