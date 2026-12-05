# frozen_string_literal: true

require "rails_helper"

# Resources are read through the server, the way an MCP client reads them.
RSpec.describe Resources::Reading do
  let(:server) { McpServerFactory.build(principal: "rspec", client: lago_client, environment: "TEST") }

  def rpc(method, params = {})
    server.handle({ jsonrpc: "2.0", id: 1, method:, params: })
  end

  def read(uri)
    rpc("resources/read", { uri: })
  end

  def stub_empty_catalog
    stub_lago("plans", body: { plans: [] })
    stub_lago("add_ons", body: { add_ons: [] })
    stub_lago("coupons", body: { coupons: [] })
  end

  it "lists the catalog resource and the customer template" do
    expect(rpc("resources/list").dig(:result, :resources).pluck(:uri)).to eq(["lago://catalog"])
    expect(rpc("resources/templates/list").dig(:result, :resourceTemplates).pluck(:uriTemplate))
      .to eq(["lago://customer/{external_id}"])
  end

  it "serves the plan catalog as labelled text and as JSON" do
    stub_empty_catalog

    contents = read("lago://catalog").dig(:result, :contents)

    expect(contents.pluck(:mimeType)).to eq(%w[text/plain application/json])
    expect(contents.first[:text]).to start_with("[TEST] Plans: none")
    expect(JSON.parse(contents.last[:text])).to include("environment" => "TEST", "plans" => [])
  end

  it "audit-logs every read as a resource read" do
    stub_empty_catalog
    allow(AuditLog).to receive(:record)

    read("lago://catalog")

    expect(AuditLog).to have_received(:record)
      .with(hash_including(resource: "catalog", principal: "rspec", outcome: "ok"), event: "mcp.resource_read")
  end

  describe "lago://customer/{external_id}" do
    it "serves the customer_overview snapshot for the decoded external ID" do
      stub_lago("customers/acme%20eu", body: { customer: customer_payload(external_id: "acme eu") })
      stub_lago("subscriptions", body: { subscriptions: [] })
      stub_lago("wallets", body: { wallets: [] })
      stub_lago("applied_coupons", body: { applied_coupons: [] })
      stub_lago("invoices", body: { invoices: [] })

      contents = read("lago://customer/acme%20eu").dig(:result, :contents)

      expect(contents.first).to include(uri: "lago://customer/acme%20eu")
      expect(contents.first[:text]).to start_with("[TEST] Customer: Acme Inc (external_id: acme eu)")
    end

    it "answers resource not found for an unknown customer" do
      stub_lago("customers/ghost", body: {}, status: 404)

      error = read("lago://customer/ghost")[:error]

      expect(error).to include(code: -32_602, message: "Resource not found: lago://customer/ghost")
    end

    it "answers resource not found for a malformed external ID" do
      expect(read("lago://customer/acme%zz")[:error]).to include(code: -32_602)
    end

    it "keeps Lago's readable message for other failures" do
      stub_lago("customers/acme", body: {}, status: 401)
      allow(AuditLog).to receive(:record)

      error = read("lago://customer/acme")[:error]

      expect(error).to include(code: -32_603, message: start_with("[TEST] Lago refused the API key"))
      expect(AuditLog).to have_received(:record).with(hash_including(outcome: "error"), event: "mcp.resource_read")
    end
  end
end
