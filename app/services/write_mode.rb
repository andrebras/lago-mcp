# frozen_string_literal: true

# Everything the write tools need, present only when write mode is on (LAGO_MCP_WRITE=true):
# the Lago write client, the estimate client for previews, the confirmation token signer and the write tools.
WriteMode = Data.define(:client, :estimates, :tokens, :tools) do
  # Long enough to resist guessing; `openssl rand -hex 32` gives 64 characters.
  self::MIN_SECRET_LENGTH = 32

  # nil when write mode is off.
  def self.from_config(config = Rails.configuration.x, tools: McpServerFactory::WRITE_TOOLS)
    verify!(config.mcp)
    return unless config.mcp.write_enabled

    new(client: LagoApi::WriteClient.from_config(config.lago),
        estimates: LagoApi::EstimateClient.from_config(config.lago),
        tokens: ConfirmationToken.new(secret: config.mcp.write_secret), tools:)
  end

  # Called at boot too (config/initializers/write_mode.rb), so a misconfigured server never starts.
  def self.verify!(mcp_config = Rails.configuration.x.mcp)
    return unless mcp_config.write_enabled
    return if mcp_config.write_secret.to_s.length >= self::MIN_SECRET_LENGTH

    raise McpServerFactory::ConfigurationError,
          "LAGO_MCP_WRITE=true needs LAGO_MCP_WRITE_SECRET (at least #{self::MIN_SECRET_LENGTH} characters)"
  end
end
