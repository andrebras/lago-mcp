# lago-mcp

An MCP (Model Context Protocol) server for the Lago billing API. Rails 8.1, API-only, no database, Ruby 3.4.
Each server talks to one Lago environment and labels every answer with it (for example `[PROD]`). It is
read-only by default; an opt-in write mode adds tools that change billing data, always behind a preview and a
person's confirmation. README.md explains the tools, configuration and security model; CONTRIBUTING.md the pull
request rules.

## Rules

- Keep `LagoApi::Client` read-only. Never add a method to it that creates, changes or deletes data.
- The read-only guard spec (`spec/clients/lago_api/client_spec.rb`) lists every public client method and checks
  that each one sends only `GET` requests. Add new read methods to its list; never loosen or skip it.
- Writes go only through `LagoApi::WriteClient`, and previews only through `LagoApi::EstimateClient` (POST
  endpoints that store nothing). Their specs list every public method; a new one needs a reviewed Lago endpoint.
- Write mode stays off unless `LAGO_MCP_WRITE=true` (with `LAGO_MCP_WRITE_SECRET`, at least 32 characters, to
  sign confirmation tokens). Write tools are offered only in write mode, and tool groups never decide that.
- Verify every Lago endpoint against https://getlago.com/docs/api-reference before using it. Say in the tool
  description and README when it needs a premium licence or is not in the API.
- Never log free text that may hold personal data: list such arguments in the tool's `redacted_arguments`.
- Never put API keys, tokens or real customer data in code, specs, docs or commits. Specs use made-up values.

## Where things live

- `app/mcp/tools/`: one class per tool, on top of `Tools::BaseTool` (environment label, audit log, Lago errors
  and `Tools::Refused`). Write tools inherit from `Tools::WriteTool`; `Tools::ApplyChange` makes a previewed
  change from its confirmation token. `Tools::Pagination` gives list tools opaque `cursor`/`next_cursor` paging.
- `app/mcp/mcp_server_factory.rb`: the tool lists (`TOOLS`, `WRITE_TOOLS`, and `WRITE_MODE_TOOLS` for
  `customer_portal_link`, which hands out a sensitive link without a preview), `RESOURCES`, `PROMPTS`, and
  `build`, which wires them to one environment and caller (`McpServerFactory::Settings`).
- `app/mcp/tool_groups.rb`: tool groups by role (`support`, `finance`, `developer`, `all`; `LAGO_MCP_TOOL_GROUPS`).
  Groups narrow the read-only tools, and prompts and resources to those whose tools (`tools_used`) are offered.
- `app/mcp/resources/`: MCP resources (`lago://catalog`, `lago://customer/{external_id}`), each serving one
  tool's answer through `Resources::Reading`.
- `app/mcp/prompts/`: MCP prompts on top of `Prompts::BasePrompt`; they only tell the model which tools to call.
- `app/clients/lago_api/`: GET-only client, with read methods in `endpoints/`, one module per API area; plus
  `WriteClient` and `EstimateClient`, built only in write mode.
- `app/services/`: `AuditLog`, `WriteMode`, `ConfirmationToken`, `ReplayGuard` and other helpers.
- `app/presenters/`: Lago objects to readable text.
- `spec/support/`: `stub_lago`, `call_tool`, `text_of`, minimal Lago payloads and write mode helpers.

## Adding a tool

1. Create `app/mcp/tools/your_tool.rb` inheriting from `Tools::BaseTool`: `read_only "Title"`, a `description`
   written for the model (what it returns, when to use it) and an `input_schema`.
2. Implement private `self.execute(lago:, **arguments)` returning `ToolResult.new(text:, data:)`.
3. Add it to `McpServerFactory::TOOLS`, to the README tools table, and a line under Unreleased in CHANGELOG.md.
   Add its name to the groups in `app/mcp/tool_groups.rb` that need it (`developer` and `all` get every tool).
4. Add a spec in `spec/mcp/tools/` that stubs every Lago call with WebMock and covers each branch.
5. If it needs a new Lago call, add a GET method in `app/clients/lago_api/endpoints/` and list it in the guard spec.

A write tool instead inherits from `Tools::WriteTool` (`writes "Title", destructive:`; `snapshot`, `preview`,
`perform`, `applied`, `summary`), goes in `WRITE_TOOLS`, and adds its Lago write call to `WriteClient` and its spec.

## Before committing

- Run `bin/ci` (RuboCop, bundler-audit, Brakeman, RSpec with 95% line / 85% branch coverage). It must pass.
- Fix RuboCop offenses by extracting methods or small objects. Do not raise limits or add `rubocop:disable`.
- Commits: imperative summary, blank line, why. One change per commit, one concern per pull request.
- No AI attribution anywhere: no `Co-Authored-By` trailer and no "Generated with" line in commits or PRs.

## Open decisions (do not build ahead of them)

- Per-user sign-in (OAuth with Google SSO) is pending a decision. Today HTTP uses one shared bearer token, and
  tool groups apply to the whole server.
- Operations must sign off before any production use or any access for people outside engineering. Turning
  write mode on against a production Lago account needs review and approval first (README, "Write tools").
