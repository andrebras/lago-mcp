# frozen_string_literal: true

module Prompts
  # "Why was this customer charged this?", answered from the invoice's fees.
  class ExplainCharge < BasePrompt
    prompt_name "explain_charge"
    title "Explain this charge"
    description "Explain why a customer was charged what they were, from their invoice in Lago."
    arguments [
      MCP::Prompt::Argument.new(name: "customer", required: true,
                                description: "The customer's name, email or external ID"),
      MCP::Prompt::Argument.new(name: "invoice", required: false,
                                description: "The invoice number, or the amount the customer is asking about")
    ]

    def self.tools_used
      %w[find_customer customer_overview explain_invoice]
    end

    def self.instructions(args)
      <<~TEXT
        Explain a charge for the customer "#{args[:customer]}"#{invoice_clause(args[:invoice])}.

        1. Call find_customer to get the customer's external ID (skip it if "#{args[:customer]}" already is one).
        2. Find the invoice: if you have an invoice number, use it. Otherwise call customer_overview and pick the
           recent invoice that matches the amount, or the latest one. If several match, list them and ask which.
        3. Call explain_invoice with that invoice.

        Answer in plain language for someone in support, not an engineer:
        - Start with one sentence: the invoice number, date, total and what it is mostly for.
        - Then each part of the total (subscription fee, usage charges, add-ons, taxes, coupons, credits),
          with the amount and, for usage, how many units at what price.
        - Name anything unusual: a prorated period, a plan change, a credit note, or usage much higher than usual.
        - Keep the environment label the tools give (for example [PROD]) and quote amounts with their currency.
      TEXT
    end

    def self.invoice_clause(invoice)
      invoice.blank? ? "" : " on invoice or amount \"#{invoice}\""
    end
    private_class_method :invoice_clause
  end
end
