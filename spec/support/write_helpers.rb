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

  def confirmation_tokens
    ConfirmationToken.new(secret: WRITE_SECRET)
  end

  def write_mode(tools: [FakeWriteTool])
    WriteMode.new(client: write_client, tokens: confirmation_tokens, tools:)
  end

  def write_tool_context(**overrides)
    tool_context.merge(write: write_client, tokens: confirmation_tokens, write_tools: [FakeWriteTool], **overrides)
  end

  def call_write_tool(tool, context: write_tool_context, **arguments)
    delivered = JSON.parse(JSON.generate(arguments), symbolize_names: true)
    tool.call(**delivered, server_context: context)
  end

  def stub_lago_write(method, path, body:, status: 200)
    stub_request(method, "#{LagoHelpers::BASE_URL}#{path}")
      .to_return(status:, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end
end

RSpec.configure do |config|
  config.include WriteHelpers
end
