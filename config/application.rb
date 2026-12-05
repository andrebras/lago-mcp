# frozen_string_literal: true

require_relative "boot"

require "rails"
require "action_controller/railtie"

Bundler.require(*Rails.groups)

# lago-mcp: a read-only Model Context Protocol server for Lago billing data.
module LagoMcp
  VERSION = "0.1.0"

  # Rails application. Only Action Controller is loaded: no database, views or assets.
  class Application < Rails::Application
    config.load_defaults 8.1
    config.api_only = true
    config.time_zone = "UTC"

    # Logs go to stderr so they never mix with the stdio transport, which owns stdout.
    config.logger = ActiveSupport::TaggedLogging.logger($stderr) unless Rails.env.test?

    # Lago connection. Each running server talks to exactly one Lago environment.
    config.x.lago.api_key = ENV.fetch("LAGO_API_KEY", nil)
    config.x.lago.api_url = ENV.fetch("LAGO_API_URL", "https://api.getlago.com/api/v1/")
    config.x.lago.environment = ENV.fetch("LAGO_ENVIRONMENT", nil)

    # Optional second Lago environment, read only by the diff_environments tool. Off unless the key is set.
    config.x.lago_compare.api_key = ENV.fetch("LAGO_COMPARE_API_KEY", nil)
    config.x.lago_compare.api_url = ENV.fetch("LAGO_COMPARE_API_URL", config.x.lago.api_url)
    config.x.lago_compare.environment = ENV.fetch("LAGO_COMPARE_ENVIRONMENT", nil)

    # HTTP transport. Disabled unless a bearer token is configured.
    config.x.mcp.http_token = ENV.fetch("MCP_HTTP_TOKEN", nil)
    config.x.mcp.allowed_hosts = ENV.fetch("MCP_ALLOWED_HOSTS", "").split(",").map(&:strip).reject(&:empty?)

    # Write tools. Off unless LAGO_MCP_WRITE is exactly "true"; then LAGO_MCP_WRITE_SECRET, which signs
    # confirmation tokens, is required (see WriteMode).
    config.x.mcp.write_enabled = ENV.fetch("LAGO_MCP_WRITE", "false") == "true"
    config.x.mcp.write_secret = ENV.fetch("LAGO_MCP_WRITE_SECRET", nil)

    # Tool groups the server offers (comma-separated; see ToolGroups). Unknown groups stop the server at boot.
    config.x.mcp.tool_groups = ENV.fetch("LAGO_MCP_TOOL_GROUPS", "all")
  end
end
