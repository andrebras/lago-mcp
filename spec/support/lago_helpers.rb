# frozen_string_literal: true

# Helpers to stub the Lago API at the HTTP boundary and to call tools the way a transport does.
module LagoHelpers
  BASE_URL = "https://lago.test/api/v1/"

  def lago_client(retries: 0)
    LagoApi::Client.new(api_key: "test-api-key", base_url: BASE_URL, retries:)
  end

  def stub_lago(path, body:, query: hash_including({}), status: 200)
    stub_request(:get, "#{BASE_URL}#{path}")
      .with(query:)
      .to_return(status:, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end

  def tool_context
    { lago: lago_client, environment: "TEST", principal: "rspec" }
  end

  # Arguments go through JSON with symbolized keys, exactly as the MCP transports deliver them.
  def call_tool(tool, **arguments)
    delivered = JSON.parse(JSON.generate(arguments), symbolize_names: true)
    tool.call(**delivered, server_context: tool_context)
  end

  def text_of(response)
    response.content.first.fetch(:text)
  end
end

RSpec.configure do |config|
  config.include LagoHelpers
end
