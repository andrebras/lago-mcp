# frozen_string_literal: true

require "rails_helper"

RSpec.describe WriteMode do
  def config(write_enabled:, write_secret: WriteHelpers::WRITE_SECRET)
    ActiveSupport::OrderedOptions.new.merge!(
      lago: Rails.configuration.x.lago,
      mcp: ActiveSupport::OrderedOptions.new.merge!(write_enabled:, write_secret:)
    )
  end

  it "is off by default" do
    expect(described_class.from_config).to be_nil
  end

  it "builds the write client, token signer and tools when switched on" do
    mode = described_class.from_config(config(write_enabled: true), tools: [WriteHelpers::FakeWriteTool])

    expect(mode.client).to be_a(LagoApi::WriteClient)
    expect(mode.estimates).to be_a(LagoApi::EstimateClient)
    expect(mode.tokens).to be_a(ConfirmationToken)
    expect(mode.tools).to eq([WriteHelpers::FakeWriteTool])
  end

  [nil, "", "too-short"].each do |secret|
    it "refuses to start in write mode with secret #{secret.inspect}" do
      expect { described_class.from_config(config(write_enabled: true, write_secret: secret)) }
        .to raise_error(McpServerFactory::ConfigurationError, /LAGO_MCP_WRITE_SECRET/)
    end
  end

  it "does not need a secret when write mode is off" do
    expect { described_class.verify!(config(write_enabled: false, write_secret: nil).mcp) }.not_to raise_error
  end
end
