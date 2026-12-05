# frozen_string_literal: true

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = ENV.fetch("CI", nil).present?
  config.consider_all_requests_local = true
  config.action_dispatch.show_exceptions = :rescuable
  config.active_support.deprecation = :stderr
  config.action_controller.raise_on_missing_callback_actions = true

  # Deterministic configuration for the test suite. Real values never reach tests.
  config.x.lago.api_key = "test-api-key"
  config.x.lago.api_url = "https://lago.test/api/v1/"
  config.x.lago.environment = "test"
  config.x.lago_compare.api_key = nil
  config.x.lago_compare.api_url = "https://lago-compare.test/api/v1/"
  config.x.lago_compare.environment = nil
  config.x.mcp.http_token = "test-http-token"
  config.x.mcp.allowed_hosts = ["www.example.com"]
  config.x.mcp.write_enabled = false
  config.x.mcp.write_secret = "test-write-secret-that-is-long-enough"
  config.x.mcp.tool_groups = "all"
end
