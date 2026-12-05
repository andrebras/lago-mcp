# frozen_string_literal: true

# One list in a period close (finalized invoices or credit notes), kept to the month and totalled per currency.
class PeriodCloseSection
  LISTED_IN_TEXT = 50

  # amounts: { "lago_field_cents" => "label" }, in display order. fields: extra keys kept in the structured data.
  # status: when given, only records with this status are kept. line: renders one record for the text.
  def initialize(list, period:, amounts:, fields:, status: nil, &line)
    @list = list
    @period = period
    @amounts = amounts
    @fields = fields
    @status = status
    @line = line
  end

  # Lago filters on dates (and status) already; both are checked here too, since the date bounds are not documented.
  def records
    @records ||= list.records.select { |record| (status.nil? || record["status"] == status) && in_period?(record) }
  end

  # { "EUR" => { "count" => 2, "total_amount_cents" => 24_600, ... } }
  def totals
    records.group_by { |record| record["currency"] }.sort.to_h.transform_values do |group|
      { "count" => group.size }.merge(amounts.keys.index_with { |key| group.sum { |record| record[key].to_i } })
    end
  end

  def to_data
    { count: records.size, totals_by_currency: totals,
      records: records.map { |record| record_data(record) },
      records_read: list.records.size, total_count: list.total_count, capped: list.capped }
  end

  def summary(title, noun)
    lines = totals.map do |currency, sums|
      sums_text = amounts.map { |key, label| "#{label} #{Formatting.money(sums[key], currency)}" }
      "- #{currency}: #{sums["count"]} #{noun} · #{sums_text.join(" · ")}"
    end
    ["#{title}: #{records.size}", *lines].join("\n")
  end

  def listing(title)
    return if records.empty?

    lines = records.first(LISTED_IN_TEXT).map { |record| "- #{line.call(record)}" }
    more = records.size - LISTED_IN_TEXT
    lines << "- … and #{more} more in the structured data" if more.positive?
    "#{title}:\n#{lines.join("\n")}"
  end

  def cap_note(what)
    return unless list.capped

    "Capped at #{list.records.size} #{what} of #{list.total_count}: the totals above are partial."
  end

  private

  attr_reader :list, :period, :amounts, :fields, :status, :line

  def record_data(record)
    customer = { "external_customer_id" => record.dig("customer", "external_id") }
    record.slice(*fields, "currency", *amounts.keys).merge(customer)
  end

  def in_period?(record)
    period.cover?(Date.iso8601(record["issuing_date"].to_s))
  rescue Date::Error
    false
  end
end
