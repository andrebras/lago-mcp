# frozen_string_literal: true

require "rails_helper"

RSpec.describe AuditLog do
  let(:logger) { instance_spy(ActiveSupport::Logger) }
  let(:entry) do
    { tool: "find_customer", principal: "stdio", environment: "PROD", arguments: { query: "jane@acme.test", limit: 5 },
      outcome: "ok", duration_ms: 12 }
  end

  it "writes one JSON line with who, what, where and how it went" do
    described_class.record(entry, logger:)

    expect(logger).to have_received(:info) do |line|
      expect(JSON.parse(line)).to include(
        "event" => "mcp.tool_call", "tool" => "find_customer", "principal" => "stdio", "environment" => "PROD",
        "outcome" => "ok", "duration_ms" => 12
      )
    end
  end

  it "redacts the arguments it is told to" do
    described_class.record(entry, redact: [:query], logger:)

    expect(logger).to have_received(:info) do |line|
      expect(JSON.parse(line)["arguments"]).to eq("query" => "[redacted]", "limit" => 5)
    end
  end

  it "names resource reads with their own event" do
    described_class.record(entry.except(:tool).merge(resource: "catalog"), event: described_class::RESOURCE_EVENT,
                                                                           logger:)

    expect(logger).to have_received(:info) do |line|
      expect(JSON.parse(line)).to include("event" => "mcp.resource_read", "resource" => "catalog")
    end
  end
end
