# frozen_string_literal: true

require "rails_helper"

RSpec.describe FeeBreakdown do
  def render(*fees)
    described_class.new(fees, "EUR").to_text
  end

  it "groups fees by kind in a fixed order, with a subtotal per group" do
    text = render(fee_payload(name: "API calls", type: "charge", units: "10.0", amount_cents: 300),
                  fee_payload(name: "Setup", type: "add_on", units: "1.0", amount_cents: 5_000),
                  fee_payload(name: "Pro plan", type: "subscription", units: "1.0", amount_cents: 8_000),
                  fee_payload(name: "Storage", type: "charge", units: "5.0", amount_cents: 200))

    expect(text).to eq(<<~TEXT.chomp)
      Fees:
      Subscription fees (EUR 80.00):
      - Pro plan: 1.0 unit(s) → EUR 80.00
      Usage charges (EUR 5.00):
      - API calls: 10.0 unit(s) → EUR 3.00
      - Storage: 5.0 unit(s) → EUR 2.00
      Add-ons (EUR 50.00):
      - Setup: 1.0 unit(s) → EUR 50.00
    TEXT
  end

  it "puts fees of an unknown kind last, under other fees" do
    text = render(
      fee_payload(name: "Mystery", type: "something_new", units: "1.0", amount_cents: 100),
      fee_payload(name: "Top-up", type: "credit", units: "1.0", amount_cents: 1_000)
    )

    expect(text).to end_with("Other fees (EUR 1.00):\n- Mystery: 1.0 unit(s) → EUR 1.00")
    expect(text).to include("Prepaid credit purchases (EUR 10.00)")
  end

  it "prefers a fee's invoice display name" do
    fee = fee_payload(name: "API calls", type: "charge", units: "1.0", amount_cents: 100)
    fee["item"]["invoice_display_name"] = "API requests"

    expect(render(fee)).to include("- API requests: 1.0 unit(s)")
  end

  it "says when no fees are listed" do
    expect(render).to eq("Fees: none listed")
  end
end
