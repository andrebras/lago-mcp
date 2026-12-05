# frozen_string_literal: true

module Tools
  # The customer's active subscriptions, capped so one tool call never fans out into too many Lago requests.
  module ActiveSubscriptions
    LIMIT = 5

    module_function

    def of(lago, external_customer_id)
      lago.subscriptions(external_customer_id:, status: ["active"]).first(LIMIT)
    end
  end
end
