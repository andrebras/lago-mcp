# frozen_string_literal: true

require "rails_helper"

RSpec.describe CreditNotesSection do
  let(:note) do
    { "number" => "CN-1", "reason" => "duplicated_charge", "credit_status" => "consumed",
      "refund_status" => "succeeded", "total_amount_cents" => 2_000, "currency" => "USD" }
  end

  it "shows both the credit and the refund status" do
    expect(described_class.new([note]).to_text)
      .to eq("Credit notes:\n- CN-1 · reason duplicated_charge · credit consumed, refund succeeded · USD 20.00")
  end

  it "copes with a credit note that has no reason or status" do
    bare = note.merge("reason" => nil, "credit_status" => nil, "refund_status" => "")

    expect(described_class.new([bare]).to_text).to include("- CN-1 · reason - · no status · USD 20.00")
  end

  it "says none when the invoice has no credit notes" do
    expect(described_class.new([]).to_text).to eq("Credit notes: none")
  end

  it "says unavailable when Lago could not return them" do
    expect(described_class.new(nil).to_text).to start_with("Credit notes: unavailable")
  end
end
