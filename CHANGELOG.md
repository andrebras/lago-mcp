# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Read-only MCP tools: `find_customer`, `customer_overview`, `explain_invoice`, `list_subscriptions`,
  `current_usage` and `plan_catalog`.
- `get_subscription` tool: one subscription in full, with its plan, dates, trial, pending plan change and current
  billing period.
- `upcoming_invoice` tool: an estimate of the next invoice per active subscription, from the plan fee and
  current or projected usage. It is built from read-only calls, not from Lago's invoice preview.
- `customer_overview` shows the usage accrued so far in the current period for each active subscription (up to 5),
  and says "usage unavailable" for a subscription whose usage Lago could not return.
- `explain_invoice` groups fees by kind (subscription fees, usage charges, add-ons and so on) and lists the
  credit notes issued against the invoice.
- `find_customer` also finds a customer by Lago ID, among the first 1,000 customers (Lago has no direct lookup).
- `revenue_report` tool: MRR, gross revenue and invoiced usage per month and currency, from Lago's analytics
  (refreshed once a day). MRR and invoiced usage need a Lago premium licence; the report says when they are missing.
- `receivables` tool: overdue balance per month of due date, and invoice collection by payment status per month,
  from Lago's analytics (refreshed once a day). Invoice collection needs a Lago premium licence.
- `credits_and_liabilities` tool: money owed to customers, per currency: active wallet balances, credit notes
  issued in a period and active coupons. Each list is read up to 500 records, and the answer says when it is capped.
- `period_close` tool: one month's finalized invoices and credit notes, with totals and taxes per rate per currency,
  for reconciliation with the accounting system. It reads at most 1,000 invoices and says when it is capped.
- Write mode, off by default (`LAGO_MCP_WRITE=true` with `LAGO_MCP_WRITE_SECRET`): a separate Lago write client,
  a base class for write tools that only preview, and `apply_change`, which makes a previewed change from a
  signed, expiring confirmation token. Previews and applied changes are audited.
- `change_subscription` write tool: previews a plan change (upgrade or downgrade, as Lago will treat it) or a
  termination of one subscription.
- `issue_credit_note`, `void_invoice` and `retry_invoice_payment` write tools. The credit note preview uses
  Lago's credit note estimate, which stores nothing.
- `apply_coupon` and `top_up_wallet` write tools.
- `metric_catalog` tool: billable metric definitions (aggregation type, event property, filters, rounding, expression
  and whether units carry over to the next period), up to 100 metrics.
- `webhook_status` tool: the configured webhook endpoints (URL scheme and host only, signature
  algorithm, event types). Lago has no API for delivery attempts, and the answer says so.
- `invoice_links` tool: an invoice's PDF, e-invoicing XML and Lago app links. It leaves out the customer portal link
  (the portal lets its holder change customer details and top up wallets), the payment link and PDF generation, which
  all need write access in Lago.
- `trace_event` tool: traces a usage event by transaction ID: whether Lago received it, which billable metric it
  matches, and whether the subscription's current usage shows units for that metric (best effort).
- `preview_plan_change` tool: an estimate of what switching a subscription to another plan would cost in the current
  period, from the plans' fixed fees and Lago's upgrade and downgrade rules. It is built from read-only calls, not
  from Lago's invoice preview.
- `customer_portal_link` tool, write mode only: a customer's Lago portal link, marked as sensitive. Whoever holds
  the link can update the customer's details and top up wallets, so it is not offered in read-only mode, and
  each issuance is audited without the link.
- Tool groups also narrow the MCP prompts and resources: each is offered only when the tools it uses are offered.
- Read-only Lago API client with timeouts, retries and readable errors.
- stdio transport (`bin/lago-mcp`) and stateless Streamable HTTP transport (`POST /mcp`) behind a bearer token.
- Environment label on every answer, and a JSON audit log line per tool call.
- `diff_environments` tool: compares plans, billable metrics, add-ons, coupons and taxes with a second,
  comparison Lago environment (`LAGO_COMPARE_API_KEY`, `LAGO_COMPARE_ENVIRONMENT`, `LAGO_COMPARE_API_URL`).
  Offered only when that environment is configured.
- MIT License.
- `customer_timeline` tool: a customer's invoices, subscription changes and Lago activity logs in time order.
- `billing_health` tool: overdue invoices, failed payments, stale drafts and failed invoices, with alerts for automation.
- MCP resources `lago://customer/{external_id}` (the `customer_overview` snapshot) and `lago://catalog` (the
  `plan_catalog`), labelled with the environment and audit-logged as `mcp.resource_read`.
- MCP prompts `explain_charge`, `preflight_plan_change` and `weekly_billing_health`: ready-made requests that
  tell the model which read-only tools to call and how to present the answer.
- `find_customer` and `list_subscriptions` take an optional `cursor` and return `next_cursor`, so programs can page
  through results.
- Tool groups by role (`support`, `finance`, `developer`, `all`), chosen with `LAGO_MCP_TOOL_GROUPS` (default `all`).
  An unknown group stops the server at startup. Write tools are not governed by groups.
- CI: RSpec with coverage, RuboCop, Brakeman, bundler-audit, gitleaks, CodeQL and a Docker build.
