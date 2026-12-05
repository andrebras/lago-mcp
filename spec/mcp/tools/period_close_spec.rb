# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::PeriodClose do
  let(:november) { { "issuing_date_from" => "2026-11-01", "issuing_date_to" => "2026-11-30" } }

  def tax(code, rate, amount_cents, base_cents)
    { "tax_code" => code, "tax_name" => "VAT #{rate}%", "tax_rate" => rate, "amount_cents" => amount_cents,
      "fees_amount_cents" => base_cents }
  end

  def stub_list(path, key, records, query: hash_including({}), meta: {})
    stub_lago(path, query:, body: { key => records, meta: { next_page: nil, total_count: records.size }.merge(meta) })
  end

  def credit_note(number, issuing_date)
    { "number" => number, "invoice_number" => "ACM-202611-001", "issuing_date" => issuing_date, "currency" => "EUR",
      "sub_total_excluding_taxes_amount_cents" => 1_000, "taxes_amount_cents" => 230, "total_amount_cents" => 1_230,
      "credit_amount_cents" => 1_230, "refund_amount_cents" => 0, "customer" => { "external_id" => "acme" } }
  end

  context "with a month of invoices and credit notes" do
    before do
      stub_list("invoices", :invoices, [
                  invoice_payload(applied_taxes: [tax("pt_vat", 23.0, 2_300, 10_000)],
                                  sub_total_including_taxes_amount_cents: 12_300, prepaid_credit_amount_cents: 1_000,
                                  total_amount_cents: 11_300),
                  invoice_payload(number: "ACM-202611-002", issuing_date: "2026-11-30",
                                  sub_total_including_taxes_amount_cents: 12_300,
                                  applied_taxes: [tax("pt_vat", 23.0, 230, 1_000), tax("pt_reduced", 6.0, 60, 1_000)]),
                  invoice_payload(number: "GLX-202611-001", currency: "USD", applied_taxes: []),
                  invoice_payload(number: "ACM-202610-009", issuing_date: "2026-10-31"),
                  invoice_payload(number: "DRAFT", status: "draft")
                ], query: hash_including(november.merge("status" => "finalized")))
      notes = [credit_note("CN-1", "2026-11-15"), credit_note("CN-0", "2026-12-01"), credit_note("CN-X", nil)]
      stub_list("credit_notes", :credit_notes, notes, query: hash_including(november))
    end

    it "totals finalized invoices issued in the month per currency, from subtotal to total" do
      response = call_tool(described_class, month: "2026-11")
      eur = response.structured_content.dig(:invoices, :totals_by_currency, "EUR")

      expect(text_of(response)).to include("Finalized invoices: 3\n- EUR: 2 invoice(s) · coupons deducted EUR 0.00 · " \
                                           "subtotal before tax EUR 200.00 · taxes EUR 46.00 · subtotal with tax " \
                                           "EUR 246.00 · prepaid credits EUR 10.00 · progressive billing credits " \
                                           "EUR 0.00 · credit notes applied EUR 0.00 · total EUR 236.00")
      expect(text_of(response)).to include("- USD: 1 invoice(s)")
      expect(eur).to include("count" => 2, "sub_total_including_taxes_amount_cents" => 24_600,
                             "total_amount_cents" => 23_600)
      expect(text_of(response)).to include("- ACM-202611-002 · 2026-11-30 · acme · subtotal EUR 100.00")
    end

    it "splits taxes by currency and rate" do
      response = call_tool(described_class, month: "2026-11")

      expect(text_of(response)).to include("- EUR · VAT 6.0% (pt_reduced, 6.0%): EUR 0.60 on EUR 10.00\n" \
                                           "- EUR · VAT 23.0% (pt_vat, 23.0%): EUR 25.30 on EUR 110.00")
      expect(response.structured_content.dig(:invoices, :taxes_by_rate).size).to eq(2)
    end

    it "lists the credit notes issued in the month" do
      response = call_tool(described_class, month: "2026-11")
      notes = response.structured_content[:credit_notes]

      expect(text_of(response)).to include("Credit notes issued: 1\n- EUR: 1 credit note(s) · subtotal before tax " \
                                           "EUR 10.00 · taxes EUR 2.30 · total EUR 12.30 · credited EUR 12.30")
      expect(text_of(response)).to include("- CN-1 · 2026-11-15 · invoice ACM-202611-001 · tax EUR 2.30")
      expect(notes[:records].sole).to include("number" => "CN-1", "external_customer_id" => "acme")
    end
  end

  it "says when Lago's invoice list has no tax breakdown" do
    stub_list("invoices", :invoices, [invoice_payload.except("applied_taxes")])
    stub_list("credit_notes", :credit_notes, [])

    text = text_of(call_tool(described_class, month: "2026-11"))

    expect(text).to include("1 invoice(s) have no applied_taxes in Lago's invoice list")
    expect(text).to include("Credit notes issued: 0")
  end

  it "says when the invoices were capped, so the totals are partial" do
    page = Array.new(51) { |n| invoice_payload(number: "INV-#{n}") }
    invoices = stub_list("invoices", :invoices, page, meta: { next_page: 2, total_count: 1_234 })
    stub_list("credit_notes", :credit_notes, [])

    text = text_of(call_tool(described_class, month: "2026-11"))

    expect(text).to include("Capped at 510 finalized invoices of 1234: the totals above are partial.")
    expect(text).to include("- … and 460 more in the structured data")
    expect(invoices).to have_been_requested.times(described_class::INVOICE_PAGES)
  end

  it "closes last month by default" do
    last_month = Date.current.prev_month
    dates = { "issuing_date_from" => last_month.beginning_of_month.iso8601,
              "issuing_date_to" => last_month.end_of_month.iso8601 }
    stub_list("invoices", :invoices, [], query: hash_including(dates))
    stub_list("credit_notes", :credit_notes, [], query: hash_including(dates))

    text = text_of(call_tool(described_class))

    expect(text).to include("Period close for #{last_month.strftime("%Y-%m")}", "Finalized invoices: 0")
  end

  it "refuses a month that is not YYYY-MM" do
    expect(text_of(call_tool(described_class, month: "2026-13"))).to include("month must be YYYY-MM")
  end
end
