# frozen_string_literal: true

# Renders a full Lago invoice as a readable breakdown.
class InvoicePresenter
  ADJUSTMENTS = {
    "coupons_amount_cents" => "Coupons",
    "credit_notes_amount_cents" => "Credit notes",
    "prepaid_credit_amount_cents" => "Prepaid credits (wallet)",
    "progressive_billing_credit_amount_cents" => "Progressive billing credits"
  }.freeze

  def initialize(invoice)
    @invoice = invoice
  end

  def to_text
    [header, fees, adjustments, taxes, totals].compact.join("\n\n")
  end

  private

  attr_reader :invoice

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
    lines = Array(invoice["fees"]).map { |fee| fee_line(fee) }
    lines.empty? ? "Fees: none listed" : "Fees:\n#{lines.join("\n")}"
  end

  def fee_line(fee)
    item = fee["item"] || {}
    name = item["invoice_display_name"].presence || item["name"].presence || item["code"] || "Fee"
    "- #{name} [#{item["type"] || "fee"}]: #{fee["units"]} unit(s) → #{money(fee["amount_cents"])}"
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
