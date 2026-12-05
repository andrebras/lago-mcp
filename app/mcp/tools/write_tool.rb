# frozen_string_literal: true

module Tools
  # Base for tools that change billing data. They only exist in write mode (LAGO_MCP_WRITE=true) and work in
  # two steps, so nothing changes before a person has seen exactly what will happen:
  #
  # 1. Calling the tool previews the change. It reads the Lago objects involved (GET requests only),
  #    describes what would change and returns a confirmation token. It never writes.
  # 2. apply_change, called with that token after a person confirmed, reads the same objects again,
  #    refuses if they changed since the preview, and only then makes the change.
  #
  # Subclasses call `writes "Title", destructive:` and implement, as private class methods:
  #
  #   snapshot(lago:, estimates:, **arguments) -> Hash of the Lago objects involved, read with GET requests
  #                                  only, plus Lago estimates that store nothing (LagoApi::EstimateClient)
  #   preview(snapshot, **arguments) -> ToolResult describing what would change
  #   perform(write:, snapshot:, idempotency_key:, **arguments) -> the Lago response
  #   applied(response, **arguments) -> ToolResult describing what Lago did
  #   summary(arguments)             -> one audit line made of IDs and codes, never free text
  #
  # and may override `state(snapshot)`: the part of the snapshot that must not change between preview and
  # apply (the whole snapshot by default).
  class WriteTool < BaseTool
    CONFIRM = <<~TEXT.squish
      Nothing has changed yet. Show this preview to the person you are working with. Only if they explicitly
      confirm it, call apply_change with the confirmation_token below. It expires in 10 minutes.
    TEXT

    class << self
      # Marks the tool as one that changes data; destructive: true when the change cannot be undone.
      def writes(display_title, destructive:)
        title(display_title)
        annotations(
          title: display_title,
          read_only_hint: false,
          destructive_hint: destructive,
          idempotent_hint: false,
          open_world_hint: true
        )
      end

      # Used by apply_change: compares the objects now with the objects at preview time.
      def state_digest(snapshot)
        Digest::SHA256.hexdigest(state(snapshot).to_json)
      end

      def apply(write:, snapshot:, idempotency_key:, arguments:)
        applied(perform(write:, snapshot:, idempotency_key:, **arguments), **arguments)
      end

      def read_state(server_context, arguments)
        snapshot(lago: server_context[:lago], estimates: server_context[:estimates], **arguments)
      end

      def audit_summary(arguments)
        summary(arguments)
      end

      private

      def state(snapshot)
        snapshot
      end

      def result_for(server_context, arguments, details)
        details[:phase] = "preview"
        details[:summary] = summary(arguments)
        snapshot = read_state(server_context, arguments)
        result = preview(snapshot, **arguments)
        token = server_context[:tokens].issue(
          ConfirmationToken::Payload.new(tool: tool_name, arguments:, environment: server_context[:environment],
                                         principal: server_context[:principal], state_digest: state_digest(snapshot))
        )

        ToolResult.new(
          text: "#{result.text}\n\n#{CONFIRM}\nconfirmation_token: #{token}",
          data: { preview: result.data, confirmation_token: token, expires_in_seconds: ConfirmationToken::TTL.to_i }
        )
      end
    end
  end
end
