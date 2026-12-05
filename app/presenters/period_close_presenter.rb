# frozen_string_literal: true

# Lays out one month of finalized invoices and credit notes (see Tools::PeriodClose) for reconciliation.
class PeriodClosePresenter
  # In display order, from the subtotal to the amount invoiced.
  INVOICE_AMOUNTS = {
    "coupons_amount_cents" => "coupons deducted",
    "sub_total_excluding_taxes_amount_cents" => "subtotal before tax",
    "taxes_amount_cents" => "taxes",
    "sub_total_including_taxes_amount_cents" => "subtotal with tax",
    "prepaid_credit_amount_cents" => "prepaid credits",
    "progressive_billing_credit_amount_cents" => "progressive billing credits",
    "credit_notes_amount_cents" => "credit notes applied",
    "total_amount_cents" => "total"
  }.freeze
  FOOTING_NOTE = "Lago deducts prepaid credits, progressive billing credits and credit notes after tax, so the " \
                 "total can be lower than the subtotal with tax. How subtotals are computed depends on each " \
                 "invoice's version_number (in the structured data)."
  CREDIT_NOTE_AMOUNTS = {
    "sub_total_excluding_taxes_amount_cents" => "subtotal before tax", "taxes_amount_cents" => "taxes",
    "total_amount_cents" => "total", "credit_amount_cents" => "credited", "refund_amount_cents" => "refunded"
  }.freeze
  INVOICE_FIELDS = %w[lago_id number issuing_date invoice_type payment_status version_number].freeze
  CREDIT_NOTE_FIELDS = %w[lago_id number invoice_number issuing_date reason credit_status refund_status].freeze

  def initialize(period:, invoices:, credit_notes:)
    @period = period
    @invoices = PeriodCloseSection.new(invoices, period:, amounts: INVOICE_AMOUNTS, fields: INVOICE_FIELDS,
                                                 status: "finalized") { |invoice| invoice_line(invoice) }
    @credit_notes = PeriodCloseSection.new(credit_notes, period:, amounts: CREDIT_NOTE_AMOUNTS,
                                                         fields: CREDIT_NOTE_FIELDS) { |note| credit_note_line(note) }
    @taxes = PeriodCloseTaxes.new(@invoices.records)
  end

  def to_text
    [header, invoices.summary("Finalized invoices", "invoice(s)"), FOOTING_NOTE, taxes.to_text,
     credit_notes.summary("Credit notes issued", "credit note(s)"), invoices.listing("Invoices"),
     credit_notes.listing("Credit notes"), caps].compact.join("\n\n")
  end

  def to_data
    { month:, issuing_date_from: period.first.iso8601, issuing_date_to: period.last.iso8601,
      invoices: invoices.to_data.merge(taxes_by_rate: taxes.rows), credit_notes: credit_notes.to_data }
  end

  private

  attr_reader :period, :invoices, :credit_notes, :taxes

  def month
    period.first.strftime("%Y-%m")
  end

  def header
    "Period close for #{month} (issued #{period.first.iso8601} to #{period.last.iso8601}). " \
      "Amounts are as issued; later payments do not change them."
  end

  def invoice_line(invoice)
    "#{invoice["number"]} · #{invoice["issuing_date"]} · #{invoice.dig("customer", "external_id") || "-"} · " \
      "subtotal #{money(invoice, "sub_total_excluding_taxes_amount_cents")} · " \
      "tax #{money(invoice, "taxes_amount_cents")} · total #{money(invoice, "total_amount_cents")}"
  end

  def credit_note_line(note)
    "#{note["number"]} · #{note["issuing_date"]} · invoice #{note["invoice_number"]} · " \
      "tax #{money(note, "taxes_amount_cents")} · total #{money(note, "total_amount_cents")}"
  end

  def money(record, key)
    Formatting.money(record[key], record["currency"])
  end

  def caps
    notes = [invoices.cap_note("finalized invoices"), credit_notes.cap_note("credit notes")].compact
    notes.join("\n") if notes.any?
  end
end
