# frozen_string_literal: true

module Tools
  # The pricing catalog: plans with their charges, add-ons and coupons.
  class PlanCatalog < BaseTool
    read_only "Plan catalog"
    description <<~TEXT.squish
      The pricing catalog of this Lago environment: plans (interval, base price, usage charges),
      add-ons and coupons. Use it to look up what a plan code means.
    TEXT
    input_schema(properties: {})

    class << self
      private

      def execute(lago:)
        catalog = { plans: lago.plans, add_ons: lago.add_ons, coupons: lago.coupons }

        ToolResult.new(text: render(catalog), data: catalog)
      end

      def render(catalog)
        [
          section("Plans", catalog[:plans]) { |plan| plan_line(plan) },
          section("Add-ons", catalog[:add_ons]) { |add_on| add_on_line(add_on) },
          section("Coupons", catalog[:coupons]) { |coupon| coupon_line(coupon) }
        ].join("\n\n")
      end

      def add_on_line(add_on)
        "#{add_on['name']} (#{add_on['code']}): #{Formatting.money(add_on['amount_cents'], add_on['amount_currency'])}"
      end

      def plan_line(plan)
        charges = Array(plan["charges"]).map do |charge|
          "#{charge['billable_metric_code']} (#{charge['charge_model']})"
        end
        price = Formatting.money(plan["amount_cents"], plan["amount_currency"])
        line = "#{plan['name']} (#{plan['code']}): #{price} per #{plan['interval']}"
        charges.empty? ? line : "#{line}; usage charges: #{charges.join(', ')}"
      end

      def coupon_line(coupon)
        value = if coupon["coupon_type"] == "percentage"
                  "#{coupon['percentage_rate']}%"
                else
                  Formatting.money(coupon["amount_cents"], coupon["amount_currency"])
                end
        "#{coupon['name']} (#{coupon['code']}): #{value}, #{coupon['frequency'] || 'once'}"
      end

      def section(title, records)
        return "#{title}: none" if records.empty?

        "#{title}:\n#{records.map { |record| "- #{yield(record)}" }.join("\n")}"
      end
    end
  end
end
