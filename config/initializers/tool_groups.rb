# frozen_string_literal: true

# Refuse to boot with an unknown tool group, instead of failing on the first request.
Rails.application.config.after_initialize { ToolGroups.from_config }
