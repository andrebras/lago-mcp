# frozen_string_literal: true

module Prompts
  # A weekly look at what needs attention in billing, for finance or a scheduled agent.
  class WeeklyBillingHealth < BasePrompt
    prompt_name "weekly_billing_health"
    title "Weekly billing health"
    description "A weekly report of what needs attention in billing: problems now and money owed."
    arguments []

    def self.tools_used
      %w[billing_health receivables]
    end

    def self.instructions(_args)
      <<~TEXT
        Write this week's billing health report.

        1. Call billing_health without since, so older problems still count: overdue invoices, failed payments,
           stale drafts and invoices Lago failed to generate.
        2. Call receivables with months set to 3, to see the overdue balance and how much was collected.

        Answer as a short report for finance:
        - One line first: "Healthy" if billing_health has no alerts, otherwise how many problems need action.
        - Problems that need action, most urgent first, each with the customer, invoice number and amount.
        - Money owed: the overdue balance per currency and the share of invoices collected, compared month by month.
        - Say what the tools could not check (for example a truncated list or a feature that needs a licence).
        - Keep the environment label the tools give (for example [PROD]) and quote amounts with their currency.
      TEXT
    end
  end
end
