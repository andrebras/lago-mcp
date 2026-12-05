# lago-mcp

[![CI](https://github.com/andrebras/lago-mcp/actions/workflows/ci.yml/badge.svg)](https://github.com/andrebras/lago-mcp/actions/workflows/ci.yml)
[![CodeQL](https://github.com/andrebras/lago-mcp/actions/workflows/codeql.yml/badge.svg)](https://github.com/andrebras/lago-mcp/actions/workflows/codeql.yml)

A read-only [Model Context Protocol](https://modelcontextprotocol.io) (MCP) server for [Lago](https://getlago.com) billing data.

Ask an AI assistant such as Claude *"what is Acme paying us, and why was their last invoice higher?"* and it answers
from your live Lago account, without anyone writing queries or clicking through the Lago dashboard.

> **Status: early.** Read-only tools; write tools exist but are off by default. Use it against a development
> Lago account first.

## Contents

- [What it can do](#what-it-can-do)
- [Quick start](#quick-start)
- [Configuration](#configuration)
- [Running the HTTP server](#running-the-http-server)
- [Write tools](#write-tools)
- [Security model](#security-model)
- [Development](#development)
- [Roadmap](#roadmap)
- [Contributing](#contributing)

## What it can do

| Tool | Answers questions like |
|---|---|
| `find_customer` | "Which customer is billing@acme.com?", "Which customer has Lago ID 1a90…?" (checks the first 1,000 customers) |
| `customer_overview` | "What is Acme subscribed to, what have they used this month, what do they owe, which coupons and credits do they have?" |
| `customer_timeline` | "What happened to Acme in the last month, and in what order?" (activity logs need a Lago premium licence) |
| `explain_invoice` | "Why is invoice ACM-202611-001 this amount?", "Was a credit note issued against it?" |
| `list_subscriptions` | "Who is on the Pro plan?", "Which subscriptions change plan soon?" |
| `get_subscription` | "When does subscription acme-pro renew, and is a plan change pending?" |
| `current_usage` | "How much usage has Acme accrued this month?" |
| `upcoming_invoice` | "Roughly what will Acme's next invoice be?" (an estimate before tax, coupons and credits) |
| `plan_catalog` | "What does the `pro_monthly` plan include?" |
| `billing_health` | "Is anything wrong with billing right now?" (overdue invoices, failed payments, stale drafts, failed invoices) |
| `diff_environments` | "Which plans or prices differ between DEV and PROD?" Only offered when a comparison environment is configured. Reads up to 100 objects of each kind per side and does not compare plan fixed charges, which Lago's plan list leaves out. |
| `revenue_report` | "How did MRR and gross revenue move over the last 12 months?" (Lago analytics, refreshed daily; MRR and invoiced usage need a Lago premium licence) |
| `receivables` | "How much is overdue, and how much of last month's invoicing have we collected?" (Lago analytics, refreshed daily; collection needs a Lago premium licence) |
| `credits_and_liabilities` | "How much prepaid credit, credit note credit and coupon value do we owe customers?" (totals per currency; each list reads at most 500 records and says when it stops) |
| `period_close` | "What did we invoice in November, with taxes per rate and credit notes, to reconcile with the books?" (finalized invoices only; reads at most 1,000 invoices and says when it stops) |
| `metric_catalog` | "What does the `api_calls` metric count, and which property does it sum?" (aggregation, filters, rounding, recurring; up to 100 metrics) |
| `webhook_status` | "Where does Lago send webhooks, and which events does each endpoint get?" (URLs shown as scheme and host only; Lago has no API for delivery attempts) |
| `invoice_links` | "Send me the PDF of this invoice." (PDF, e-invoicing XML and Lago app links by Lago invoice ID; no customer portal or payment link, because Lago needs write access for those) |
| `trace_event` | "Did my usage event tx-123 arrive, and is it being billed?" (best effort: usage is a total per metric, so it cannot prove one event was counted) |
| `preview_plan_change` | "What would moving Acme to the Enterprise plan cost this period?" (an estimate from the plans' fixed fees, prorated by day for upgrades; no usage, taxes, coupons or credits) |

Every answer starts with the Lago environment it came from, for example `[PROD]`, and comes back both as text
(for people) and as structured data (for programs). Nothing here can create, change or delete billing data.

`find_customer` (name or email searches) and `list_subscriptions` return one page at a time. When there may be
more, the structured data has a `next_cursor` and the text ends with a "More results" line. Pass that cursor back
with the same filters to get the next page. A cursor is an opaque string; changing the filters makes it invalid.

### Resources

MCP resources are read-only documents a client can attach to a conversation as context, instead of the model
calling a tool. Each one serves what a tool returns, labelled with the environment, as text and as JSON. A
resource is offered only when the server offers its tool (see [Tool groups](#tool-groups)).

| Resource | Serves |
|---|---|
| `lago://customer/{external_id}` | The `customer_overview` snapshot of one customer. Percent-encode the external ID. |
| `lago://catalog` | The `plan_catalog` pricing catalog. |

### Prompts

MCP prompts are ready-made requests you pick in your client, often as a slash command. A prompt does not read
Lago itself: it tells the model which tools to call and how to present the answer. A prompt is offered only when
the server offers every tool it always uses (see [Tool groups](#tool-groups)).

| Prompt | Arguments | What it does |
|---|---|---|
| `explain_charge` | `customer`, optional `invoice` (number or amount) | Finds the invoice and explains each part of the charge with `explain_invoice`. |
| `preflight_plan_change` | `customer`, `target_plan` | Compares the current and target plans and the upcoming invoice, and lists risks, without changing anything. Uses `preview_plan_change` when that tool is offered. |
| `weekly_billing_health` | none | A weekly report from `billing_health` and `receivables`. |

### Example output

Asked for an overview of the customer `acme`, the `customer_overview` tool answers with text like this
(made-up data, from a server started with `LAGO_ENVIRONMENT=dev`):

```text
[DEV] Customer: Acme Inc (external_id: acme)
Email: billing@acme.test · Currency: EUR · Customer since: 2025-03-01

Subscriptions (active and pending):
- pro_monthly · active · billed calendar · started 2025-03-01 (external_id: acme-pro)

Current usage this billing period (before tax):
- acme-pro: EUR 25.00 (2026-12-01 to 2026-12-31)

Active wallets:
- Prepaid: EUR 50.00 (50.0 credits)

Active coupons: none

Unpaid balance: EUR 123.00 across 1 invoice(s) (latest finalized invoices)

Recent invoices:
- ACM-202611-001 · 2026-11-01 · EUR 123.00 · finalized / payment pending
```

The AI assistant reads this and answers your question in its own words.

## Quick start

Run the server on your machine against a **development** Lago account and connect an MCP client to it.
Locally the server uses **stdio**: the client starts `bin/lago-mcp` itself and talks to it through standard
input and output, so there is no port or network involved.

### 1. Requirements

- Ruby 3.4.13 (see [`.ruby-version`](.ruby-version)); any version manager works
- A Lago API key for a development organization (Lago: **Developers → API keys**)
- Node.js, only for the MCP Inspector option below (it runs through `npx`)
- Docker, only for the container image in [Running the HTTP server](#running-the-http-server)

### 2. Install

```sh
git clone https://github.com/andrebras/lago-mcp.git
cd lago-mcp
bin/setup
```

### 3. Connect a client

**Claude Code**

Run this from the `lago-mcp` folder you just cloned. `$(pwd)` turns into that folder's absolute path, which is
how Claude Code finds the server later from any folder.

```sh
claude mcp add lago \
  -e LAGO_API_KEY=your-dev-api-key \
  -e LAGO_ENVIRONMENT=dev \
  -- "$(pwd)/bin/lago-mcp"
```

Then ask Claude: *"Use lago to give me an overview of customer acme."*

**MCP Inspector** (to try the tools by hand)

The [MCP Inspector](https://modelcontextprotocol.io/docs/tools/inspector) is a small web app from the MCP
project that lists a server's tools and lets you call them from a form. Run this from the `lago-mcp` folder:

```sh
LAGO_API_KEY=your-dev-api-key LAGO_ENVIRONMENT=dev npx @modelcontextprotocol/inspector bin/lago-mcp
```

**Claude Desktop** (developers only; see the note below)

Add this to `claude_desktop_config.json` and restart Claude Desktop. The file is at:

- macOS: `~/Library/Application Support/Claude/claude_desktop_config.json`
- Windows: `%APPDATA%\Claude\claude_desktop_config.json`
- Linux: `~/.config/Claude/claude_desktop_config.json`

You can also open it from Claude Desktop under **Settings → Developer → Edit Config**
(see the [MCP guide for local servers](https://modelcontextprotocol.io/quickstart/user)).

```json
{
  "mcpServers": {
    "lago": {
      "command": "/absolute/path/to/lago-mcp/bin/lago-mcp",
      "env": { "LAGO_API_KEY": "your-dev-api-key", "LAGO_ENVIRONMENT": "dev" }
    }
  }
}
```

> Local setups keep the API key in a config file on your machine. That is fine for a development key and
> not for production. A planned hosted mode will let people sign in with their own account instead, with
> no keys on their machines (see [Roadmap](#roadmap)).

**Troubleshooting:** if the client says the server failed to start, first run `bin/lago-mcp` in a terminal to see
the error. If it works there but not from the client, the client is probably using a different Ruby.
Desktop apps such as Claude Desktop are not started from your shell, so they do not load your shell's `PATH`
(the list of folders searched for programs). A Ruby installed with a version manager such as rbenv, asdf or mise
is then not found, and the system Ruby is used instead. To fix it:

1. In a terminal, inside the `lago-mcp` folder, run `which ruby`. It prints an absolute path, for example
   `/Users/you/.rbenv/versions/3.4.13/bin/ruby`.
2. Use that path as `command` and pass the script as an argument:

   ```json
   "command": "/Users/you/.rbenv/versions/3.4.13/bin/ruby",
   "args": ["/absolute/path/to/lago-mcp/bin/lago-mcp"],
   ```

Another option is a small wrapper script that loads your shell setup first, for example a file containing
`#!/bin/zsh -l` and `exec /absolute/path/to/lago-mcp/bin/lago-mcp`, made executable with `chmod +x` and used
as `command`.

## Configuration

All configuration comes from environment variables.

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `LAGO_API_KEY` | yes | | Lago API key. If your Lago plan includes [API key permissions](https://getlago.com/docs/guide/security/api-keys), give the key read access only. |
| `LAGO_ENVIRONMENT` | yes | | Label shown on every answer, for example `dev` or `prod`. |
| `LAGO_API_URL` | no | `https://api.getlago.com/api/v1/` | Use `https://api.eu.getlago.com/api/v1/` for the EU region, or your self-hosted URL. |
| `LAGO_COMPARE_API_KEY` | no | | API key of a second, comparison Lago environment. Setting it adds the `diff_environments` tool; without it the tool is not offered at all. Give this key read access only where your Lago plan allows. |
| `LAGO_COMPARE_ENVIRONMENT` | with `LAGO_COMPARE_API_KEY` | | Label of the comparison environment, for example `prod`. Must differ from `LAGO_ENVIRONMENT`. |
| `LAGO_COMPARE_API_URL` | no | `LAGO_API_URL` | API URL of the comparison environment, when it lives in another region or on another host. |
| `LAGO_MCP_TOOL_GROUPS` | no | `all` | Comma-separated tool groups to offer: `support`, `finance`, `developer`, `all` (see [Tool groups](#tool-groups)). An unknown group stops the server at startup. |
| `MCP_HTTP_TOKEN` | for HTTP | | Bearer token for the HTTP transport: a shared secret that clients send in the `Authorization` header. Without it, `/mcp` answers `503`. |
| `MCP_ALLOWED_HOSTS` | for HTTP | loopback only | Comma-separated host names the HTTP server answers to, for example `lago-mcp.example.com`. |
| `LAGO_MCP_WRITE` | no | `false` | `true` turns on the [write tools](#write-tools). Any other value keeps them off. |
| `LAGO_MCP_WRITE_SECRET` | in write mode | | Secret that signs confirmation tokens, at least 32 characters (for example `openssl rand -hex 32`). The server refuses to start in write mode without it. Use the same value on every replica. |
| `RAILS_MAX_THREADS` | no | `3` | Puma threads. |
| `PORT` | no | `3000` | HTTP port. |

One running server talks to one Lago environment. Run one server per environment. The only exception is the
optional comparison environment, which only `diff_environments` reads, to compare the pricing catalogs.

### Tool groups

A tool group is the set of read-only tools one kind of user needs. A server offers the tools of every group in
`LAGO_MCP_TOOL_GROUPS`; the mapping lives in one place, [`app/mcp/tool_groups.rb`](app/mcp/tool_groups.rb).

| Group | Tools |
|---|---|
| `support` | `find_customer`, `customer_overview`, `customer_timeline`, `explain_invoice`, `list_subscriptions`, `get_subscription`, `current_usage`, `upcoming_invoice`, `plan_catalog`, `invoice_links` |
| `finance` | `find_customer`, `customer_overview`, `explain_invoice`, `revenue_report`, `receivables`, `credits_and_liabilities`, `period_close`, `billing_health`, `plan_catalog` |
| `developer`, `all` | Every read-only tool, including `diff_environments` when it is configured. |

A group may also name a tool that is not registered yet; it appears in its groups once it exists.
Among the tools, groups only narrow the read-only ones: write tools are not part of any group, and only write mode
(`LAGO_MCP_WRITE`) decides whether they are offered. Groups narrow the prompts and resources too: a prompt is
offered only when every tool it always uses is offered (for example `support` has no `weekly_billing_health`), and
a resource only when the tool it serves is offered. The groups apply to the whole server for now (stdio and the
shared HTTP token); per-user sign-in will pass each person's groups.

## Running the HTTP server

The HTTP transport is for hosted deployments. It is stateless: the server keeps nothing between requests, so you
can run any number of processes and replicas.

```sh
LAGO_API_KEY=... LAGO_ENVIRONMENT=dev MCP_HTTP_TOKEN=$(openssl rand -hex 32) bin/rails server
```

| Endpoint | Purpose |
|---|---|
| `POST /mcp` | MCP Streamable HTTP (the MCP transport where each message is a plain HTTP request). Requires `Authorization: Bearer $MCP_HTTP_TOKEN`. |
| `GET /up` | Health check for load balancers and Kubernetes probes. |

A production image is defined in the [`Dockerfile`](Dockerfile):

```sh
docker build -t lago-mcp .
docker run -p 3000:3000 -e LAGO_API_KEY=... -e LAGO_ENVIRONMENT=dev -e MCP_HTTP_TOKEN=... \
  -e MCP_ALLOWED_HOSTS=localhost lago-mcp
```

## Write tools

> [!WARNING]
> **Write tools change real billing data: subscriptions, invoices, credits.** They are **off by default** and
> should stay off unless you need them.
>
> - Turning them on against a **production** Lago account needs review and approval first, from your
>   Operations team or whoever owns billing. Do not switch them on for a production server on your own.
> - The server can only do what its Lago API key allows. In write mode the key needs write permissions; where
>   your Lago plan supports [API key permissions](https://getlago.com/docs/guide/security/api-keys), grant only
>   the ones the write tools need, and keep a separate read-only key for read-only servers.
> - Every preview and every applied change is written to the audit log.

Set `LAGO_MCP_WRITE=true` and `LAGO_MCP_WRITE_SECRET` to turn them on. The server title then reads
"Lago (write mode)" and its instructions start with the environment, for example `[PROD] write mode`.

| Write tool | Previews | Lago endpoint used by `apply_change` |
|---|---|---|
| `change_subscription` | Moving a subscription to another plan (upgrade now or downgrade at period end), or terminating it. Prorated and final invoice amounts are not previewed. | `POST /subscriptions`, `DELETE /subscriptions/{external_id}` |
| `issue_credit_note` | A credit note on chosen invoice fees, with tax and total from Lago's credit note estimate, split into credit and refund. Needs Lago's premium credit notes. | `POST /credit_notes` (preview: `POST /credit_notes/estimate`, which stores nothing) |
| `void_invoice` | Voiding a finalized, unpaid invoice, without a credit note. | `POST /invoices/{lago_id}/void` |
| `retry_invoice_payment` | Asking the payment provider to collect a finalized, unpaid invoice again. | `POST /invoices/{lago_id}/retry_payment` |
| `apply_coupon` | Applying an existing, active coupon to a customer, with the coupon's own amount and duration. | `POST /applied_coupons` |
| `top_up_wallet` | Adding paid credits (invoiced to the customer) or free credits to an active wallet. | `POST /wallet_transactions` |

Every change takes two steps, so nothing changes before a person has seen exactly what will happen:

1. **Preview.** Calling a write tool only reads from Lago: `GET` requests, plus Lago estimate endpoints that
   take a `POST` but store nothing (today only `POST /credit_notes/estimate`). It describes what would change and
   returns a *confirmation token*.
2. **Apply.** The `apply_change` tool takes that token and makes the change. The AI assistant is told to show
   the preview to the person it works with and to call `apply_change` only after they explicitly confirm.

The confirmation token is signed with `LAGO_MCP_WRITE_SECRET` and expires after 10 minutes. It holds the tool,
its exact arguments, the Lago environment, the caller and a fingerprint of the Lago objects at preview time.
`apply_change` refuses a token that was changed, has expired, comes from another environment or caller, or
whose objects changed in Lago since the preview.

One tool in write mode works differently. **`customer_portal_link`** returns the link to a customer's Lago
customer portal. It changes nothing in Lago, so it has no preview and no confirmation token, but the link is
sensitive: whoever holds it can update the customer's details and top up their wallets without signing in.
That is why it is offered only in write mode, is marked as not read-only and destructive (so MCP clients that
ask before such tools will ask), and needs an API key with write permission on customers. Every call is
written to the audit log with the customer ID; the link itself is never logged. Share a portal link only with
the customer it belongs to. Lago says the link expires after 12 hours.

Limits to know about:

- **The token proves a preview happened, not that a person approved it.** The approval step happens in the MCP
  client. Use clients that ask before calling tools that are not read-only.
- **Caller binding is coarse for now.** Every HTTP caller shares one identity (`http-token`) until per-user
  sign-in arrives, so a token works for any caller of the same server.
- **Applying twice is blocked on a best-effort basis.** The server keeps no state, and Lago's API has no
  idempotency key on these endpoints. Two checks stand in: the Lago objects must still match the preview,
  which stops most repeats because the first apply changes them; and each server process remembers the tokens
  it applied. Another replica does not share that memory, so a change that leaves the previewed objects as they
  were could, in theory, be applied twice through two replicas within the 10 minutes.
- **A timeout means "unknown", not "failed".** Writes are never retried. If Lago does not answer, check in Lago
  before trying again.

## Security model

- **Read-only by default.** The Lago client used by read tools only issues `GET` requests and a test fails if a
  write method is added. Writes go through a separate client that exists only in write mode, and its spec lists
  every allowed write endpoint. A read-only Lago API key adds a second layer where your Lago plan supports it.
- **One environment per server.** Each server holds one API key, and every answer is labelled with its environment.
  If you configure a comparison environment (`LAGO_COMPARE_*`), the server holds a second key, for example a
  production key on a server labelled `dev`. Only `diff_environments` uses it, and its answers name both
  environments. Make that key read-only where your Lago plan allows, and configure it only where you would
  trust the server with both environments.
- **Audit log.** Every tool call writes one JSON log line (`"event":"mcp.tool_call"`) with the caller, tool,
  environment, arguments, outcome and duration. Every resource read writes the same line with
  `"event":"mcp.resource_read"` and the resource name. Free-text searches are redacted. Logs go to stderr.
- **No secrets in answers or errors.** Error messages never include the API key or raw Lago responses.
- **HTTP is off by default.** It needs `MCP_HTTP_TOKEN`, and the MCP SDK rejects unexpected `Host`/`Origin` headers.

Billing data includes customer names, emails and invoices. Treat the logs and any connected AI client accordingly.
To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Development

```sh
bin/setup   # install dependencies
bin/ci      # everything CI runs: RuboCop, bundler-audit, Brakeman, RSpec
bin/rspec   # tests only
```

Tests never call Lago: HTTP is stubbed at the boundary with [WebMock](https://github.com/bblimke/webmock), and
`spec/support/lago_payloads.rb` holds minimal Lago objects.

### Project layout

```
app/clients/lago_api/   read-only Lago REST client and its errors
app/mcp/tools/          one class per MCP tool, on top of Tools::BaseTool
app/mcp/resources/      MCP resources, each serving a tool's answer (Resources::Reading)
app/mcp/prompts/        MCP prompts, on top of Prompts::BasePrompt
app/mcp/                McpServerFactory: wires tools, resources, prompts, environment and caller together
app/presenters/         turns Lago objects into readable text
app/services/           AuditLog
app/controllers/        HTTP transport (POST /mcp)
bin/lago-mcp            stdio transport
```

### Adding a tool

1. Create `app/mcp/tools/your_tool.rb`, inheriting from `Tools::BaseTool`. Call `read_only "Title"`, write a
   `description` that tells the model *when* to use the tool, and define `input_schema`.
2. Implement `self.execute(lago:, **arguments)` (private) and return a `ToolResult` with `text` and `data`.
3. Add the tool to `McpServerFactory::TOOLS`, and its name to the `support` or `finance` group in
   `ToolGroups` if those users need it (`developer` and `all` get every tool).
4. Add a spec in `spec/mcp/tools/` that stubs the Lago calls it makes.

If the tool needs a Lago call the client does not have yet, add a method to the matching module in
`app/clients/lago_api/endpoints/` (one module per area of the API). It must call the client's private `get`, and it
must be added to the list in the read-only guard spec (`spec/clients/lago_api/client_spec.rb`), which fails on any
public client method it does not list and checks that each one sends only `GET` requests.

A tool that changes data inherits from `Tools::WriteTool` instead and calls `writes "Title", destructive:`.
`app/mcp/tools/write_tool.rb` lists what it implements: a read-only snapshot and preview, and the write itself,
which goes through a new public method on `LagoApi::WriteClient` (add it to that client's spec list). Add the
tool to `McpServerFactory::WRITE_TOOLS`, and assert in its spec that the preview makes no write request.

## Roadmap

- **Hosted mode with per-user sign-in:** OAuth (the standard sign-in protocol MCP clients use) replacing the shared
  token, so people can add lago-mcp as a custom connector in Claude without installing anything.
- **More read tools:** revenue and receivables reports.
- **Write tools:** the preview-then-confirm framework is in place (off by default, see [Write tools](#write-tools)).

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Changes are listed in
[CHANGELOG.md](CHANGELOG.md).

## License

Released under the [MIT License](LICENSE).
