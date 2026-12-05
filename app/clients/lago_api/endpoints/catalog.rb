# frozen_string_literal: true

module LagoApi
  module Endpoints
    # The organization's catalog: plans, add-ons, coupons, billable metrics and taxes.
    # Read-only: GET requests through the client's `get`.
    module Catalog
      def plans
        get("plans", per_page: Client::MAX_PER_PAGE).fetch("plans")
      end

      def plan(code)
        get("plans/#{escape(code)}").fetch("plan")
      end

      def add_ons
        get("add_ons", per_page: Client::MAX_PER_PAGE).fetch("add_ons")
      end

      def coupons
        get("coupons", per_page: Client::MAX_PER_PAGE).fetch("coupons")
      end

      def coupon(code)
        get("coupons/#{escape(code)}").fetch("coupon")
      end

      def billable_metrics
        get("billable_metrics", per_page: Client::MAX_PER_PAGE).fetch("billable_metrics")
      end

      def taxes
        get("taxes", per_page: Client::MAX_PER_PAGE).fetch("taxes")
      end
    end
  end
end
