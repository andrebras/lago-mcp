# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::ChangeSubscription do
  def plan(code, amount_cents, interval: "monthly", currency: "EUR")
    { "code" => code, "name" => code.titleize, "interval" => interval, "amount_cents" => amount_cents,
      "amount_currency" => currency }
  end

  def preview(**arguments)
    call_write_tool(described_class, external_id: "acme-pro", **arguments)
  end

  before do
    stub_lago("subscriptions/acme-pro", body: { subscription: subscription_payload })
    stub_lago("plans/pro_monthly", body: { plan: plan("pro_monthly", 4_900) })
  end

  it "is marked as destructive, because it can terminate" do
    expect(described_class.annotations.to_h).to include(readOnlyHint: false, destructiveHint: true)
  end

  describe "change_plan" do
    before { stub_lago("plans/pro_yearly", body: { plan: plan("pro_yearly", 59_000, interval: "yearly") }) }

    it "previews an upgrade without writing" do
      response = preview(action: "change_plan", plan_code: "pro_yearly")

      expect(text_of(response)).to start_with(<<~TEXT.chomp)
        [TEST] Subscription acme-pro (active) · customer acme
        Current plan: pro_monthly (Pro Monthly) · monthly · EUR 49.00 base fee
        New plan: pro_yearly (Pro Yearly) · yearly · EUR 590.00 base fee
        Lago treats this as an upgrade: the new plan starts now.
        Prorated amounts on the next invoice are not previewed.
      TEXT
      expect(a_write_request).not_to have_been_made
    end

    it "previews a downgrade, comparing against the subscription's overridden fee" do
      stub_lago("subscriptions/acme-pro", body: { subscription: subscription_payload(plan_amount_cents: 50_000) })

      text = text_of(preview(action: "change_plan", plan_code: "pro_yearly"))

      expect(text).to include("monthly · EUR 500.00 base fee", "downgrade: the new plan starts at the end")
    end

    it "warns when the currencies differ" do
      stub_lago("plans/pro_usd", body: { plan: plan("pro_usd", 4_900, currency: "USD") })

      expect(text_of(preview(action: "change_plan", plan_code: "pro_usd"))).to include("different currencies")
    end

    it "applies the plan change after confirmation" do
      changed = subscription_payload(plan_code: "pro_yearly")
      write = stub_lago_write(:post, "subscriptions", body: { subscription: changed }).with(
        body: { subscription: { external_customer_id: "acme", external_id: "acme-pro", plan_code: "pro_yearly" } }
      )

      response = apply_preview(preview(action: "change_plan", plan_code: "pro_yearly"))

      expect(text_of(response)).to eq("[TEST] Done. Subscription acme-pro is now active on pro_yearly.")
      expect(write).to have_been_requested
    end

    it "refuses when the target plan's price changed after the preview" do
      response = preview(action: "change_plan", plan_code: "pro_yearly")
      stub_lago("plans/pro_yearly", body: { plan: plan("pro_yearly", 69_000, interval: "yearly") })

      expect(text_of(apply_preview(response))).to include("changed since the preview")
      expect(a_write_request).not_to have_been_made
    end

    it "needs a plan code" do
      expect(text_of(preview(action: "change_plan"))).to include("needs the plan_code")
    end

    it "refuses to move to the same plan" do
      expect(text_of(preview(action: "change_plan", plan_code: "pro_monthly"))).to include("already on pro_monthly")
    end
  end

  describe "terminate" do
    it "previews the termination without writing" do
      stub_lago("subscriptions/acme-pro", body: { subscription: subscription_payload(next_plan_code: "basic") })

      text = text_of(preview(action: "terminate"))

      expect(text).to include("Change: terminate it now, on plan pro_monthly. The pending change to basic is dropped.")
      expect(text).to include("This cannot be undone.")
      expect(a_write_request).not_to have_been_made
    end

    it "terminates after confirmation" do
      write = stub_lago_write(:delete, "subscriptions/acme-pro",
                              body: { subscription: subscription_payload(status: "terminated") })

      response = apply_preview(preview(action: "terminate"))

      expect(text_of(response)).to eq("[TEST] Done. Subscription acme-pro is now terminated on pro_monthly.")
      expect(write).to have_been_requested
    end

    it "mentions a pending downgrade in the result" do
      stub_lago_write(:post, "subscriptions",
                      body: { subscription: subscription_payload(next_plan_code: "basic") })
      stub_lago("plans/basic", body: { plan: plan("basic", 900) })

      response = apply_preview(preview(action: "change_plan", plan_code: "basic"))

      expect(text_of(response)).to end_with("on pro_monthly, moving to basic later.")
    end
  end

  it "audits the action and IDs" do
    allow(AuditLog).to receive(:record)

    preview(action: "terminate")

    expect(AuditLog).to have_received(:record)
      .with(hash_including(phase: "preview", summary: "terminate subscription acme-pro"), redact: [])
  end
end
