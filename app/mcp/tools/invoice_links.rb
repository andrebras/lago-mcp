# frozen_string_literal: true

module Tools
  # The document links Lago keeps on an invoice. Links that need a write (portal, payment, PDF generation) are left out.
  class InvoiceLinks < BaseTool
    LEFT_OUT = "Not offered: the customer portal link (the portal lets its holder change customer details and top " \
               "up wallets, and Lago requires a write permission for it), the payment link (Lago creates it with a " \
               "POST request) and generating a missing PDF (also a POST). This server only reads."

    read_only "Invoice links"
    description <<~TEXT.squish
      Links for one invoice, by its Lago ID: the PDF file, the e-invoicing XML file and the invoice page
      in the Lago app (for people who can sign in to Lago). Use it for "send me the PDF of this invoice".
      Lago does not document whether the file links expire or need sign-in. It does not give the customer
      portal link, a payment link or generate a missing PDF: those need write access in Lago, and this
      server only reads.
    TEXT
    input_schema(
      properties: {
        lago_invoice_id: { type: "string", minLength: 1, description: "The invoice's Lago ID (a UUID)" }
      },
      required: ["lago_invoice_id"]
    )

    class << self
      private

      def execute(lago:, lago_invoice_id:)
        invoice = lago.invoice(lago_invoice_id)
        links = { pdf: invoice["file_url"], xml: invoice["xml_url"], lago_app: invoice["web_url"] }

        ToolResult.new(text: render(invoice, links),
                       data: { lago_invoice_id:, number: invoice["number"], status: invoice["status"], links: })
      end

      def render(invoice, links)
        <<~TEXT.chomp
          Invoice #{invoice["number"]} (#{invoice["status"]}):
          - PDF: #{links[:pdf] || "not generated yet#{" (draft invoices have no PDF)" if draft?(invoice)}"}
          - E-invoicing XML: #{links[:xml] || "none"}
          - Lago app page: #{links[:lago_app] || "none"}

          #{LEFT_OUT}
        TEXT
      end

      def draft?(invoice)
        invoice["status"] == "draft"
      end
    end
  end
end
