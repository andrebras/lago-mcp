# frozen_string_literal: true

# Small, dependency-free helpers to render Lago values for people.
module Formatting
  module_function

  # Lago amounts are integer cents. Rendered as "EUR 1,234.56".
  def money(cents, currency)
    return "n/a" if cents.nil?

    amount = format("%.2f", BigDecimal(cents.to_s) / 100)
    "#{currency} #{ActiveSupport::NumberHelper.number_to_delimited(amount)}".strip
  end

  # Lago timestamps are ISO 8601. Rendered as the date part only.
  def date(value)
    value.present? ? value.to_s[0, 10] : "-"
  end

  # Sums cents per currency: { "EUR" => 1200, "USD" => 300 }.
  def totals_by_currency(records, amount_key:, currency_key: "currency")
    records.each_with_object(Hash.new(0)) do |record, totals|
      totals[record[currency_key]] += record[amount_key].to_i
    end
  end
end
