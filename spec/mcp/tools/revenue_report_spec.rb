# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::RevenueReport do
  def entry(month, amount_cents, currency = "EUR", **extra)
    { "month" => "#{month}-01T00:00:00.000Z", "amount_cents" => amount_cents, "currency" => currency }
      .merge(extra.stringify_keys)
  end

  def stub_section(path, key, entries, query: hash_including({}))
    stub_lago("analytics/#{path}", query:, body: { key => entries })
  end

  context "when every analytics endpoint answers" do
    before do
      stub_section("mrr", :mrrs, [entry("2026-10", nil, nil), entry("2026-11", 50_000)])
      stub_section("gross_revenue", :gross_revenues, [
                     entry("2026-11", 60_000, invoices_count: 3, billing_entity_id: "be-1"),
                     entry("2026-11", 4_000, invoices_count: 1, billing_entity_id: "be-2"),
                     entry("2026-11", 1_000, "USD", invoices_count: 1, billing_entity_id: "be-1")
                   ])
      stub_section("invoiced_usage", :invoiced_usages, [
                     entry("2026-11", 700, code: "api_calls"), entry("2026-11", 300, code: "storage"),
                     entry("2026-11", 100, code: "api_calls")
                   ])
    end

    it "merges the sections into one row per month and currency, summing billing entities" do
      response = call_tool(described_class)
      eur = response.structured_content[:rows].find { |row| row[:currency] == "EUR" }

      expect(text_of(response)).to include(
        "- 2026-11 · EUR · MRR EUR 500.00 · gross revenue EUR 640.00 (4 invoice(s)) · invoiced usage EUR 11.00"
      )
      expect(text_of(response)).to include("- 2026-11 · USD · MRR USD 0.00 · gross revenue USD 10.00")
      expect(eur).to include(month: "2026-11", mrr_cents: 50_000, gross_revenue_cents: 64_000, invoices_count: 4)
      expect(text_of(response)).to include("refreshes analytics once a day, around midnight UTC")
    end

    it "breaks invoiced usage down by billable metric on request" do
      response = call_tool(described_class, usage_by_billable_metric: true)
      eur = response.structured_content[:rows].find { |row| row[:currency] == "EUR" }

      expect(eur[:invoiced_usage_by_billable_metric]).to eq(
        [{ code: "api_calls", amount_cents: 800 }, { code: "storage", amount_cents: 300 }]
      )
      expect(text_of(response)).to include("  - api_calls: EUR 8.00\n  - storage: EUR 3.00")
    end
  end

  it "shows gross revenue when the premium sections are refused, and sends the customer filter there only" do
    stub_lago("analytics/mrr", query: { "months" => "3", "currency" => "EUR" }, status: 403, body: {})
    stub_lago("analytics/invoiced_usage", query: { "months" => "3", "currency" => "EUR" }, status: 405, body: {})
    gross = stub_section("gross_revenue", :gross_revenues, [entry("2026-11", 1_000, invoices_count: 1)],
                         query: { "months" => "3", "currency" => "EUR", "external_customer_id" => "acme" })

    response = call_tool(described_class, months: 3, currency: "EUR", external_customer_id: "acme")

    expect(text_of(response)).to include("MRR n/a · gross revenue EUR 10.00 (1 invoice(s)) · invoiced usage n/a")
    expect(text_of(response)).to include("- MRR: Lago refused the API key", "needs a Lago premium licence")
    expect(text_of(response)).to include("customer acme (gross revenue only")
    expect(gross).to have_been_requested
  end

  it "does not blame the licence when a non-premium section is rejected" do
    stub_section("mrr", :mrrs, [])
    stub_section("invoiced_usage", :invoiced_usages, [])
    stub_lago("analytics/gross_revenue", status: 422, body: {})

    response = call_tool(described_class)

    expect(text_of(response)).to include("No revenue recorded in this period.")
    expect(text_of(response)).to match(/- Gross revenue: Lago rejected the request .* \(HTTP 422\)\.\n/)
    expect(response.structured_content[:unavailable].keys).to eq([:gross_revenue])
  end

  it "answers with an error when no section is available" do
    %w[mrr gross_revenue invoiced_usage].each { |path| stub_lago("analytics/#{path}", status: 403, body: {}) }

    response = call_tool(described_class)

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("MRR: Lago refused", "Gross revenue: Lago refused")
  end
end
