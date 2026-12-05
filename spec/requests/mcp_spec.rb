# frozen_string_literal: true

require "rails_helper"

RSpec.describe "MCP over HTTP" do
  let(:headers) do
    {
      "Authorization" => "Bearer test-http-token",
      "Accept" => "application/json, text/event-stream",
      "Content-Type" => "application/json"
    }
  end
  let(:initialize_request) do
    {
      jsonrpc: "2.0",
      id: 1,
      method: "initialize",
      params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "rspec", version: "1.0" } }
    }
  end

  def post_mcp(body, request_headers = headers)
    post "/mcp", params: body.to_json, headers: request_headers
  end

  it "answers the MCP handshake" do
    post_mcp(initialize_request)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("result", "serverInfo", "name")).to eq("lago-mcp")
  end

  it "rejects callers without the token" do
    post_mcp(initialize_request, headers.except("Authorization"))

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects callers with a wrong token" do
    post_mcp(initialize_request, headers.merge("Authorization" => "Bearer wrong"))

    expect(response).to have_http_status(:unauthorized)
  end

  context "when no token is configured" do
    around do |example|
      original = Rails.configuration.x.mcp.http_token
      Rails.configuration.x.mcp.http_token = nil
      example.run
    ensure
      Rails.configuration.x.mcp.http_token = original
    end

    it "keeps the HTTP transport switched off" do
      post_mcp(initialize_request)

      expect(response).to have_http_status(:service_unavailable)
    end
  end

  it "serves the health check without authentication" do
    get "/up"

    expect(response).to have_http_status(:ok)
  end
end
