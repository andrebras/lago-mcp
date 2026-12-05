# frozen_string_literal: true

module Tools
  # Previews voiding an unpaid invoice. apply_change makes the change.
  class VoidInvoice < WriteTool
    writes "Void invoice", destructive: true
    description <<~TEXT.squish
      Previews voiding one invoice, by its Lago ID (explain_invoice shows it): the customer then no longer owes
      it. Lago only voids finalized invoices that are not paid. No credit note is created; to give money back
      on a paid invoice, use issue_credit_note instead. It changes nothing by itself: it returns a preview and
      a confirmation token for apply_change. Voiding cannot be undone.
    TEXT
    input_schema(
      properties: { invoice_id: { type: "string", minLength: 1, description: "The invoice's Lago ID (lago_id)" } },
      required: ["invoice_id"]
    )

    class << self
      private

      def snapshot(lago:, invoice_id:, **)
        invoice = lago.invoice(invoice_id)
        unless InvoiceLine.unpaid?(invoice)
          raise Refused, "Lago only voids finalized invoices that are not paid. Invoice #{invoice["number"]} is " \
                         "#{invoice["status"]} with payment #{invoice["payment_status"]}."
        end

        { invoice: }
      end

      def state(snapshot)
        snapshot[:invoice].slice("status", "payment_status", "total_amount_cents")
      end

      def preview(snapshot, **)
        invoice = snapshot[:invoice]
        ToolResult.new(
          text: <<~TEXT.chomp,
            #{InvoiceLine.of(invoice)}
            Change: void it. The customer no longer owes #{InvoiceLine.total(invoice)}. No credit note is created.
            This cannot be undone.
          TEXT
          data: { invoice: }
        )
      end

      def perform(write:, invoice_id:, **)
        write.void_invoice(invoice_id)
      end

      def applied(invoice, **)
        ToolResult.new(text: "Done. Invoice #{invoice["number"]} is now #{invoice["status"]}.", data: { invoice: })
      end

      def summary(arguments)
        "void invoice #{arguments[:invoice_id]}"
      end
    end
  end
end
