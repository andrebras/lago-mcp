# frozen_string_literal: true

module Tools
  # A tool declined to do what it was asked (for example an expired confirmation token). The message is
  # shown to the caller as a tool error, so it must be safe to show and say what to do next.
  class Refused < StandardError; end
end
