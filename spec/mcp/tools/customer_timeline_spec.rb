# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::CustomerTimeline do
  let(:subscriptions) do
    [
      subscription_payload(started_at: "2026-11-20T09:00:00Z", previous_plan_code: "basic"),
      subscription_payload(external_id: "acme-old", plan_code: "basic", status: "terminated",
                           started_at: "2025-01-01T00:00:00Z", terminated_at: "2026-11-20T08:59:00Z"),
      subscription_payload(external_id: "acme-addon", status: "canceled", started_at: nil,
                           canceled_at: "2026-11-25T10:00:00Z")
    ]
  end
  let(:invoices) { [invoice_payload(issuing_date: "2026-11-21", payment_status: "failed", payment_overdue: true)] }
  let(:activity_log) do
    { "activity_type" => "invoice.payment_failure", "activity_source" => "system",
      "logged_at" => "2026-11-22T06:00:00Z" }
  end

  before do
    stub_lago("customers/acme", body: { customer: customer_payload })
    stub_lago("invoices", query: hash_including("external_customer_id" => "acme"), body: { invoices: })
    stub_lago("subscriptions", query: hash_including("status" => %w[active canceled incomplete pending terminated]),
                               body: { subscriptions: })
  end

  it "merges invoices, subscription changes and activity logs, oldest first, within the window" do
    logs = stub_lago("activity_logs", query: hash_including("from_date" => "2026-11-05T00:00:00Z"),
                                      body: { activity_logs: [activity_log] })

    response = call_tool(described_class, external_customer_id: "acme", since: "2026-11-05")

    expect(text_of(response)).to eq(<<~TEXT.chomp)
      [TEST] Timeline for acme since 2026-11-05: 5 event(s), oldest first
      - 2026-11-20 08:59 UTC · subscription · Subscription acme-old terminated (plan basic)
      - 2026-11-20 09:00 UTC · subscription · Subscription acme-pro changed plan from basic to pro_monthly
      - 2026-11-21 · invoice · Invoice ACM-202611-001 issued · EUR 123.00 · finalized, payment failed (overdue)
      - 2026-11-22 06:00 UTC · activity · invoice.payment_failure (source: system)
      - 2026-11-25 10:00 UTC · subscription · Subscription acme-addon canceled before it started (plan pro_monthly)
    TEXT
    expect(response.structured_content).to include(activity_logs_available: true, total_events: 5)
    expect(response.structured_content[:events].first).to include(at: "2026-11-20T08:59:00Z", kind: "subscription")
    expect(logs).to have_been_requested
  end

  it "still answers with invoices and subscriptions when activity logs are not on the plan" do
    stub_lago("invoices", query: hash_including("issuing_date_from" => "2026-11-21"), body: { invoices: })
    stub_lago("activity_logs", status: 403, body: { code: "feature_unavailable" })

    response = call_tool(described_class, external_customer_id: "acme", since: "2026-11-21", limit: 1)

    expect(text_of(response)).to include("since 2026-11-21: latest 1 of 2 events, oldest first")
    expect(text_of(response)).to include("canceled before it started")
    expect(text_of(response)).to end_with("so this timeline shows invoices and subscriptions only.")
    expect(response.structured_content).to include(activity_logs_available: false, total_events: 2)
  end

  it "says when nothing happened" do
    stub_lago("activity_logs", status: 404, body: {})

    text = text_of(call_tool(described_class, external_customer_id: "acme", since: "2026-12-01"))

    expect(text).to start_with("[TEST] Timeline for acme since 2026-12-01: nothing happened.")
  end

  it "looks back 30 days by default" do
    default_since = 30.days.ago.to_date.iso8601
    stub = stub_lago("invoices", query: hash_including("issuing_date_from" => default_since),
                                 body: { invoices: [] })
    stub_lago("activity_logs", body: { activity_logs: [] })

    response = call_tool(described_class, external_customer_id: "acme")

    expect(response.structured_content[:since]).to eq(default_since)
    expect(stub).to have_been_requested
  end

  it "rejects a since value that is not a date" do
    text = text_of(call_tool(described_class, external_customer_id: "acme", since: "last week"))

    expect(text).to eq("[TEST] since must be a date like 2026-11-01.")
  end

  it "fails readably when the customer does not exist" do
    stub_lago("customers/ghost", status: 404, body: {})

    response = call_tool(described_class, external_customer_id: "ghost")

    expect(response.error?).to be(true)
    expect(text_of(response)).to include("Lago has no object at customers/ghost")
  end
end
