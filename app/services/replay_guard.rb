# frozen_string_literal: true

# Best-effort guard against applying the same confirmation token twice. It lives in this process's memory,
# so another process or replica does not see it, and a restart forgets it. The state check in apply_change
# (the Lago objects must still look as they did at preview time) is the guard that works everywhere; this
# one also catches quick double calls for changes that leave no trace in that state.
module ReplayGuard
  STORE = ActiveSupport::Cache::MemoryStore.new(size: 4.megabytes)

  # True the first time a key is claimed within the token lifetime, false afterwards.
  def self.claim(key)
    STORE.write(key, true, unless_exist: true, expires_in: ConfirmationToken::TTL + 1.minute)
  end
end
