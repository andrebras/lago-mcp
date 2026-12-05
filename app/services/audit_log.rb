# frozen_string_literal: true

# Writes one structured log line per tool call: who asked, which tool, in which Lago environment,
# with which arguments, and how it went. Arguments listed in `redact` are never logged.
class AuditLog
  EVENT = "mcp.tool_call"
  REDACTED = "[redacted]"

  # entry: { tool:, principal:, environment:, arguments:, outcome:, duration_ms: }
  def self.record(entry, redact: [], logger: Rails.logger)
    arguments = entry.fetch(:arguments).to_h { |key, value| [key, redact.include?(key) ? REDACTED : value] }

    logger.info({ event: EVENT }.merge(entry, arguments:).to_json)
  end
end
