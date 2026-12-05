# frozen_string_literal: true

module Tools
  # Shared behaviour for every lago-mcp tool:
  #
  # * labels every answer with the Lago environment it came from ("[PROD] ...")
  # * returns both text (for people) and structured content (for programs)
  # * turns Lago API failures into readable tool errors instead of exceptions
  # * writes an audit log line for every call
  #
  # Subclasses declare their schema and implement `.execute(lago:, **arguments)`, returning a ToolResult.
  class BaseTool < MCP::Tool
    class << self
      def call(server_context:, **arguments)
        started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        response = respond(server_context, arguments)
        audit(server_context, arguments, response, started_at)
        response
      end

      # Marks the tool as read-only for clients and sets its human-readable title.
      def read_only(display_title)
        title(display_title)
        annotations(
          title: display_title,
          read_only_hint: true,
          destructive_hint: false,
          idempotent_hint: true,
          open_world_hint: true
        )
      end

      # Arguments whose values must never reach the audit log (free text that may hold personal data).
      def redacted_arguments
        []
      end

      private

      def respond(server_context, arguments)
        environment = server_context[:environment]
        result = execute(**execution_context(server_context), **arguments)

        MCP::Tool::Response.new(
          [{ type: "text", text: "[#{environment}] #{result.text}" }],
          structured_content: { environment: }.merge(result.data)
        )
      rescue LagoApi::Error => e
        MCP::Tool::Response.new([{ type: "text", text: "[#{environment}] #{e.message}" }], error: true)
      end

      # What `execute` receives besides the tool arguments. A tool that needs more context overrides this.
      def execution_context(server_context)
        { lago: server_context[:lago] }
      end

      def audit(server_context, arguments, response, started_at)
        AuditLog.record(
          {
            tool: tool_name,
            principal: server_context[:principal],
            environment: server_context[:environment],
            arguments:,
            outcome: response.error? ? "error" : "ok",
            duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round
          },
          redact: redacted_arguments
        )
      end
    end
  end
end
