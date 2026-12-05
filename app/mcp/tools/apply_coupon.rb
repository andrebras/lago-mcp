# frozen_string_literal: true

module Tools
  # Previews applying an existing coupon to a customer. apply_change applies it.
  class ApplyCoupon < WriteTool
    writes "Apply coupon", destructive: false
    description <<~TEXT.squish
      Previews applying one existing coupon (by its code; plan_catalog lists them) to one customer, with the
      coupon's own amount or percentage, frequency and duration. Lago deducts it from the customer's next
      invoices. It changes nothing by itself: it returns a preview and a confirmation token for apply_change.
    TEXT
    input_schema(
      properties: {
        external_customer_id: { type: "string", minLength: 1, description: "The customer's external ID" },
        coupon_code: { type: "string", minLength: 1, description: "The coupon's code" }
      },
      required: %w[external_customer_id coupon_code]
    )

    class << self
      private

      def snapshot(lago:, external_customer_id:, coupon_code:, **)
        coupon = lago.coupon(coupon_code)
        raise Refused, "Coupon #{coupon_code} is #{coupon["status"]}, so it cannot be applied." unless
          coupon["status"] == "active"

        { customer: lago.customer(external_customer_id), coupon:,
          applied: lago.applied_coupons(external_customer_id:, status: "active").pluck("coupon_code").sort }
      end

      def state(snapshot)
        { coupon: snapshot[:coupon].slice("status", "amount_cents", "percentage_rate", "frequency"),
          applied: snapshot[:applied] }
      end

      def preview(snapshot, coupon_code:, **)
        customer, coupon, applied = snapshot.values_at(:customer, :coupon, :applied)
        lines = [
          "Customer #{customer["name"]} (external_id: #{customer["external_id"]})",
          "Change: apply coupon #{coupon_code} (#{coupon["name"]}): #{discount(coupon)}, #{frequency(coupon)}.",
          "Active coupons now: #{applied.presence&.join(", ") || "none"}"
        ]
        lines << "Note: this coupon is already active for this customer; Lago may refuse it." if
          coupon_code.in?(applied)

        ToolResult.new(text: lines.join("\n"), data: { coupon:, active_coupons: applied })
      end

      def discount(coupon)
        return "#{coupon["percentage_rate"]}% off" if coupon["coupon_type"] == "percentage"

        "#{Formatting.money(coupon["amount_cents"], coupon["amount_currency"])} off"
      end

      def frequency(coupon)
        case coupon["frequency"]
        when "recurring" then "for #{coupon["frequency_duration"]} billing periods"
        when "forever" then "on every invoice"
        else "once"
        end
      end

      def perform(write:, external_customer_id:, coupon_code:, **)
        write.apply_coupon(external_customer_id:, coupon_code:)
      end

      def applied(applied_coupon, **)
        ToolResult.new(
          text: "Done. Coupon #{applied_coupon["coupon_code"]} is #{applied_coupon["status"]} for customer " \
                "#{applied_coupon["external_customer_id"]}.",
          data: { applied_coupon: }
        )
      end

      def summary(arguments)
        "apply coupon #{arguments[:coupon_code]} to customer #{arguments[:external_customer_id]}"
      end
    end
  end
end
