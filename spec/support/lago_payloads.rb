# frozen_string_literal: true

# Minimal Lago API objects, shaped like https://getlago.com/docs/api-reference responses.
module LagoPayloads
  INVOICE_DEFAULTS = {
    "lago_id" => "3c903c90-3c90-3c90-3c90-3c903c903c90",
    "number" => "ACM-202611-001",
    "invoice_type" => "subscription",
    "status" => "finalized",
    "payment_status" => "succeeded",
    "payment_overdue" => false,
    "issuing_date" => "2026-11-01",
    "payment_due_date" => "2026-11-15",
    "currency" => "EUR",
    "coupons_amount_cents" => 0,
    "credit_notes_amount_cents" => 0,
    "prepaid_credit_amount_cents" => 0,
    "sub_total_excluding_taxes_amount_cents" => 10_000,
    "taxes_amount_cents" => 2_300,
    "total_amount_cents" => 12_300,
    "total_due_amount_cents" => 12_300,
    "created_at" => "2026-11-01T00:00:00Z",
    "customer" => { "external_id" => "acme", "name" => "Acme Inc" },
    "fees" => [],
    "applied_taxes" => []
  }.freeze

  def customer_payload(**overrides)
    {
      "lago_id" => "1a901a90-1a90-1a90-1a90-1a901a901a90",
      "external_id" => "acme",
      "name" => "Acme Inc",
      "email" => "billing@acme.test",
      "currency" => "EUR",
      "country" => "PT",
      "created_at" => "2025-03-01T10:00:00Z"
    }.merge(overrides.stringify_keys)
  end

  def subscription_payload(**overrides)
    {
      "lago_id" => "2b902b90-2b90-2b90-2b90-2b902b902b90",
      "external_id" => "acme-pro",
      "external_customer_id" => "acme",
      "plan_code" => "pro_monthly",
      "status" => "active",
      "billing_time" => "calendar",
      "started_at" => "2025-03-01T10:00:00Z",
      "ending_at" => nil,
      "next_plan_code" => nil,
      "downgrade_plan_date" => nil
    }.merge(overrides.stringify_keys)
  end

  def invoice_payload(**overrides)
    INVOICE_DEFAULTS.merge(overrides.stringify_keys)
  end

  def fee_payload(name:, type:, units:, amount_cents:)
    { "item" => { "type" => type, "code" => name.parameterize(separator: "_"), "name" => name },
      "units" => units, "amount_cents" => amount_cents }
  end
end

RSpec.configure do |config|
  config.include LagoPayloads
end
