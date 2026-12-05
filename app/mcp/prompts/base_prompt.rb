# frozen_string_literal: true

module Prompts
  # Shared behaviour for every lago-mcp prompt. A prompt is a ready-made request a person picks in their MCP client
  # (often as a slash command). It never reads Lago itself: it tells the model which read-only tools to call, in
  # which order, and how to present the answer. The tool calls it leads to are audit-logged as usual.
  #
  # Subclasses declare `arguments` and implement `.instructions(args)`, returning the request text.
  class BasePrompt < MCP::Prompt
    # Tools a prompt always names; a spec checks that each one is registered, and the server offers the prompt
    # only when all of them are offered (see ToolGroups.usable). Tools it names only "if offered" are left
    # out.
    def self.tools_used
      []
    end

    # The server context is not needed: the text is the same in every environment.
    def self.template(args, **)
      text = instructions((args || {}).transform_keys(&:to_sym))

      MCP::Prompt::Result.new(
        description: description,
        messages: [MCP::Prompt::Message.new(role: "user", content: MCP::Content::Text.new(text))]
      )
    end
  end
end
