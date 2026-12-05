# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::TraceEvent do
  let(:event) do
    { "transaction_id" => "tx-1", "code" => "api_calls", "external_subscription_id" => "acme-pro",
      "lago_subscription_id" => "2b90", "timestamp" => "2026-12-03T10:00:00.000Z",
      "created_at" => "2026-12-03T10:00:01Z", "properties" => { "region" => "eu" } }
  end
  let(:metric) { { "name" => "API calls", "code" => "api_calls", "aggregation_type" => "count_agg" } }

  def usage(charges)
    { "from_datetime" => "2026-12-01T00:00:00Z", "to_datetime" => "2026-12-31T23:59:59Z", "currency" => "EUR",
      "charges_usage" => charges }
  end

  def stub_trace(event: self.event, metrics: [metric], charges: nil, plan: nil)
    stub_lago("events/tx-1", body: { event: })
    stub_lago("billable_metrics", body: { billable_metrics: metrics })
    stub_lago("subscriptions/acme-pro", body: { subscription: subscription_payload(plan:) })
    return unless charges

    stub_lago("customers/acme/current_usage", query: { "external_subscription_id" => "acme-pro" },
                                              body: { customer_usage: usage(charges) })
  end

  def trace
    call_tool(described_class, transaction_id: "tx-1")
  end

  it "follows the event to its metric and the subscription's current usage" do
    stub_trace(charges: [{ "units" => "12.0", "amount_cents" => 600, "billable_metric" => { "code" => "api_calls" } }])

    response = trace

    expect(text_of(response)).to include(
      "Event tx-1 was received by Lago.\n- Code: api_calls · matching metric: API calls (api_calls, count_agg)\n" \
      "- Subscription: acme-pro\n- Timestamp: 2026-12-03T10:00:00.000Z · received 2026-12-03T10:00:01Z\n" \
      "- Properties: {\"region\":\"eu\"}\n" \
      "Current usage (2026-12-01 to 2026-12-31) shows 12.0 unit(s) for this metric, EUR 6.00 so far.",
      "cannot prove that this one event was counted"
    )
    expect(response.structured_content[:usage_check]).to include(status: "usage_found", units: "12.0")
  end

  it "says when the metric shows no units" do
    stub_trace(charges: [{ "units" => "0.0", "amount_cents" => 0, "billable_metric" => { "code" => "api_calls" } }])

    expect(text_of(trace)).to include("shows 0 units for this metric")
  end

  it "says when the plan does not charge the metric" do
    stub_trace(charges: [], plan: { "charges" => [{ "billable_metric_code" => "storage" }] })

    expect(text_of(trace)).to include("plan has no charge on this metric")
  end

  it "says when the metric is missing from usage although the plan may charge it" do
    stub_trace(charges: [], plan: { "charges" => [{ "billable_metric_code" => "api_calls" }] })
    expect(trace.structured_content[:usage_check]).to include(status: "not_in_usage")

    stub_trace(charges: [])
    expect(text_of(trace)).to include("does not appear in the subscription's current usage")
  end

  it "does not check usage for an event outside the current period" do
    stub_trace(event: event.merge("timestamp" => "2026-11-20T00:00:00Z", "created_at" => nil), charges: [])

    text = text_of(trace)

    expect(text).to include("outside the current period (2026-12-01 to 2026-12-31)", "received -")
  end

  it "says when no metric has the event's code" do
    stub_trace(event: event.merge("lago_subscription_id" => nil), metrics: [])

    text = text_of(trace)

    expect(text).to include("matching metric: none", "(not linked to a Lago subscription)")
    expect(text).to include("No billable metric has the code api_calls")
  end

  it "says when usage cannot be checked" do
    stub_lago("events/tx-1", body: { event: })
    stub_lago("billable_metrics", body: { billable_metrics: [metric] })
    stub_lago("subscriptions/acme-pro", status: 404, body: {})

    expect(trace.structured_content[:usage_check]).to include(status: "unchecked")
  end

  it "says when Lago has no such event" do
    stub_lago("events/tx-1", status: 404, body: {})

    response = trace

    expect(text_of(response)).to include("Lago has no event with transaction ID tx-1")
    expect(response.structured_content).to include(found: false)
  end
end
