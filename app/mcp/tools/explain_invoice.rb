# frozen_string_literal: true

module Tools
  # Explains what an invoice is made of, line by line.
  class ExplainInvoice < BaseTool
    UUID_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

    read_only "Explain invoice"
    description <<~TEXT.squish
      Explain one invoice: every fee, discounts and credits applied, taxes, totals and payment status.
      Accepts the invoice number (as printed on the invoice) or its Lago ID.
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

        ToolResult.new(text: InvoicePresenter.new(found).to_text, data: { invoice: found })
      end

      def find(lago, reference)
        return lago.invoice(reference) if reference.match?(UUID_FORMAT)

        match = lago.invoices(search_term: reference).find { |candidate| candidate["number"] == reference }
        raise LagoApi::Error::NotFound, "No invoice numbered #{reference}. Try its Lago ID instead." unless match

        # List entries can omit fees; the full invoice has them.
        lago.invoice(match.fetch("lago_id"))
      end
    end
  end
end
