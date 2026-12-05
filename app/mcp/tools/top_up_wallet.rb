# frozen_string_literal: true

module Tools
  # Previews adding paid or free credits to a customer's wallet. apply_change adds them.
  class TopUpWallet < WriteTool
    CREDITS = { type: "string", pattern: "^[0-9]+(\\.[0-9]+)?$" }.freeze

    writes "Top up wallet", destructive: false
    description <<~TEXT.squish
      Previews adding credits to one active wallet, by its Lago ID (customer_overview shows wallets).
      paid_credits are invoiced to the customer; granted_credits are free. It changes nothing by itself: it
      returns a preview and a confirmation token for apply_change.
    TEXT
    input_schema(
      properties: {
        wallet_id: { type: "string", minLength: 1, description: "The wallet's Lago ID (lago_id)" },
        paid_credits: CREDITS.merge(description: "Credits the customer pays for, for example \"10\" (default 0)"),
        granted_credits: CREDITS.merge(description: "Free credits, for example \"5.5\" (default 0)")
      },
      required: ["wallet_id"]
    )

    class << self
      private

      def snapshot(lago:, wallet_id:, paid_credits: "0", granted_credits: "0", **)
        if [paid_credits, granted_credits].all? { |credits| credits.to_d.zero? }
          raise Refused, "Give paid_credits or granted_credits above 0."
        end

        wallet = lago.wallet(wallet_id)
        if wallet["status"] != "active"
          raise Refused, "Wallet #{wallet["name"]} is #{wallet["status"]}; only active wallets can be topped up."
        end

        { wallet:, transactions: lago.wallet_transaction_count(wallet_id) }
      end

      def state(snapshot)
        { wallet: snapshot[:wallet].slice("status", "rate_amount"), transactions: snapshot[:transactions] }
      end

      def preview(snapshot, paid_credits: "0", granted_credits: "0", **)
        wallet = snapshot[:wallet]
        lines = [
          "Wallet #{wallet["name"] || wallet["lago_id"]} · customer #{wallet["external_customer_id"]} · " \
          "balance #{wallet["credits_balance"]} credits (#{money(wallet["balance_cents"], wallet)})",
          "Change: add #{paid_credits} paid and #{granted_credits} free credits."
        ]
        lines << paid_line(wallet, paid_credits) if paid_credits.to_d.positive?

        ToolResult.new(text: lines.join("\n"), data: { wallet:, paid_credits:, granted_credits: })
      end

      # rate_amount is the price of one credit in the wallet's currency.
      def paid_line(wallet, paid_credits)
        cents = (paid_credits.to_d * wallet["rate_amount"].to_d * 100).round
        "Lago invoices the customer #{money(cents, wallet)} for the paid credits; they are usually added once " \
          "that invoice is paid."
      end

      def money(cents, wallet)
        Formatting.money(cents, wallet["currency"])
      end

      def perform(write:, wallet_id:, paid_credits: "0", granted_credits: "0", **)
        write.top_up_wallet(wallet_id:, paid_credits: positive(paid_credits),
                            granted_credits: positive(granted_credits))
      end

      # Only the kinds of credits being added are sent to Lago.
      def positive(credits)
        credits if credits.to_d.positive?
      end

      def applied(transactions, wallet_id:, **)
        lines = transactions.map do |entry|
          "#{entry["transaction_status"]} #{entry["credit_amount"]} credits (#{entry["status"]})"
        end
        ToolResult.new(text: "Done. Wallet #{wallet_id}: #{lines.join(", ")}.",
                       data: { wallet_transactions: transactions })
      end

      def summary(arguments)
        "top up wallet #{arguments[:wallet_id]} paid #{arguments[:paid_credits] || 0} " \
          "granted #{arguments[:granted_credits] || 0}"
      end
    end
  end
end
