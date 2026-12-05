# frozen_string_literal: true

# A signed, expiring record of one previewed change: which write tool, with which arguments, in which Lago
# environment, for which caller, and a digest of the Lago objects as they were at preview time.
#
# The server keeps no state between requests (the HTTP transport is stateless and may run on several
# replicas), so everything apply_change needs travels inside the token, and the signature stops anyone from
# changing it. The token proves that a preview was made, not that a person approved it: that step is up to
# the MCP client and the person using it.
class ConfirmationToken
  # The token was tampered with, expired, or belongs to another environment or caller.
  class Invalid < Tools::Refused; end

  PURPOSE = "lago_mcp_write"
  TTL = 10.minutes
  EXPIRED = "This confirmation token is invalid or has expired (tokens last 10 minutes). Run the preview again."

  # arguments: the tool's arguments exactly as previewed; apply_change uses these and nothing else.
  Payload = Data.define(:tool, :arguments, :environment, :principal, :state_digest)

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  def initialize(secret:)
    @verifier = ActiveSupport::MessageVerifier.new(secret, digest: "SHA256", serializer: JSON, url_safe: true)
  end

  def issue(payload)
    verifier.generate(payload.to_h.merge(nonce: SecureRandom.uuid), purpose: PURPOSE, expires_in: TTL)
  end

  def verify(token, environment:, principal:)
    data = verifier.verified(token.to_s, purpose: PURPOSE) || raise(Invalid, EXPIRED)
    raise Invalid, "This confirmation token was issued for another Lago environment." unless
      data["environment"] == environment
    raise Invalid, "This confirmation token was issued to another caller." unless data["principal"] == principal

    Payload.new(tool: data["tool"], arguments: data["arguments"].deep_symbolize_keys, environment:, principal:,
                state_digest: data["state_digest"])
  end

  private

  attr_reader :verifier
end
