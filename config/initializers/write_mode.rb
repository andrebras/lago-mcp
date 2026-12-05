# frozen_string_literal: true

# Refuse to boot with write mode on but no signing secret, instead of failing on the first request.
Rails.application.config.after_initialize { WriteMode.verify! }
