# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::MetricCatalog do
  let(:storage) do
    { "name" => "Storage", "code" => "storage_gb", "aggregation_type" => "sum_agg", "field_name" => "gb",
      "recurring" => true, "rounding_function" => "ceil", "rounding_precision" => 2, "expression" => "event.gb * 2",
      "filters" => [{ "key" => "region", "values" => %w[eu us] }] }
  end
  let(:api_calls) do
    { "name" => "API calls", "code" => "api_calls", "aggregation_type" => "count_agg", "field_name" => nil,
      "recurring" => false, "rounding_function" => nil, "filters" => [] }
  end

  it "describes each metric's aggregation, filters, rounding and recurrence" do
    stub_lago("billable_metrics", body: { billable_metrics: [storage, api_calls] })

    text = text_of(call_tool(described_class))

    expect(text).to include(<<~TEXT.chomp)
      Storage (storage_gb)
      - Aggregation: sums property `gb` (sum_agg)
      - Expression: event.gb * 2
      - Filters: region in [eu, us]
      - Rounding: ceil to 2 decimal place(s)
      - Recurring: yes, units carry over to the next period
    TEXT
    expect(text).to include("API calls (api_calls)\n- Aggregation: counts events (count_agg)\n- Filters: none\n" \
                            "- Rounding: none\n- Recurring: no, units reset each period")
  end

  it "narrows the answer to one code" do
    stub_lago("billable_metrics", body: { billable_metrics: [storage, api_calls] })

    response = call_tool(described_class, code: "api_calls")

    expect(response.structured_content[:billable_metrics].pluck("code")).to eq(["api_calls"])
    expect(text_of(response)).not_to include("Storage")
  end

  it "says when no metric has the code" do
    stub_lago("billable_metrics", body: { billable_metrics: [storage] })

    expect(text_of(call_tool(described_class, code: "nope"))).to include("No billable metric has the code nope")
  end

  it "says when there are no metrics, and when the list may be cut short" do
    stub_lago("billable_metrics", body: { billable_metrics: [] })
    expect(text_of(call_tool(described_class))).to include("no billable metrics")

    unknown = { "name" => "Seats", "code" => "seats", "aggregation_type" => "custom_agg", "field_name" => "n" }
    stub_lago("billable_metrics", body: { billable_metrics: Array.new(100, unknown) })
    text = text_of(call_tool(described_class))

    expect(text).to include("Aggregation: property `n` (custom_agg)", "Only the first 100 metrics were read")
  end
end
