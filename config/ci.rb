# frozen_string_literal: true

# Steps for bin/ci. Keep them in sync with .github/workflows/ci.yml.
CI.run do
  step "Style: RuboCop", "bin/rubocop"
  step "Security: gem audit", "bin/bundler-audit"
  step "Security: Brakeman", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "Tests: RSpec", "bin/rspec"
end
