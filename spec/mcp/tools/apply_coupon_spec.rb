# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::ApplyCoupon do
  let(:coupon) do
    { "code" => "spring", "name" => "Spring", "status" => "active", "coupon_type" => "fixed_amount",
      "amount_cents" => 2_000, "amount_currency" => "EUR", "frequency" => "recurring", "frequency_duration" => 3 }
  end

  def preview(code = "spring")
    call_write_tool(described_class, external_customer_id: "acme", coupon_code: code)
  end

  def stub_active_coupons(*codes)
    stub_lago("applied_coupons", query: hash_including("status" => "active"),
                                 body: { applied_coupons: codes.map { |code| { "coupon_code" => code } } })
  end

  before do
    stub_lago("coupons/spring", body: { coupon: })
    stub_lago("customers/acme", body: { customer: customer_payload })
    stub_active_coupons
  end

  it "previews the coupon without writing" do
    expect(text_of(preview)).to start_with(<<~TEXT.chomp)
      [TEST] Customer Acme Inc (external_id: acme)
      Change: apply coupon spring (Spring): EUR 20.00 off, for 3 billing periods.
      Active coupons now: none
    TEXT
    expect(a_write_request).not_to have_been_made
  end

  it "describes percentage coupons used once or forever" do
    stub_lago("coupons/half", body: { coupon: { "name" => "Half", "status" => "active", "coupon_type" => "percentage",
                                                "percentage_rate" => "50.0", "frequency" => "forever" } })
    stub_lago("coupons/once", body: { coupon: coupon.merge("frequency" => "once") })

    expect(text_of(preview("half"))).to include("(Half): 50.0% off, on every invoice.")
    expect(text_of(preview("once"))).to include("EUR 20.00 off, once.")
  end

  it "warns when the coupon is already active for the customer" do
    stub_active_coupons("spring")

    expect(text_of(preview)).to include("Active coupons now: spring\nNote: this coupon is already active")
  end

  it "refuses a terminated coupon" do
    stub_lago("coupons/spring", body: { coupon: coupon.merge("status" => "terminated") })

    expect(text_of(preview)).to include("Coupon spring is terminated")
  end

  it "applies the coupon after confirmation, and only once" do
    write = stub_lago_write(:post, "applied_coupons", body: { applied_coupon: {
                              "coupon_code" => "spring", "status" => "active", "external_customer_id" => "acme"
                            } })
    response = preview

    expect(text_of(apply_preview(response))).to eq("[TEST] Done. Coupon spring is active for customer acme.")
    stub_active_coupons("spring")
    expect(text_of(apply_preview(response))).to include("changed since the preview")
    expect(write).to have_been_requested.once
  end
end
