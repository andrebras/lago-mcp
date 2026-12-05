# frozen_string_literal: true

# Renders the credit notes issued against one invoice. nil means Lago could not return them.
class CreditNotesSection
  def initialize(credit_notes)
    @credit_notes = credit_notes
  end

  def to_text
    return "Credit notes: unavailable (Lago did not return them)" if credit_notes.nil?
    return "Credit notes: none" if credit_notes.empty?

    "Credit notes:\n#{credit_notes.map { |note| line(note) }.join("\n")}"
  end

  private

  attr_reader :credit_notes

  def line(note)
    "- #{note["number"]} · reason #{note["reason"] || "-"} · #{status(note)} · " \
      "#{Formatting.money(note["total_amount_cents"], note["currency"])}"
  end

  # A credit note has two independent, nullable statuses: one for the credit part, one for the refund part.
  def status(note)
    parts = { "credit" => note["credit_status"], "refund" => note["refund_status"] }.filter_map do |kind, value|
      "#{kind} #{value}" if value.present?
    end
    parts.any? ? parts.join(", ") : "no status"
  end
end
