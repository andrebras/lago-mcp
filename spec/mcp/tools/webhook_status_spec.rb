# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::WebhookStatus do
  let(:endpoints) do
    [
      { "lago_id" => "w1", "name" => "Billing sync", "webhook_url" => "https://user:pw@hooks.acme.test/T0/secret?token=secret",
        "signature_algo" => "hmac", "event_types" => nil, "created_at" => "2026-01-10T09:00:00Z",
        "signing_keys" => ["whsec_should_not_leak"] },
      { "lago_id" => "w2", "name" => nil, "webhook_url" => "http://localhost:4000/hooks",
        "signature_algo" => "jwt", "event_types" => %w[invoice.created invoice.voided], "created_at" => nil },
      { "lago_id" => "w3", "webhook_url" => "not a url", "event_types" => [] }
    ]
  end

  it "lists endpoints without secrets, and says delivery attempts are not available" do
    stub_lago("webhook_endpoints", body: { webhook_endpoints: endpoints })

    response = call_tool(described_class)
    text = text_of(response)

    expect(text).to include(
      "3 webhook endpoint(s):\n" \
      "- Billing sync: https://hooks.acme.test (signature hmac, since 2026-01-10) receives all event types\n" \
      "- http://localhost:4000 (signature jwt, since -) receives invoice.created, invoice.voided\n" \
      "- (URL not shown: it could not be read safely) (signature -, since -) receives no event types",
      "does not expose webhook delivery attempts"
    )
    expect(response.structured_content.to_json).not_to include("secret", "whsec", "user:pw")
    expect(response.structured_content[:delivery_attempts]).to be_nil
  end

  it "hides a URL that does not parse, or has no host" do
    stub_lago("webhook_endpoints", body: { webhook_endpoints: [{ "webhook_url" => "https://exa mple.test" },
                                                               { "webhook_url" => "hooks.acme.test/T0/secret" }] })

    text = text_of(call_tool(described_class))

    expect(text.scan("(URL not shown: it could not be read safely)").size).to eq(2)
    expect(text).not_to include("secret")
  end

  it "says when no endpoint is configured" do
    stub_lago("webhook_endpoints", body: { webhook_endpoints: [] })

    expect(text_of(call_tool(described_class))).to include("No webhook endpoints are configured")
  end
end
