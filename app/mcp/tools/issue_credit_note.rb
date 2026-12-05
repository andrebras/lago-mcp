# frozen_string_literal: true

module Tools
  # Previews a credit note on an invoice, with amounts and taxes estimated by Lago. apply_change issues it.
  class IssueCreditNote < WriteTool
    REASONS = %w[duplicated_charge product_unsatisfactory order_change order_cancellation fraudulent_charge
                 other].freeze

    writes "Issue credit note", destructive: true
    description <<~TEXT.squish
      Previews a credit note on one invoice, by its Lago ID: which fees are credited and by how much (excluding
      tax), with the tax and total estimated by Lago. The total goes to the customer's credit balance, except
      refund_amount_cents, which is refunded to their payment method (a refund cannot be undone). explain_invoice
      shows the fees. It changes nothing by itself: it returns a preview and a confirmation token for
      apply_change. Needs Lago's credit note feature (premium).
    TEXT
    input_schema(
      properties: {
        invoice_id: { type: "string", minLength: 1, description: "The invoice's Lago ID (lago_id)" },
        reason: { type: "string", enum: REASONS, description: "Why the credit note is issued" },
        items: {
          type: "array", minItems: 1, description: "The fees to credit, with amounts in cents excluding tax",
          items: {
            type: "object", required: %w[fee_id amount_cents],
            properties: { fee_id: { type: "string", minLength: 1 }, amount_cents: { type: "integer", minimum: 1 } }
          }
        },
        refund_amount_cents: { type: "integer", minimum: 0, description: "Part of the total to refund (default 0)" }
      },
      required: %w[invoice_id reason items]
    )

    class << self
      private

      def snapshot(lago:, estimates:, **arguments)
        invoice_id = arguments.fetch(:invoice_id)
        invoice = lago.invoice(invoice_id)
        estimate = estimate(estimates, invoice_id, arguments.fetch(:items))
        check_amounts(estimate, arguments.fetch(:refund_amount_cents, 0))

        { invoice:, estimate: }
      end

      def estimate(estimates, invoice_id, items)
        estimates.credit_note_estimate(invoice_id:, items:)
      rescue LagoApi::Error::Unauthorized, LagoApi::Error::RequestFailed => e
        raise Refused, "Lago could not estimate this credit note, so it is not previewed or issued. #{e.message}"
      end

      def check_amounts(estimate, refund)
        if total(estimate) > estimate["max_creditable_amount_cents"].to_i
          raise Refused, "The credit note total is more than Lago allows on this invoice " \
                         "(#{money(estimate["max_creditable_amount_cents"], estimate)})."
        end
        return if refund <= [total(estimate), estimate["max_refundable_amount_cents"].to_i].min

        raise Refused, "The refund is more than the credit note total or what Lago can refund on this invoice " \
                       "(#{money(estimate["max_refundable_amount_cents"], estimate)})."
      end

      def state(snapshot)
        { invoice: snapshot[:invoice].slice("status", "payment_status", "total_amount_cents"),
          estimate: snapshot[:estimate] }
      end

      def preview(snapshot, reason:, refund_amount_cents: 0, **)
        invoice, estimate = snapshot.values_at(:invoice, :estimate)
        lines = [InvoiceLine.of(invoice), "Credit note (reason: #{reason}):", *item_lines(invoice, estimate)]
        lines << "Excluding tax #{money(estimate["sub_total_excluding_taxes_amount_cents"], estimate)} · tax " \
                 "#{money(estimate["taxes_amount_cents"], estimate)} · total #{money(total(estimate), estimate)} " \
                 "(estimated by Lago)"
        lines << "Refund to the payment method: #{money(refund_amount_cents, estimate)} · credit to the customer's " \
                 "balance: #{money(total(estimate) - refund_amount_cents, estimate)}"

        ToolResult.new(text: lines.join("\n"), data: { invoice_id: invoice["lago_id"], estimate: })
      end

      def item_lines(invoice, estimate)
        estimate["items"].map do |item|
          fee = Array(invoice["fees"]).find { |candidate| candidate["lago_id"] == item["lago_fee_id"] }
          "- #{fee&.dig("item", "name") || "Fee"} (fee #{item["lago_fee_id"]}): " \
            "#{money(item["amount_cents"], estimate)}"
        end
      end

      def total(estimate)
        estimate["sub_total_excluding_taxes_amount_cents"].to_i + estimate["taxes_amount_cents"].to_i
      end

      def money(cents, estimate)
        Formatting.money(cents, estimate["currency"])
      end

      def perform(write:, snapshot:, **arguments)
        refund = arguments.fetch(:refund_amount_cents, 0)
        write.create_credit_note(
          invoice_id: arguments.fetch(:invoice_id), reason: arguments.fetch(:reason), items: arguments.fetch(:items),
          credit_amount_cents: total(snapshot[:estimate]) - refund, refund_amount_cents: refund
        )
      end

      def applied(note, **)
        amounts = %w[total credit refund].map do |kind|
          "#{kind} #{Formatting.money(note["#{kind}_amount_cents"], note["currency"])}"
        end
        ToolResult.new(text: "Done. Credit note #{note["number"]}: #{amounts.join(", ")}.", data: { credit_note: note })
      end

      def summary(arguments)
        "credit note on invoice #{arguments[:invoice_id]} (#{arguments[:reason]}, " \
          "#{Array(arguments[:items]).size} fee(s), refund #{arguments.fetch(:refund_amount_cents, 0)} cents)"
      end
    end
  end
end
