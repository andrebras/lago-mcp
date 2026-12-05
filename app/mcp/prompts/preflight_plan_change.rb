# frozen_string_literal: true

module Prompts
  # "What happens if we move this customer to that plan?", checked before anyone changes anything.
  class PreflightPlanChange < BasePrompt
    prompt_name "preflight_plan_change"
    title "Pre-flight a plan change"
    description "Check what moving a customer to another plan would change, before anyone changes it."
    arguments [
      MCP::Prompt::Argument.new(name: "customer", required: true,
                                description: "The customer's name, email or external ID"),
      MCP::Prompt::Argument.new(name: "target_plan", required: true, description: "The code of the plan to move to")
    ]

    def self.tools_used
      %w[find_customer customer_overview get_subscription plan_catalog upcoming_invoice]
    end

    def self.instructions(args)
      <<~TEXT
        Pre-flight a plan change: what would happen if the customer "#{args[:customer]}" moved to the plan
        "#{args[:target_plan]}"? Only look; do not change anything, even if a tool that could is offered.

        1. Call find_customer to get the customer's external ID (skip it if "#{args[:customer]}" already is one).
        2. Call customer_overview, then get_subscription for the active subscription that would change. If there
           are several, list them and ask which. Note any plan change already pending.
        3. Call plan_catalog and compare the current plan with "#{args[:target_plan]}": base price, interval and
           usage charges. If the target plan does not exist, say so and stop.
        4. If a preview_plan_change tool is offered, call it for the exact effect. If not, say the comparison
           below is an estimate.
        5. Call upcoming_invoice to show what the customer is on track to pay now.

        Answer as a short checklist for whoever will make the change:
        - Current plan and target plan, side by side (price, interval, usage charges that differ).
        - What the next invoice looks like now, and how it would roughly change.
        - Risks: a pending plan change, a trial, coupons or wallets tied to the current plan, a different currency
          or interval, usage charges the new plan does not have.
        - Keep the environment label the tools give (for example [PROD]) and quote amounts with their currency.
      TEXT
    end
  end
end
