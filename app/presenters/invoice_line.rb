# frozen_string_literal: true

# One-line descriptions of an invoice and its state, for write tool previews.
module InvoiceLine
  module_function

  def of(invoice)
    "Invoice #{invoice["number"]} · customer #{invoice.dig("customer", "external_id")} · " \
      "issued #{Formatting.date(invoice["issuing_date"])} · #{total(invoice)} · " \
      "#{invoice["status"]} / payment #{invoice["payment_status"]}"
  end

  # Finalized and not paid: what Lago accepts for voiding without a credit note and for payment retries.
  def unpaid?(invoice)
    invoice["status"] == "finalized" && invoice["payment_status"] != "succeeded"
  end

  def total(invoice)
    Formatting.money(invoice["total_amount_cents"], invoice["currency"])
  end
end
