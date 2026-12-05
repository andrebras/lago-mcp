# frozen_string_literal: true

Rails.application.routes.draw do
  # Load balancer and Kubernetes probes.
  get "up" => "rails/health#show", as: :rails_health_check

  # MCP Streamable HTTP transport (stateless: every request is a single exchange).
  post "mcp" => "mcp#handle"
end
