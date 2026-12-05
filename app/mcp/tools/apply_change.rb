# frozen_string_literal: true

module Tools
  # The second step of every write: makes a change that a write tool previewed, from its confirmation token.
  class ApplyChange < BaseTool
    title "Apply a previewed change"
    annotations(
      title: "Apply a previewed change",
      read_only_hint: false,
      destructive_hint: true,
      idempotent_hint: false,
      open_world_hint: true
    )
    description <<~TEXT.squish
      Changes billing data in Lago: makes exactly the change that a write tool previewed. Only call it after
      you showed that preview to a person and they explicitly confirmed it in this conversation. Never call it
      on your own initiative, to retry a failed change, or to finish a task. Pass the confirmation_token from
      the preview unchanged. A token works once, expires after 10 minutes, and is refused if the customer,
      invoice or subscription changed since the preview; then run the preview again.
    TEXT
    input_schema(
      properties: {
        confirmation_token: { type: "string", minLength: 1, description: "The token from the confirmed preview" }
      },
      required: ["confirmation_token"]
    )

    class << self
      # The token is a short-lived credential: the audit log gets its digest instead.
      def redacted_arguments
        [:confirmation_token]
      end

      private

      def result_for(server_context, arguments, details)
        token = arguments.fetch(:confirmation_token)
        details[:phase] = "apply"
        details[:token_digest] = ConfirmationToken.digest(token).first(16)
        payload = verify(server_context, token)
        tool = write_tool(server_context, payload.tool)
        details[:applied_tool] = tool.tool_name
        details[:summary] = tool.audit_summary(payload.arguments)

        result = apply(server_context, tool, payload, idempotency_key(token))
        details[:lago_status] = "success"
        result
      end

      def verify(server_context, token)
        server_context[:tokens].verify(token, environment: server_context[:environment],
                                              principal: server_context[:principal])
      end

      def apply(server_context, tool, payload, key)
        snapshot = tool.read_state(lago: server_context[:lago], arguments: payload.arguments)
        unless tool.state_digest(snapshot) == payload.state_digest
          raise Refused, "Lago data changed since the preview, so nothing was changed. Run the preview again."
        end
        raise Refused, "This change was already applied with this confirmation token." unless ReplayGuard.claim(key)

        tool.apply(write: server_context[:write], snapshot:, idempotency_key: key, arguments: payload.arguments)
      end

      # Resolved from the tools this server offers, never from the token's text alone.
      def write_tool(server_context, name)
        server_context[:write_tools].find { |tool| tool.tool_name == name } ||
          raise(Refused, "This confirmation token is for a tool this server does not offer.")
      end

      # Derived from the token, so the same preview always maps to the same key.
      def idempotency_key(token)
        "lago-mcp-#{ConfirmationToken.digest(token).first(32)}"
      end
    end
  end
end
