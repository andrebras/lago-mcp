# frozen_string_literal: true

module LagoApi
  module Endpoints
    # Invoices and credit notes. Read-only: GET requests through the client's `get`.
    module Invoices
      def invoice(lago_id)
        get("invoices/#{escape(lago_id)}").fetch("invoice")
      end

      # Filters are Lago's GET /invoices query parameters; nil values are left out of the request.
      def invoices(per_page: Client::MAX_PER_PAGE, **filters)
        unknown = filters.keys - Client::INVOICE_FILTERS
        raise ArgumentError, "Unknown invoice filter(s): #{unknown.join(", ")}" if unknown.any?

        get("invoices", filters.merge(per_page:)).fetch("invoices")
      end

      # invoice_number narrows the list to one invoice's credit notes (Lago filters on the related invoice number).
      def credit_notes(external_customer_id: nil, invoice_number: nil, per_page: Client::MAX_PER_PAGE)
        get("credit_notes", external_customer_id:, invoice_number:, per_page:).fetch("credit_notes")
      end

      # Paged list for organization-wide reports; reads at most max_pages pages of Client::MAX_PER_PAGE records.
      # Dates are YYYY-MM-DD and filter on the credit note's issuing date.
      def credit_note_pages(max_pages:, issuing_date_from: nil, issuing_date_to: nil, external_customer_id: nil)
        filters = { issuing_date_from:, issuing_date_to:, external_customer_id: }
        get_pages("credit_notes", "credit_notes", filters, max_pages)
      end

      # Paged list for organization-wide reports; reads at most max_pages pages of Client::MAX_PER_PAGE records.
      # Dates are YYYY-MM-DD and filter on the invoice's issuing date.
      def invoice_pages(max_pages:, status: nil, issuing_date_from: nil, issuing_date_to: nil)
        get_pages("invoices", "invoices", { status:, issuing_date_from:, issuing_date_to: }, max_pages)
      end
    end
  end
end
