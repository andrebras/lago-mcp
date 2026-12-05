# lago-mcp

[![CI](https://github.com/andrebras/lago-mcp/actions/workflows/ci.yml/badge.svg)](https://github.com/andrebras/lago-mcp/actions/workflows/ci.yml)
[![CodeQL](https://github.com/andrebras/lago-mcp/actions/workflows/codeql.yml/badge.svg)](https://github.com/andrebras/lago-mcp/actions/workflows/codeql.yml)

A read-only [Model Context Protocol](https://modelcontextprotocol.io) (MCP) server for [Lago](https://getlago.com) billing data.

Ask an AI assistant such as Claude *"what is Acme paying us, and why was their last invoice higher?"* and it answers
from your live Lago account, without anyone writing queries or clicking through the Lago dashboard.

> **Status: early.** Read-only tools only. Use it against a development Lago account first.

## Contents

- [What it can do](#what-it-can-do)
- [Quick start](#quick-start)
- [Configuration](#configuration)
- [Running the HTTP server](#running-the-http-server)
- [Security model](#security-model)
- [Development](#development)
- [Roadmap](#roadmap)
- [Contributing](#contributing)

## What it can do

| Tool | Answers questions like |
|---|---|
| `find_customer` | "Which customer is billing@acme.com?" |
| `customer_overview` | "What is Acme subscribed to, what do they owe, which coupons and credits do they have?" |
| `explain_invoice` | "Why is invoice ACM-202611-001 this amount?" |
| `list_subscriptions` | "Who is on the Pro plan?", "Which subscriptions change plan soon?" |
| `current_usage` | "How much usage has Acme accrued this month?" |
| `plan_catalog` | "What does the `pro_monthly` plan include?" |

Every answer starts with the Lago environment it came from, for example `[PROD]`, and comes back both as text
(for people) and as structured data (for programs). Nothing here can create, change or delete billing data.

## Quick start

Run the server on your machine against a **development** Lago account and connect an MCP client to it.

### 1. Requirements

- Ruby 3.4.13 (see [`.ruby-version`](.ruby-version)); any version manager works
- A Lago API key for a development organization (Lago: **Developers → API keys**)

### 2. Install

```sh
git clone https://github.com/andrebras/lago-mcp.git
cd lago-mcp
bin/setup
```

### 3. Connect a client

**Claude Code**

```sh
claude mcp add lago \
  -e LAGO_API_KEY=your-dev-api-key \
  -e LAGO_ENVIRONMENT=dev \
  -- "$(pwd)/bin/lago-mcp"
```

Then ask Claude: *"Use lago to give me an overview of customer acme."*

**MCP Inspector** (to try the tools by hand)

```sh
LAGO_API_KEY=your-dev-api-key LAGO_ENVIRONMENT=dev npx @modelcontextprotocol/inspector bin/lago-mcp
```

**Claude Desktop** (developers only; see the note below)

Add this to `claude_desktop_config.json` and restart Claude Desktop:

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
> not for production. People outside engineering will connect through the hosted server instead,
> with their own sign-in and no keys on their laptops (see [Roadmap](#roadmap)).

**Troubleshooting:** if the client says the server failed to start, it probably found a different Ruby than your
shell does. Point `command` at your version manager's Ruby, or run `bin/lago-mcp` in a terminal to see the error.

## Configuration

All configuration comes from environment variables.

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `LAGO_API_KEY` | yes | | Lago API key. Use a read-only key if your Lago plan supports API key permissions. |
| `LAGO_ENVIRONMENT` | yes | | Label shown on every answer, for example `dev` or `prod`. |
| `LAGO_API_URL` | no | `https://api.getlago.com/api/v1/` | Use `https://api.eu.getlago.com/api/v1/` for the EU region, or your self-hosted URL. |
| `MCP_HTTP_TOKEN` | for HTTP | | Bearer token for the HTTP transport. Without it, `/mcp` answers `503`. |
| `MCP_ALLOWED_HOSTS` | for HTTP | loopback only | Comma-separated host names the HTTP server answers to, for example `lago-mcp.example.com`. |
| `RAILS_MAX_THREADS` | no | `3` | Puma threads. |
| `PORT` | no | `3000` | HTTP port. |

One running server talks to exactly one Lago environment. Run one server per environment.

## Running the HTTP server

The HTTP transport is for hosted deployments. It is stateless, so you can run any number of processes and replicas.

```sh
LAGO_API_KEY=... LAGO_ENVIRONMENT=dev MCP_HTTP_TOKEN=$(openssl rand -hex 32) bin/rails server
```

| Endpoint | Purpose |
|---|---|
| `POST /mcp` | MCP Streamable HTTP. Requires `Authorization: Bearer $MCP_HTTP_TOKEN`. |
| `GET /up` | Health check for load balancers and Kubernetes probes. |

A production image is defined in the [`Dockerfile`](Dockerfile):

```sh
docker build -t lago-mcp .
docker run -p 3000:3000 -e LAGO_API_KEY=... -e LAGO_ENVIRONMENT=dev -e MCP_HTTP_TOKEN=... \
  -e MCP_ALLOWED_HOSTS=localhost lago-mcp
```

## Security model

- **Read-only by construction.** The Lago client only issues `GET` requests and a test fails if a write method is
  added. A read-only Lago API key adds a second layer where your Lago plan supports it.
- **One environment per server.** Each server holds one API key, and every answer is labelled with its environment.
- **Audit log.** Every tool call writes one JSON log line (`"event":"mcp.tool_call"`) with the caller, tool,
  environment, arguments, outcome and duration. Free-text searches are redacted. Logs go to stderr.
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
app/mcp/                McpServerFactory: wires tools, environment and caller together
app/presenters/         turns Lago objects into readable text
app/services/           AuditLog
app/controllers/        HTTP transport (POST /mcp)
bin/lago-mcp            stdio transport
```

### Adding a tool

1. Create `app/mcp/tools/your_tool.rb`, inheriting from `Tools::BaseTool`. Call `read_only "Title"`, write a
   `description` that tells the model *when* to use the tool, and define `input_schema`.
2. Implement `self.execute(lago:, **arguments)` (private) and return a `ToolResult` with `text` and `data`.
3. Add the tool to `McpServerFactory::TOOLS`.
4. Add a spec in `spec/mcp/tools/` that stubs the Lago calls it makes.

## Roadmap

- **Hosted access for non-developers:** per-user sign-in (OAuth with Google SSO) replacing the shared token, so
  people can add lago-mcp as a custom connector in Claude without installing anything.
- **Tool groups per role:** finance, support and developer tool sets.
- **More read tools:** revenue and receivables reports, customer timeline, comparing plans between environments.
- **Write tools:** only with a preview-then-confirm flow, and only after review.

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Changes are listed in
[CHANGELOG.md](CHANGELOG.md).

## License

No license has been chosen yet, so all rights are reserved for now.
