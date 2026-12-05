# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::DiffEnvironments do
  let(:compare_url) { "https://lago-compare.test/api/v1/" }
  let(:comparison) do
    { lago: LagoApi::Client.new(api_key: "compare-api-key", base_url: compare_url, retries: 0), environment: "PROD" }
  end
  let(:context) { tool_context.merge(environment: "DEV", comparison:) }

  def stub_compare(path, body:, status: 200)
    stub_request(:get, "#{compare_url}#{path}")
      .with(query: hash_including({}), headers: { "Authorization" => "Bearer compare-api-key" })
      .to_return(status:, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end

  def diff(**arguments)
    described_class.call(**arguments, server_context: context)
  end

  def plan(code, amount_cents: 8_000, charges: [])
    { "lago_id" => SecureRandom.uuid, "code" => code, "name" => code.titleize, "interval" => "monthly",
      "amount_cents" => amount_cents, "amount_currency" => "EUR", "created_at" => Time.current.iso8601,
      "charges" => charges, "taxes" => [{ "lago_id" => SecureRandom.uuid, "code" => "vat" }] }
  end

  def charge(amount, metric: "api")
    { "lago_id" => SecureRandom.uuid, "billable_metric_code" => metric, "charge_model" => "standard",
      "properties" => { "amount" => amount }, "filters" => [] }
  end

  describe "plans" do
    before do
      stub_lago("plans", body: { plans: [plan("pro", charges: [charge("1"), charge("5")]),
                                         plan("beta"), plan("same")] })
      stub_compare("plans", body: { plans: [plan("pro", amount_cents: 9_000, charges: [charge("5"), charge("2")]),
                                            plan("legacy"), plan("same")] })
    end

    it "names both environments and reports codes on one side only" do
      text = diff(entity: "plans").content.first[:text]

      expect(text).to start_with("[DEV] Compared with PROD (this server is DEV).")
      expect(text).to include("- Only in DEV: beta", "- Only in PROD: legacy")
      expect(text).not_to include("same")
    end

    it "reports changed fields, ignoring ids, timestamps and order, and keeps repeated charges apart" do
      response = diff(entity: "plans")
      changed = response.structured_content.dig(:entities, "plans", :changed)

      expect(response.structured_content).to include(environment: "DEV", compared_with: "PROD")
      expect(changed.pluck(:code)).to eq(["pro"])
      expect(changed.first[:changes].pluck(:field))
        .to eq(["amount_cents", "charges.api/standard.properties.amount"])
      expect(response.content.first[:text]).to include("pro: amount_cents is 8000 in DEV, 9000 in PROD")
    end
  end

  describe "billable metrics" do
    def metric(code, **overrides)
      { "lago_id" => SecureRandom.uuid, "code" => code, "aggregation_type" => "sum_agg", "field_name" => "bytes",
        "created_at" => Time.current.iso8601,
        "filters" => [{ "key" => "region", "values" => %w[eu us] }] }.merge(overrides)
    end

    before do
      stub_lago("billable_metrics", body: { billable_metrics: [metric("storage"), metric("api")] })
      stub_compare("billable_metrics", body: {
                     billable_metrics: [metric("storage", "filters" => [{ "key" => "region", "values" => %w[eu] }]),
                                        metric("api", "aggregation_type" => "count_agg", "field_name" => nil)]
                   })
    end

    it "points at the field that changed, down to list items" do
      text = diff(entity: "billable_metrics").content.first[:text]

      expect(text).to include('api: aggregation_type is "sum_agg" in DEV, "count_agg" in PROD')
      expect(text).to include('api: field_name is "bytes" in DEV, missing in PROD')
      expect(text).to include('storage: filters[0].values is ["eu","us"] in DEV, ["eu"] in PROD')
    end
  end

  it "ignores ids and timestamps at every level" do
    nested = lambda do
      plan("pro", charges: [charge("1").merge("filters" => [{ "lago_id" => SecureRandom.uuid, "values" => {} }])])
        .merge("minimum_commitment" => { "lago_id" => SecureRandom.uuid, "amount_cents" => 100,
                                         "updated_at" => Time.current.iso8601 })
    end
    stub_lago("plans", body: { plans: [nested.call] })
    stub_compare("plans", body: { plans: [nested.call] })

    expect(diff(entity: "plans").content.first[:text]).to include("Plans: no differences.")
  end

  describe "a full comparison" do
    before do
      %w[plans billable_metrics add_ons coupons taxes].each do |name|
        stub_lago(name, body: { name => [] })
        stub_compare(name, body: { name => [] })
      end
      stub_compare("taxes", body: { taxes: Array.new(100) { |i| { "code" => "tax_#{i}", "rate" => 1 } } })
    end

    it "compares every entity by default and warns when a list may be cut off" do
      text = diff.content.first[:text]

      expect(text).to include("Plans: no differences.", "Billable metrics: no differences.", "Coupons: no differences.")
      expect(text).to include("Warning: PROD returned 100 taxes, the most read at once.")
    end
  end

  it "answers clearly when the entity is unknown" do
    expect(diff(entity: "invoices").content.first[:text]).to include("Unknown entity invoices")
  end

  it "names the comparison environment and key when the comparison side fails" do
    stub_lago("add_ons", body: { add_ons: [] })
    stub_compare("add_ons", status: 401, body: {})

    response = diff(entity: "add_ons")
    text = response.content.first[:text]

    expect(response.error?).to be(true)
    expect(text).to include("Could not read the comparison environment PROD", "LAGO_COMPARE_API_KEY")
    expect(text).not_to include("compare-api-key", "test-api-key")
  end
end
