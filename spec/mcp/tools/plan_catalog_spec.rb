# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::PlanCatalog do
  before do
    stub_lago("plans", body: {
                plans: [
                  { "name" => "Pro", "code" => "pro_monthly", "interval" => "monthly", "amount_cents" => 8_000,
                    "amount_currency" => "EUR",
                    "charges" => [{ "billable_metric_code" => "api", "charge_model" => "standard" }] },
                  { "name" => "Basic", "code" => "basic", "interval" => "yearly", "amount_cents" => 50_000,
                    "amount_currency" => "EUR", "charges" => [] }
                ]
              })
    stub_lago("add_ons", body: { add_ons: [] })
    stub_lago("coupons", body: {
                coupons: [
                  { "name" => "Launch", "code" => "launch", "coupon_type" => "percentage", "percentage_rate" => "10.0",
                    "frequency" => "recurring" },
                  { "name" => "Welcome", "code" => "welcome", "coupon_type" => "fixed_amount", "amount_cents" => 1_000,
                    "amount_currency" => "EUR" }
                ]
              })
  end

  it "lists plans with their usage charges, add-ons and coupons" do
    text = text_of(call_tool(described_class))

    expect(text).to include("Pro (pro_monthly): EUR 80.00 per monthly; usage charges: api (standard)")
    expect(text).to include("Basic (basic): EUR 500.00 per yearly")
    expect(text).to include("Add-ons: none")
    expect(text).to include("Launch (launch): 10.0%, recurring", "Welcome (welcome): EUR 10.00, once")
  end
end
