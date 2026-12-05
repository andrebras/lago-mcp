# frozen_string_literal: true

# Writes one structured log line per tool call or resource read: who asked, which tool or resource, in which
# Lago environment, with which arguments, and how it went. Arguments listed in `redact` are never logged.
class AuditLog
  EVENT = "mcp.tool_call"
  RESOURCE_EVENT = "mcp.resource_read"
  REDACTED = "[redacted]"

  # entry: { tool: (or resource:), principal:, environment:, arguments:, outcome:, duration_ms: }
  def self.record(entry, redact: [], event: EVENT, logger: Rails.logger)
    arguments = entry.fetch(:arguments).to_h { |key, value| [key, redact.include?(key) ? REDACTED : value] }

    logger.info({ event: }.merge(entry, arguments:).to_json)
  end
end
