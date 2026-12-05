# frozen_string_literal: true

# Taxes per currency and tax rate, from the applied_taxes of each invoice (see PeriodClosePresenter).
class PeriodCloseTaxes
  def initialize(invoices)
    @invoices = invoices
  end

  # [{ "currency" => "EUR", "tax_code" => "pt_vat", "tax_name" => "VAT", "tax_rate" => 23.0,
  #    "amount_cents" => 2_300, "taxable_amount_cents" => 10_000 }]
  def rows
    applied = with_taxes.flat_map do |invoice|
      invoice["applied_taxes"].map { |tax| tax.merge("currency" => invoice["currency"]) }
    end
    applied.group_by { |tax| tax.values_at("currency", "tax_code", "tax_rate") }
           .map { |(currency, code, rate), taxes| row(currency, code, rate, taxes) }
           .sort_by { |row| row.values_at("currency", "tax_code").map(&:to_s) }
  end

  def to_text
    return if invoices.empty?

    lines = rows.map do |row|
      "- #{row["currency"]} · #{row["tax_name"] || row["tax_code"]} (#{row["tax_code"]}, #{row["tax_rate"]}%): " \
        "#{Formatting.money(row["amount_cents"], row["currency"])} " \
        "on #{Formatting.money(row["taxable_amount_cents"], row["currency"])}"
    end
    ["Taxes by rate:", *lines, missing_note].compact.join("\n")
  end

  private

  attr_reader :invoices

  def with_taxes
    invoices.reject { |invoice| invoice["applied_taxes"].nil? }
  end

  def row(currency, code, rate, taxes)
    { "currency" => currency, "tax_code" => code, "tax_name" => taxes.first["tax_name"], "tax_rate" => rate,
      "amount_cents" => taxes.sum { |tax| tax["amount_cents"].to_i },
      "taxable_amount_cents" => taxes.sum { |tax| tax["fees_amount_cents"].to_i } }
  end

  # Lago documents applied_taxes in the invoice list; this covers a Lago version that leaves it out.
  def missing_note
    missing = invoices.size - with_taxes.size
    return if missing.zero?

    "#{missing} invoice(s) have no applied_taxes in Lago's invoice list, so their taxes are in the totals above " \
      "but not split by rate. Use explain_invoice to see them."
  end
end
