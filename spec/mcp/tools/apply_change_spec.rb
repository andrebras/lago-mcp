# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::ApplyChange do
  include ActiveSupport::Testing::TimeHelpers

  let(:tool) { WriteHelpers::FakeWriteTool }
  let(:renamed) { { customer: customer_payload(name: "Acme Corp") } }

  before { stub_lago("customers/acme", body: { customer: customer_payload }) }

  def preview(**arguments)
    call_write_tool(tool, external_id: "acme", name: "Acme Corp", **arguments)
  end

  def token_from(response)
    response.structured_content.fetch(:confirmation_token)
  end

  def apply(token, context: write_tool_context)
    call_write_tool(described_class, context:, confirmation_token: token)
  end

  describe "preview" do
    it "describes the change and returns a confirmation token without writing" do
      response = preview

      expect(text_of(response)).to start_with("[TEST] Rename Acme Inc to Acme Corp\n\nNothing has changed yet.")
      expect(response.structured_content).to include(preview: { name: "Acme Corp" }, expires_in_seconds: 600)
      expect(text_of(response)).to end_with("confirmation_token: #{token_from(response)}")
      expect(a_request(:any, /lago\.test/).with { |request| request.method != :get }).not_to have_been_made
    end

    it "audits the preview with its summary" do
      allow(AuditLog).to receive(:record)

      preview

      expect(AuditLog).to have_received(:record)
        .with(hash_including(tool: "fake_write", phase: "preview", summary: "rename customer acme"), redact: [])
    end
  end

  describe "apply" do
    let!(:write) { stub_lago_write(:post, "customers", body: renamed) }

    it "makes the previewed change with the arguments from the token" do
      response = apply(token_from(preview))

      expect(text_of(response)).to eq("[TEST] Renamed to Acme Corp")
      expect(write.with(body: hash_including("customer" => { "external_id" => "acme", "name" => "Acme Corp" })))
        .to have_been_requested
    end

    it "sends an idempotency key derived from the token" do
      token = token_from(preview)

      apply(token)

      key = "lago-mcp-#{ConfirmationToken.digest(token).first(32)}"
      expect(write.with(body: hash_including("key" => key))).to have_been_requested
    end

    it "audits the apply without the token" do
      token = token_from(preview)
      allow(AuditLog).to receive(:record)

      apply(token)

      expect(AuditLog).to have_received(:record).with(
        hash_including(tool: "apply_change", phase: "apply", applied_tool: "fake_write", lago_status: "success",
                       token_digest: ConfirmationToken.digest(token).first(16), summary: "rename customer acme"),
        redact: [:confirmation_token]
      )
    end

    it "refuses the same token twice" do
      token = token_from(preview)
      apply(token)

      response = apply(token)

      expect(text_of(response)).to include("already applied")
      expect(write).to have_been_requested.once
    end

    it "refuses when the Lago data changed since the preview" do
      token = token_from(preview)
      stub_lago("customers/acme", body: { customer: customer_payload(name: "Someone else") })

      response = apply(token)

      expect(response.error?).to be(true)
      expect(text_of(response)).to include("changed since the preview")
      expect(write).not_to have_been_requested
    end
  end

  describe "token checks" do
    let!(:write) { stub_request(:post, /lago\.test/) }

    {
      "a tampered token" => ->(token) { "#{token[0..-3]}xx" },
      "a token signed with another secret" => lambda { |_token|
        ConfirmationToken.new(secret: "another-secret-that-is-long-enough-too").issue(
          ConfirmationToken::Payload.new(tool: "fake_write", arguments: { external_id: "acme", name: "X" },
                                         environment: "TEST", principal: "rspec", state_digest: "x")
        )
      },
      "garbage" => ->(_token) { "not-a-token" }
    }.each do |label, forge|
      it "rejects #{label}" do
        response = apply(forge.call(token_from(preview)))

        expect(text_of(response)).to include("invalid or has expired")
        expect(write).not_to have_been_requested
      end
    end

    it "rejects an expired token" do
      token = token_from(preview)

      response = travel(11.minutes) { apply(token) }

      expect(text_of(response)).to include("invalid or has expired")
      expect(write).not_to have_been_requested
    end

    it "rejects a token from another environment" do
      response = apply(token_from(preview), context: write_tool_context(environment: "PROD"))

      expect(text_of(response)).to include("another Lago environment")
      expect(write).not_to have_been_requested
    end

    it "rejects a token issued to another caller" do
      response = apply(token_from(preview), context: write_tool_context(principal: "someone-else"))

      expect(text_of(response)).to include("another caller")
      expect(write).not_to have_been_requested
    end

    it "rejects a token for a tool this server does not offer" do
      response = apply(token_from(preview), context: write_tool_context(write_tools: []))

      expect(text_of(response)).to include("does not offer")
      expect(write).not_to have_been_requested
    end
  end

  describe "Lago failures" do
    it "reports a rejected write with its status in the audit log" do
      stub_lago_write(:post, "customers", status: 422, body: { error: "Unprocessable" })
      token = token_from(preview)
      allow(AuditLog).to receive(:record)

      response = apply(token)

      expect(text_of(response)).to include("Lago rejected the request to customers (HTTP 422)")
      expect(AuditLog).to have_received(:record).with(hash_including(outcome: "error", lago_status: 422), anything)
    end

    it "says the outcome is unknown when Lago times out" do
      stub_request(:post, "#{LagoHelpers::BASE_URL}customers").to_timeout

      response = apply(token_from(preview))

      expect(text_of(response)).to include("may or may not have been made")
    end
  end
end
