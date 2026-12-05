# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::CreditsAndLiabilities do
  let(:november) { { issuing_date_from: "2026-11-01", issuing_date_to: "2026-11-30" } }

  def wallet(customer, balance_cents, currency: "EUR", status: "active")
    { "lago_id" => "w-#{customer}", "external_customer_id" => customer, "name" => "Prepaid", "status" => status,
      "currency" => currency, "balance_cents" => balance_cents, "credits_balance" => (balance_cents / 100.0).to_s }
  end

  def credit_note(number, issuing_date, total, **overrides)
    { "number" => number, "issuing_date" => issuing_date, "currency" => "EUR", "total_amount_cents" => total,
      "credit_amount_cents" => total, "refund_amount_cents" => 0, "credit_status" => "available",
      "balance_amount_cents" => total }.merge(overrides.stringify_keys)
  end

  def coupon(frequency, amount_cents: nil, remaining: nil, percentage: nil)
    { "status" => "active", "frequency" => frequency, "amount_cents" => amount_cents,
      "amount_cents_remaining" => remaining, "amount_currency" => amount_cents && "EUR",
      "percentage_rate" => percentage }
  end

  def stub_list(path, key, records, query: hash_including({}), meta: {})
    stub_lago(path, query:, body: { key => records, meta: { next_page: nil, total_count: records.size }.merge(meta) })
  end

  context "when every list answers" do
    before do
      wallets = [wallet("acme", 5_000), wallet("globex", 1_000), wallet("old", 900, status: "terminated"),
                 wallet("initech", 300, currency: "USD")]
      stub_list("wallets", :wallets, wallets)
      stub_list("credit_notes", :credit_notes, [
                  credit_note("CN-1", "2026-11-03", 2_000, balance_amount_cents: 1_500),
                  credit_note("CN-2", "2026-11-20", 1_000, credit_status: nil, credit_amount_cents: 0,
                                                           refund_amount_cents: 1_000, balance_amount_cents: 0),
                  credit_note("CN-0", "2026-10-31", 9_999)
                ], query: hash_including("issuing_date_from" => "2026-11-01", "issuing_date_to" => "2026-11-30"))
      stub_list("applied_coupons", :applied_coupons, [
                  coupon("once", amount_cents: 2_000, remaining: 500), coupon("recurring", amount_cents: 1_000),
                  coupon("forever", percentage: "10.0")
                ], query: hash_including("status" => "active"))
    end

    it "sums active wallet balances per currency and lists the largest" do
      response = call_tool(described_class, **november)

      expect(text_of(response)).to include("Active wallets: 3 · prepaid credit left EUR 60.00, USD 3.00")
      expect(text_of(response)).to include("Largest balances:\n- acme · Prepaid · EUR 50.00")
      expect(response.structured_content[:wallets])
        .to include(balance_cents_by_currency: { "EUR" => 6_000, "USD" => 300 }, capped: false)
    end

    it "sums the credit notes issued in the period, and the credit still available" do
      response = call_tool(described_class, **november)

      expect(text_of(response)).to include("Credit notes issued 2026-11-01 to 2026-11-30: 2 · total EUR 30.00")
      expect(text_of(response)).to include("- credited EUR 20.00 · refunded EUR 10.00")
      expect(text_of(response)).to include("- credit still available to customers: EUR 15.00")
    end

    it "sums the value left on one-off fixed-amount coupons only" do
      response = call_tool(described_class, **november)

      expect(text_of(response)).to include("Active coupons: 3 · value left on 1 one-off fixed-amount coupon(s): " \
                                           "EUR 5.00")
      expect(response.structured_content[:coupons])
        .to include(one_off_fixed_remaining_cents_by_currency: { "EUR" => 500 })
    end
  end

  it "says when a list was capped, so its totals are partial" do
    wallets = stub_list("wallets", :wallets, [wallet("acme", 100)], meta: { next_page: 2, total_count: 812 })
    stub_list("credit_notes", :credit_notes, [])
    stub_list("applied_coupons", :applied_coupons, [])

    text = text_of(call_tool(described_class, **november))

    expect(text).to include("Capped: read the first 5 of 812 wallets (all statuses), so these totals are partial.")
    expect(text).to include("Credit notes issued 2026-11-01 to 2026-11-30: 0 · total none")
    expect(wallets).to have_been_requested.times(described_class::MAX_PAGES)
  end

  it "filters every list by customer and defaults to the current month" do
    month_start = Date.current.beginning_of_month.iso8601
    customer = hash_including("external_customer_id" => "acme")
    stub_list("wallets", :wallets, [], query: customer)
    notes = stub_list("credit_notes", :credit_notes, [],
                      query: hash_including("external_customer_id" => "acme", "issuing_date_from" => month_start,
                                            "issuing_date_to" => Date.current.iso8601))
    stub_list("applied_coupons", :applied_coupons, [], query: customer)

    text = text_of(call_tool(described_class, external_customer_id: "acme"))

    expect(text).to include("customer acme:", "Active wallets: 0 · prepaid credit left none")
    expect(notes).to have_been_requested
  end

  it "suggests a customer when Lago refuses to list every wallet" do
    stub_lago("wallets", status: 422, body: {})
    stub_list("credit_notes", :credit_notes, [])
    stub_list("applied_coupons", :applied_coupons, [])

    text = text_of(call_tool(described_class, **november))

    expect(text).to include("- Wallets: Lago rejected the request to wallets (HTTP 422).", "with external_customer_id")
  end

  it "answers with an error when no list is available" do
    %w[wallets credit_notes applied_coupons].each { |path| stub_lago(path, status: 403, body: {}) }

    response = call_tool(described_class, external_customer_id: "acme")

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("Wallets: Lago refused the API key", "Coupons: Lago refused")
    expect(text_of(response)).not_to include("with external_customer_id")
  end

  it "refuses dates that are not YYYY-MM-DD or out of order" do
    expect(text_of(call_tool(described_class, issuing_date_from: "November"))).to include("Dates must be YYYY-MM-DD")
    expect(text_of(call_tool(described_class, issuing_date_from: "2026-11-30", issuing_date_to: "2026-11-01")))
      .to include("on or before issuing_date_to")
  end
end
