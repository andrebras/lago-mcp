# frozen_string_literal: true

# Helpers for write-mode specs: a write client, a token signer and a server context with write mode on.
module WriteHelpers
  WRITE_SECRET = "test-write-secret-that-is-long-enough"

  # A minimal write tool for testing the preview/apply framework without a real Lago write endpoint.
  class FakeWriteTool < Tools::WriteTool
    tool_name "fake_write"
    writes "Fake write", destructive: false
    description "Renames a customer (test only)."
    input_schema(properties: { external_id: { type: "string" }, name: { type: "string" } },
                 required: %w[external_id name])

    class << self
      private

      def snapshot(lago:, external_id:, **)
        { customer: lago.customer(external_id) }
      end

      def state(snapshot)
        snapshot[:customer].slice("name")
      end

      def preview(snapshot, name:, **)
        ToolResult.new(text: "Rename #{snapshot[:customer]["name"]} to #{name}", data: { name: })
      end

      def perform(write:, idempotency_key:, external_id:, name:, **)
        write.send(:post, "customers", { customer: { external_id:, name: }, key: idempotency_key })
      end

      def applied(response, **)
        ToolResult.new(text: "Renamed to #{response.dig("customer", "name")}", data: response)
      end

      def summary(arguments)
        "rename customer #{arguments[:external_id]}"
      end
    end
  end

  def write_client
    LagoApi::WriteClient.new(api_key: "test-api-key", base_url: LagoHelpers::BASE_URL)
  end

  def estimate_client
    LagoApi::EstimateClient.new(api_key: "test-api-key", base_url: LagoHelpers::BASE_URL)
  end

  def confirmation_tokens
    ConfirmationToken.new(secret: WRITE_SECRET)
  end

  def write_mode(tools: [FakeWriteTool])
    WriteMode.new(client: write_client, estimates: estimate_client, tokens: confirmation_tokens, tools:)
  end

  def write_tool_context(**overrides)
    tool_context.merge(write: write_client, estimates: estimate_client, tokens: confirmation_tokens,
                       write_tools: McpServerFactory::WRITE_TOOLS + [FakeWriteTool], **overrides)
  end

  def call_write_tool(tool, context: write_tool_context, **arguments)
    delivered = JSON.parse(JSON.generate(arguments), symbolize_names: true)
    tool.call(**delivered, server_context: context)
  end

  # Applies a preview the way a client does after a person confirmed it.
  def apply_preview(preview_response, context: write_tool_context)
    token = preview_response.structured_content.fetch(:confirmation_token)
    call_write_tool(Tools::ApplyChange, context:, confirmation_token: token)
  end

  # Any request that is not a GET: previews must never make one. `estimate` names the one Lago estimate path
  # (LagoApi::EstimateClient, POST but stores nothing) a preview may also call.
  def a_write_request(estimate: nil)
    allowed = estimate && URI.join(LagoHelpers::BASE_URL, estimate).path
    a_request(:any, /lago\.test/).with { |request| request.method != :get && request.uri.path != allowed }
  end

  def stub_lago_write(method, path, body:, status: 200)
    stub_request(method, "#{LagoHelpers::BASE_URL}#{path}")
      .to_return(status:, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end
end

RSpec.configure do |config|
  config.include WriteHelpers
end
