# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::BillingHealth do
  def stub_check(filter, invoices)
    stub_lago("invoices", query: hash_including(filter), body: { invoices: })
  end

  def stub_all_checks(overdue: [], failed_payments: [], drafts: [], failed: [])
    stub_check({ "payment_overdue" => "true" }, overdue)
    stub_check({ "payment_status" => "failed" }, failed_payments)
    stub_check({ "status" => "draft" }, drafts)
    stub_check({ "status" => "failed" }, failed)
  end

  it "reports a healthy state with no alerts" do
    stub_all_checks

    response = call_tool(described_class)

    expect(text_of(response)).to eq("[TEST] All invoices: billing looks healthy, no problems found.")
    expect(response.structured_content).to include(healthy: true, alerts: [])
    expect(response.structured_content[:counts]).to eq(overdue: 0, failed_payments: 0, stale_drafts: 0,
                                                       failed_invoices: 0)
  end

  it "flags overdue invoices, failed payments and failed invoices with totals per currency" do
    stub_all_checks(
      overdue: [invoice_payload(payment_overdue: true), invoice_payload(number: "ACM-2", currency: "USD")],
      failed_payments: [invoice_payload(payment_status: "failed")],
      failed: [invoice_payload(number: "ACM-3", status: "failed", total_due_amount_cents: 0)]
    )

    response = call_tool(described_class)
    data = response.structured_content

    expect(text_of(response)).to include("problems found by 3 of 4 checks",
                                         "Overdue invoices: 2 (EUR 123.00, USD 123.00 due)")
    expect(text_of(response)).to include("  - ACM-202611-001 · acme · EUR 123.00 due · issued 2026-11-01")
    expect(data[:counts]).to include(overdue: 2, failed_payments: 1, failed_invoices: 1)
    expect(data[:alerts].pluck(:check, :severity)).to eq([%w[overdue warning], %w[failed_payments critical],
                                                          %w[failed_invoices critical]])
  end

  it "applies the overdue amount and draft age thresholds" do
    stub_all_checks(
      overdue: [invoice_payload(total_due_amount_cents: 500)],
      drafts: [invoice_payload(number: "OLD", status: "draft", created_at: 10.days.ago.iso8601),
               invoice_payload(number: "NEW", status: "draft", created_at: 1.day.ago.iso8601),
               invoice_payload(number: "UNDATED", status: "draft", created_at: nil)]
    )

    response = call_tool(described_class, min_overdue_amount_cents: 1_000, max_draft_age_days: 3)

    expect(response.structured_content[:counts]).to include(overdue: 0, stale_drafts: 1)
    expect(response.structured_content[:invoices][:stale_drafts].pluck("number")).to eq(["OLD"])
    expect(response.structured_content[:thresholds]).to eq(min_overdue_amount_cents: 1_000, max_draft_age_days: 3)
  end

  it "says when a check hit the page limit, and lists only the first invoices" do
    stub_all_checks(failed_payments: Array.new(100) { |i| invoice_payload(number: "INV-#{i}") })

    response = call_tool(described_class)

    expect(text_of(response)).to include("Failed payments: 100+ (EUR 12,300.00 due), critical:", "  - and 90 more")
    expect(response.structured_content[:truncated]).to include(failed_payments: true, overdue: false)
    expect(response.structured_content[:alerts].first).to include(check: "failed_payments", truncated: true)
  end

  it "only reads invoices issued since the given date" do
    stub = stub_lago("invoices", query: hash_including("issuing_date_from" => "2026-11-01"), body: { invoices: [] })

    text = text_of(call_tool(described_class, since: "2026-11-01"))

    expect(text).to eq("[TEST] Invoices issued since 2026-11-01: billing looks healthy, no problems found.")
    expect(stub).to have_been_requested.times(4)
  end

  it "rejects a since value that is not a date" do
    text = text_of(call_tool(described_class, since: "yesterday"))

    expect(text).to eq("[TEST] since must be a date like 2026-11-01.")
  end
end
