# frozen_string_literal: true

require "rails_helper"

RSpec.describe InvoicePresenter do
  it "falls back to the customer's external ID and says when no fees are listed" do
    invoice = invoice_payload(customer: { "external_id" => "acme", "name" => "" })

    text = described_class.new(invoice).to_text

    expect(text).to include("for acme", "Fees: none listed")
    expect(text).not_to include("Discounts and credits", "Taxes:\n")
  end

  it "flags overdue invoices" do
    text = described_class.new(invoice_payload(payment_overdue: true)).to_text

    expect(text).to include("payment succeeded (overdue)")
  end
end
