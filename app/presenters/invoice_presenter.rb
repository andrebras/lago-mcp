# frozen_string_literal: true

# Renders a full Lago invoice as a readable breakdown.
class InvoicePresenter
  ADJUSTMENTS = {
    "coupons_amount_cents" => "Coupons",
    "credit_notes_amount_cents" => "Credit notes",
    "prepaid_credit_amount_cents" => "Prepaid credits (wallet)",
    "progressive_billing_credit_amount_cents" => "Progressive billing credits"
  }.freeze

  def initialize(invoice, credit_notes: [])
    @invoice = invoice
    @credit_notes = credit_notes
  end

  def to_text
    [header, fees, adjustments, taxes, totals, CreditNotesSection.new(credit_notes).to_text].compact.join("\n\n")
  end

  private

  attr_reader :invoice, :credit_notes

  def currency
    invoice["currency"]
  end

  def money(cents)
    Formatting.money(cents, currency)
  end

  def header
    "Invoice #{invoice["number"]} (#{invoice["invoice_type"] || "invoice"}) for #{customer_name}\n" \
      "Issued #{Formatting.date(invoice["issuing_date"])} · due #{Formatting.date(invoice["payment_due_date"])} · " \
      "status #{invoice["status"]} · payment #{invoice["payment_status"]}#{overdue_note}"
  end

  def customer_name
    customer = invoice["customer"] || {}
    customer["name"].presence || customer["external_id"] || "unknown customer"
  end

  def overdue_note
    invoice["payment_overdue"] ? " (overdue)" : ""
  end

  def fees
    FeeBreakdown.new(invoice["fees"], currency).to_text
  end

  def adjustments
    lines = ADJUSTMENTS.filter_map do |key, label|
      cents = invoice[key].to_i
      "- #{label}: -#{money(cents)}" if cents.positive?
    end
    "Discounts and credits:\n#{lines.join("\n")}" if lines.any?
  end

  def taxes
    lines = Array(invoice["applied_taxes"]).map do |tax|
      "- #{tax["tax_name"] || tax["tax_code"]} (#{tax["tax_rate"]}%): #{money(tax["amount_cents"])}"
    end
    "Taxes:\n#{lines.join("\n")}" if lines.any?
  end

  def totals
    "Subtotal before tax: #{money(invoice["sub_total_excluding_taxes_amount_cents"])}\n" \
      "Taxes: #{money(invoice["taxes_amount_cents"])}\n" \
      "Total: #{money(invoice["total_amount_cents"])}"
  end
end
