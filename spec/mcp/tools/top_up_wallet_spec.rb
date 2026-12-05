# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::TopUpWallet do
  let(:wallet) do
    { "lago_id" => "w-1", "name" => "Prepaid", "external_customer_id" => "acme", "status" => "active",
      "currency" => "EUR", "rate_amount" => "1.5", "credits_balance" => "20.0", "balance_cents" => 3_000 }
  end

  def preview(**credits)
    call_write_tool(described_class, wallet_id: "w-1", **credits)
  end

  def stub_transaction_count(count)
    stub_lago("wallets/w-1/wallet_transactions", body: { wallet_transactions: [], meta: { total_count: count } })
  end

  before do
    stub_lago("wallets/w-1", body: { wallet: })
    stub_transaction_count(2)
  end

  it "previews paid credits and the invoice they create, without writing" do
    expect(text_of(preview(paid_credits: "10", granted_credits: "5"))).to start_with(<<~TEXT.chomp)
      [TEST] Wallet Prepaid · customer acme · balance 20.0 credits (EUR 30.00)
      Change: add 10 paid and 5 free credits.
      Lago invoices the customer EUR 15.00 for the paid credits; they are usually added once that invoice is paid.
    TEXT
    expect(a_write_request).not_to have_been_made
  end

  it "leaves out the invoice line for free credits only" do
    expect(text_of(preview(granted_credits: "5"))).not_to include("invoices the customer")
  end

  it "needs some credits" do
    expect(text_of(preview(paid_credits: "0"))).to include("Give paid_credits or granted_credits above 0")
  end

  it "refuses a terminated wallet" do
    stub_lago("wallets/w-1", body: { wallet: wallet.merge("status" => "terminated") })

    expect(text_of(preview(granted_credits: "5"))).to include("only active wallets can be topped up")
  end

  it "tops up after confirmation, and refuses the same token once the transaction exists" do
    write = stub_lago_write(:post, "wallet_transactions", body: { wallet_transactions: [
                              { "transaction_status" => "granted", "credit_amount" => "5.0", "status" => "settled" }
                            ] })
    response = preview(granted_credits: "5")

    expect(text_of(apply_preview(response))).to eq("[TEST] Done. Wallet w-1: granted 5.0 credits (settled).")
    stub_transaction_count(3)
    expect(text_of(apply_preview(response))).to include("changed since the preview")
    expect(write.with(body: { wallet_transaction: { wallet_id: "w-1", paid_credits: "0", granted_credits: "5" } }
      .to_json)).to have_been_requested.once
  end

  it "audits the amounts" do
    allow(AuditLog).to receive(:record)

    preview(granted_credits: "5")

    expect(AuditLog).to have_received(:record)
      .with(hash_including(summary: "top up wallet w-1 paid 0 granted 5"), redact: [])
  end
end
