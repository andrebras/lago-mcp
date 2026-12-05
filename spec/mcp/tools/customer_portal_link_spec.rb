# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::CustomerPortalLink do
  let(:portal_url) { "https://app.lago.test/customer-portal/s3cr3t-token" }

  it "returns the link with a warning, and audits the issuance without the link" do
    stub_lago("customers/acme/portal_url", body: { customer: { portal_url: } })
    allow(AuditLog).to receive(:record)

    response = call_tool(described_class, external_customer_id: "acme")

    expect(text_of(response)).to include("Customer portal link for acme: #{portal_url}", "Sensitive link")
    expect(response.structured_content).to include(portal_url:, sensitive: true)
    expect(AuditLog).to have_received(:record).with(
      hash_including(tool: "customer_portal_link", phase: "link_issued", arguments: { external_customer_id: "acme" }),
      redact: []
    )
    expect(AuditLog).not_to have_received(:record).with(satisfy { |entry| entry.to_json.include?("s3cr3t") }, any_args)
  end

  it "is marked as not read-only and destructive" do
    expect(described_class.annotations.to_h).to include(readOnlyHint: false, destructiveHint: true)
  end

  it "reports a key without write permission as a tool error, audited as a request only" do
    stub_lago("customers/acme/portal_url", status: 403, body: {})
    allow(AuditLog).to receive(:record)

    expect(call_tool(described_class, external_customer_id: "acme").error?).to be(true)
    expect(AuditLog).to have_received(:record).with(hash_including(phase: "link_requested", outcome: "error"),
                                                    redact: [])
  end
end
