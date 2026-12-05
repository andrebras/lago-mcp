# frozen_string_literal: true

# Turns Lago invoices, subscriptions and activity logs into timeline events:
# { at: Time, shown_at: "2026-11-01" or "2026-11-01 10:00 UTC", kind:, description: }.
module TimelineEvents
  module_function

  def from_invoices(invoices)
    invoices.filter_map { |invoice| build(invoice["issuing_date"], "invoice", issued(invoice)) }
  end

  def issued(invoice)
    "Invoice #{invoice["number"]} issued · #{Formatting.money(invoice["total_amount_cents"], invoice["currency"])} · " \
      "#{invoice["status"]}, payment #{invoice["payment_status"] || "-"}#{" (overdue)" if invoice["payment_overdue"]}"
  end

  def from_subscriptions(subscriptions)
    subscriptions.flat_map do |sub|
      name = "Subscription #{sub["external_id"]}"
      [
        build(sub["started_at"], "subscription", started(name, sub)),
        build(sub["terminated_at"], "subscription", "#{name} terminated (plan #{sub["plan_code"]})"),
        build(sub["canceled_at"], "subscription", "#{name} canceled before it started (plan #{sub["plan_code"]})")
      ].compact
    end
  end

  def from_activity_logs(logs)
    logs.filter_map do |log|
      build(log["logged_at"], "activity", "#{log["activity_type"]} (source: #{log["activity_source"] || "-"})")
    end
  end

  def started(name, sub)
    return "#{name} started on plan #{sub["plan_code"]}" if sub["previous_plan_code"].blank?

    "#{name} changed plan from #{sub["previous_plan_code"]} to #{sub["plan_code"]}"
  end

  # Lago sends dates ("2026-11-01") for invoices and UTC datetimes for the rest; both sort as UTC times.
  def build(value, kind, description)
    return if value.blank?

    at = Time.zone.parse(value.to_s)
    shown_at = value.to_s.length == 10 ? value.to_s : at.strftime("%Y-%m-%d %H:%M UTC")
    { at:, shown_at:, kind:, description: }
  end
end
