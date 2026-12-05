# frozen_string_literal: true

require "rails_helper"

RSpec.describe Formatting do
  describe ".money" do
    it "renders cents with the currency and thousands separators" do
      expect(described_class.money(123_456, "EUR")).to eq("EUR 1,234.56")
    end

    it "renders missing amounts as n/a" do
      expect(described_class.money(nil, "EUR")).to eq("n/a")
    end
  end

  describe ".date" do
    it "keeps the date part of a timestamp" do
      expect(described_class.date("2026-12-05T11:00:00Z")).to eq("2026-12-05")
    end

    it "renders missing dates as a dash" do
      expect(described_class.date(nil)).to eq("-")
    end
  end

  describe ".totals_by_currency" do
    it "sums amounts per currency" do
      records = [
        { "currency" => "EUR", "total" => 100 },
        { "currency" => "USD", "total" => 50 },
        { "currency" => "EUR", "total" => 1 }
      ]

      expect(described_class.totals_by_currency(records, amount_key: "total")).to eq("EUR" => 101, "USD" => 50)
    end
  end
end
