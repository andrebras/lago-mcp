# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::InvoiceLinks do
  let(:lago_id) { LagoPayloads::INVOICE_DEFAULTS["lago_id"] }

  it "gives the invoice's file links and says which links it does not offer" do
    stub_lago("invoices/#{lago_id}", body: {
                invoice: invoice_payload(file_url: "https://files.lago.test/acm.pdf", xml_url: nil,
                                         web_url: "https://app.lago.test/invoice/1")
              })

    response = call_tool(described_class, lago_invoice_id: lago_id)

    expect(text_of(response)).to include(
      "Invoice ACM-202611-001 (finalized):\n- PDF: https://files.lago.test/acm.pdf\n- E-invoicing XML: none\n" \
      "- Lago app page: https://app.lago.test/invoice/1",
      "Not offered: the customer portal link"
    )
    expect(response.structured_content[:links]).to eq(
      pdf: "https://files.lago.test/acm.pdf", xml: nil, lago_app: "https://app.lago.test/invoice/1"
    )
  end

  it "says when the PDF is not generated, and why for a draft" do
    stub_lago("invoices/#{lago_id}", body: { invoice: invoice_payload(status: "draft") })
    expect(text_of(call_tool(described_class, lago_invoice_id: lago_id))).to include(
      "- PDF: not generated yet (draft invoices have no PDF)\n- E-invoicing XML: none\n- Lago app page: none"
    )

    stub_lago("invoices/#{lago_id}", body: { invoice: invoice_payload })
    expect(text_of(call_tool(described_class, lago_invoice_id: lago_id))).to include("- PDF: not generated yet\n")
  end

  it "reports an unknown invoice" do
    stub_lago("invoices/nope", status: 404, body: {})

    response = call_tool(described_class, lago_invoice_id: "nope")

    expect(response.error?).to be(true)
  end
end
