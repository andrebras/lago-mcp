# frozen_string_literal: true

module Tools
  # Previews asking the payment provider to collect an unpaid invoice again. apply_change makes the request.
  class RetryInvoicePayment < WriteTool
    writes "Retry invoice payment", destructive: false
    description <<~TEXT.squish
      Previews retrying the payment of one unpaid, finalized invoice, by its Lago ID (explain_invoice and
      billing_health show it): Lago asks the customer's payment provider to charge it again. It changes nothing
      by itself: it returns a preview and a confirmation token for apply_change.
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
          raise Refused, "Only finalized, unpaid invoices can be collected again. Invoice #{invoice["number"]} " \
                         "is #{invoice["status"]} with payment #{invoice["payment_status"]}."
        end

        { invoice: }
      end

      def state(snapshot)
        snapshot[:invoice].slice("status", "payment_status", "total_amount_cents")
      end

      def preview(snapshot, **)
        invoice = snapshot[:invoice]
        ToolResult.new(
          text: "#{InvoiceLine.of(invoice)}\nChange: ask the customer's payment provider to charge " \
                "#{InvoiceLine.total(invoice)} again. The result arrives later, in the invoice's payment status.",
          data: { invoice: }
        )
      end

      def perform(write:, invoice_id:, **)
        write.retry_invoice_payment(invoice_id)
      end

      def applied(_response, invoice_id:, **)
        ToolResult.new(text: "Done. Lago is retrying the payment of invoice #{invoice_id}; check its payment " \
                             "status later.", data: { invoice_id: })
      end

      def summary(arguments)
        "retry payment of invoice #{arguments[:invoice_id]}"
      end
    end
  end
end
