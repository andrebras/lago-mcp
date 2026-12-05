# frozen_string_literal: true

# Renders an invoice's fees grouped by kind (Lago's fee item type), in a fixed, readable order.
class FeeBreakdown
  GROUPS = {
    "subscription" => "Subscription fees",
    "fixed_charge" => "Fixed charges",
    "charge" => "Usage charges",
    "add_on" => "Add-ons",
    "commitment" => "Minimum commitment",
    "credit" => "Prepaid credit purchases"
  }.freeze
  OTHER = "Other fees"
  ORDER = (GROUPS.values + [OTHER]).freeze

  def initialize(fees, currency)
    @fees = Array(fees)
    @currency = currency
  end

  def to_text
    return "Fees: none listed" if fees.empty?

    "Fees:\n#{grouped.map { |label, group| group_text(label, group) }.join("\n")}"
  end

  private

  attr_reader :fees, :currency

  def grouped
    fees.group_by { |fee| GROUPS.fetch(fee.dig("item", "type"), OTHER) }.sort_by { |label, _| ORDER.index(label) }
  end

  def group_text(label, group)
    total = group.sum { |fee| fee["amount_cents"].to_i }
    "#{label} (#{Formatting.money(total, currency)}):\n#{group.map { |fee| line(fee) }.join("\n")}"
  end

  def line(fee)
    item = fee["item"] || {}
    name = item["invoice_display_name"].presence || item["name"].presence || item["code"] || "Fee"
    "- #{name}: #{fee["units"]} unit(s) → #{Formatting.money(fee["amount_cents"], currency)}"
  end
end
