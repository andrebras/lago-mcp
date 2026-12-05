# frozen_string_literal: true

module Resources
  # Shared behaviour for every lago-mcp resource, the resource side of Tools::BaseTool:
  #
  # * serves what a read-only tool returns, as text (labelled "[PROD] ...") and as JSON
  # * writes an audit log line for every read
  # * turns Lago API failures into readable MCP errors instead of "Internal error"
  #
  # A resource names the tool it serves in TOOL, and is offered only when that tool is offered.
  module Reading
    # The tools this resource always uses, by name, like Prompts::BasePrompt.tools_used.
    def tools_used
      [self::TOOL.tool_name]
    end

    private

    # Runs `tool` with `arguments` and returns its answer as two contents of `uri`: text and JSON.
    def read_tool(server_context, uri:, tool:, arguments: {})
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      environment = server_context[:environment]
      contents = labelled_contents(uri, environment, tool.run(server_context, **arguments))
      audit(server_context, arguments, "ok", started_at)
      contents
    rescue LagoApi::Error => e
      audit(server_context, arguments, "error", started_at)
      raise mcp_error(e, uri, environment)
    end

    def labelled_contents(uri, environment, result)
      [
        MCP::Resource::TextContents.new(uri:, mime_type: "text/plain", text: "[#{environment}] #{result.text}"),
        MCP::Resource::TextContents.new(uri:, mime_type: "application/json",
                                        text: JSON.generate({ environment: }.merge(result.data)))
      ]
    end

    # An explicit error code keeps the message (safe to show, see LagoApi::Error) in the JSON-RPC answer.
    def mcp_error(error, uri, environment)
      return MCP::Server::ResourceNotFoundError.new(uri) if error.is_a?(LagoApi::Error::NotFound)

      MCP::Server::RequestHandlerError.new(
        "[#{environment}] #{error.message}", nil,
        error_type: :internal_error, error_code: JsonRpcHandler::ErrorCode::INTERNAL_ERROR
      )
    end

    def audit(server_context, arguments, outcome, started_at)
      AuditLog.record(
        {
          resource: name_value,
          principal: server_context[:principal],
          environment: server_context[:environment],
          arguments:,
          outcome:,
          duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round
        },
        event: AuditLog::RESOURCE_EVENT
      )
    end
  end
end
