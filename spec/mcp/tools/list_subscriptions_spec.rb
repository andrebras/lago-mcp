# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::ListSubscriptions do
  it "lists active subscriptions by default" do
    stub = stub_lago("subscriptions", query: hash_including("status" => ["active"]), body: {
                       subscriptions: [subscription_payload(next_plan_code: "basic", downgrade_plan_date: "2026-12-31")]
                     })

    text = text_of(call_tool(described_class))

    expect(text).to include("acme-pro · customer acme · plan pro_monthly · active")
    expect(text).to include("changes to basic on 2026-12-31")
    expect(stub).to have_been_requested
  end

  it "passes customer, plan and status filters to Lago" do
    stub = stub_lago(
      "subscriptions",
      query: hash_including("external_customer_id" => "acme", "plan_code" => "pro_monthly", "status" => ["terminated"]),
      body: { subscriptions: [] }
    )

    filters = { external_customer_id: "acme", plan_code: "pro_monthly", status: ["terminated"] }
    text = text_of(call_tool(described_class, **filters))

    expect(text).to eq("[TEST] No subscriptions match these filters.")
    expect(stub).to have_been_requested
  end
end
