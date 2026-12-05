# frozen_string_literal: true

# MCP over Streamable HTTP, in stateless mode: every POST is one JSON-RPC exchange, so the app can run
# any number of processes and replicas without sticky sessions.
#
# Authentication is a shared bearer token for now (MCP_HTTP_TOKEN). Without it the endpoint is off.
# Per-user sign-in (OAuth with Google SSO) replaces it before anyone outside engineering gets access.
class McpController < ApplicationController
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :require_http_transport_enabled
  before_action :authenticate_caller

  def handle
    status, headers, body = transport.handle_request(request)

    headers.each { |name, value| response.set_header(name, value) }
    self.status = status
    self.response_body = Array(body).join
  end

  private

  def transport
    MCP::Server::Transports::StreamableHTTPTransport.new(
      McpServerFactory.build(principal: "http-token"),
      stateless: true,
      enable_json_response: true,
      serve_subscriptions_listen: false,
      # Without MCP_ALLOWED_HOSTS only loopback hosts pass the SDK's DNS-rebinding check.
      allowed_hosts: Rails.configuration.x.mcp.allowed_hosts.presence
    )
  end

  def expected_token
    Rails.configuration.x.mcp.http_token
  end

  def require_http_transport_enabled
    head :service_unavailable if expected_token.blank?
  end

  def authenticate_caller
    authenticate_or_request_with_http_token("lago-mcp") do |token, _options|
      ActiveSupport::SecurityUtils.secure_compare(token, expected_token)
    end
  end
end
