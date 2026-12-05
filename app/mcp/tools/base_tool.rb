# frozen_string_literal: true

module Tools
  # Shared behaviour for every lago-mcp tool:
  #
  # * labels every answer with the Lago environment it came from ("[PROD] ...")
  # * returns both text (for people) and structured content (for programs)
  # * turns Lago API failures and refusals into readable tool errors instead of exceptions
  # * writes an audit log line for every call
  #
  # Subclasses declare their schema and implement `.execute(lago:, **arguments)`, returning a ToolResult.
  class BaseTool < MCP::Tool
    class << self
      def call(server_context:, **arguments)
        started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        details = {}
        response = respond(server_context, arguments, details)
        audit(server_context, arguments, response, started_at, details)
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

      # The tool's ToolResult, without the label, the audit line or error handling. MCP resources use it to
      # serve what a tool returns.
      def run(server_context, **arguments)
        execute(**execution_context(server_context), **arguments)
      end

      private

      # details: extra audit log fields a tool may add while it runs.
      def respond(server_context, arguments, details)
        environment = server_context[:environment]
        result = result_for(server_context, arguments, details)

        MCP::Tool::Response.new(
          [{ type: "text", text: "[#{environment}] #{result.text}" }],
          structured_content: { environment: }.merge(result.data)
        )
      rescue LagoApi::Error, Refused => e
        details[:lago_status] = e.status if e.is_a?(LagoApi::Error) && e.status
        MCP::Tool::Response.new([{ type: "text", text: "[#{environment}] #{e.message}" }], error: true)
      end

      # Read tools run `execute`; write tools override this to preview instead (see WriteTool).
      def result_for(server_context, arguments, _details)
        run(server_context, **arguments)
      end

      # What `execute` receives besides the tool arguments. A tool that needs more context overrides this.
      def execution_context(server_context)
        { lago: server_context[:lago] }
      end

      def audit(server_context, arguments, response, started_at, details)
        AuditLog.record(
          {
            tool: tool_name,
            principal: server_context[:principal],
            environment: server_context[:environment],
            arguments:,
            outcome: response.error? ? "error" : "ok",
            duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round
          }.merge(details),
          redact: redacted_arguments
        )
      end
    end
  end
end
