# frozen_string_literal: true

require "rails_helper"

RSpec.describe LagoApi::WriteClient do
  subject(:client) { write_client }

  describe "allowed write endpoints" do
    # Every Lago write lago-mcp can make is listed here. Adding one needs a deliberate change to this list.
    it "exposes exactly the reviewed write endpoints" do
      expect(described_class.public_instance_methods(false)).to contain_exactly(
        :change_plan, :terminate_subscription
      )
    end
  end

  describe "#change_plan" do
    it "assigns the new plan to the existing subscription" do
      stub = stub_lago_write(:post, "subscriptions", body: { subscription: subscription_payload })
             .with(body: { subscription: { external_customer_id: "acme", external_id: "acme-pro",
                                           plan_code: "pro_yearly" } }.to_json)

      client.change_plan(external_customer_id: "acme", external_id: "acme-pro", plan_code: "pro_yearly")

      expect(stub).to have_been_requested
    end
  end

  describe "#terminate_subscription" do
    it "terminates the active subscription" do
      stub = stub_lago_write(:delete, "subscriptions/acme%2Fpro", body: { subscription: subscription_payload })

      client.terminate_subscription("acme/pro")

      expect(stub).to have_been_requested
    end
  end

  describe ".from_config" do
    it "builds a client from Rails configuration" do
      expect(described_class.from_config).to be_a(described_class)
    end

    it "refuses to start without an API key" do
      config = ActiveSupport::OrderedOptions.new.merge!(api_key: "", api_url: LagoHelpers::BASE_URL)

      expect { described_class.from_config(config) }.to raise_error(ArgumentError, /LAGO_API_KEY/)
    end
  end

  describe "requests" do
    it "sends JSON bodies with the API key" do
      stub = stub_lago_write(:post, "things", body: { thing: { "id" => 1 } })
             .with(body: { thing: { name: "x" } }.to_json, headers: { "Authorization" => "Bearer test-api-key" })

      expect(client.send(:post, "things", { thing: { name: "x" } })).to eq("thing" => { "id" => 1 })
      expect(stub).to have_been_requested
    end

    it "sends DELETE parameters in the query string" do
      stub = stub_request(:delete, "#{LagoHelpers::BASE_URL}things/1").with(query: { "status" => "active" })
                                                                      .to_return(status: 200, body: "{}")

      client.send(:delete, "things/1", { status: "active", ignored: nil })

      expect(stub).to have_been_requested
    end

    it "never retries, even on a server error" do
      stub = stub_lago_write(:post, "things", status: 503, body: {})

      expect { client.send(:post, "things") }.to raise_error(LagoApi::Error::Unavailable)
      expect(stub).to have_been_requested.once
    end

    it "says the outcome is unknown on a timeout" do
      stub_request(:post, "#{LagoHelpers::BASE_URL}things").to_timeout

      expect { client.send(:post, "things") }.to raise_error(described_class::OutcomeUnknown, /may or may not/)
    end
  end
end
