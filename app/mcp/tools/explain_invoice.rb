# frozen_string_literal: true

module Tools
  # Explains what an invoice is made of, line by line.
  class ExplainInvoice < BaseTool
    UUID_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

    read_only "Explain invoice"
    description <<~TEXT.squish
      Explain one invoice: its fees grouped by kind (subscription fees, usage charges, add-ons and so on),
      discounts and credits applied, taxes, totals, payment status, and the credit notes issued against it
      (number, reason, credit and refund status, amount). Accepts the invoice number (as printed on the invoice)
      or its Lago ID.
    TEXT
    input_schema(
      properties: {
        invoice: { type: "string", minLength: 1, description: "Invoice number or Lago invoice ID" }
      },
      required: ["invoice"]
    )

    class << self
      private

      def execute(lago:, invoice:)
        found = find(lago, invoice)
        credit_notes = credit_notes_for(lago, found)

        text = InvoicePresenter.new(found, credit_notes:).to_text
        ToolResult.new(text:, data: { invoice: found, credit_notes: })
      end

      def find(lago, reference)
        return lago.invoice(reference) if reference.match?(UUID_FORMAT)

        match = lago.invoices(search_term: reference).find { |candidate| candidate["number"] == reference }
        raise LagoApi::Error::NotFound, "No invoice numbered #{reference}. Try its Lago ID instead." unless match

        # List entries can omit fees; the full invoice has them.
        lago.invoice(match.fetch("lago_id"))
      end

      # Lago filters credit notes by the related invoice number. Matching the invoice's Lago ID as well keeps the
      # list exact if a Lago version ignores the filter. nil (shown as unavailable) when Lago refuses or fails.
      def credit_notes_for(lago, invoice)
        return [] if invoice["number"].blank?

        notes = lago.credit_notes(external_customer_id: invoice.dig("customer", "external_id"),
                                  invoice_number: invoice["number"])
        notes.select { |note| note["lago_invoice_id"] == invoice["lago_id"] }
      rescue LagoApi::Error
        nil
      end
    end
  end
end
