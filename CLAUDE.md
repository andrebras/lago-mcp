# lago-mcp

A read-only MCP (Model Context Protocol) server for the Lago billing API. Rails 8.1, API-only, no database,
Ruby 3.4. Each server talks to one Lago environment and labels every answer with it (for example `[PROD]`).
README.md explains the tools, configuration and security model; CONTRIBUTING.md the pull request rules.

## Rules

- Keep `LagoApi::Client` read-only. Never add a method to it that creates, changes or deletes data.
- The read-only guard spec (`spec/clients/lago_api/client_spec.rb`) lists every public client method and checks
  that each one sends only `GET` requests. Add new read methods to its list; never loosen or skip it.
- Verify every Lago endpoint against https://getlago.com/docs/api-reference before using it. Say in the tool
  description and README when it needs a premium licence or is not in the API.
- Never log free text that may hold personal data: list such arguments in the tool's `redacted_arguments`.
- Never put API keys, tokens or real customer data in code, specs, docs or commits. Specs use made-up values.

## Where things live

- `app/mcp/tools/`: one class per tool, on top of `Tools::BaseTool` (environment label, audit log, Lago errors).
- `app/mcp/mcp_server_factory.rb`: `TOOLS` list and server wiring.
- `app/clients/lago_api/`: GET-only client; read methods in `endpoints/`, one module per API area.
- `app/presenters/`: Lago objects to readable text. `app/services/`: `AuditLog` and helpers.
- `spec/support/`: `stub_lago`, `call_tool`, `text_of` and minimal Lago payloads.

## Adding a tool

1. Create `app/mcp/tools/your_tool.rb` inheriting from `Tools::BaseTool`: `read_only "Title"`, a `description`
   written for the model (what it returns, when to use it) and an `input_schema`.
2. Implement private `self.execute(lago:, **arguments)` returning `ToolResult.new(text:, data:)`.
3. Add it to `McpServerFactory::TOOLS`, to the README tools table, and a line under Unreleased in CHANGELOG.md.
4. Add a spec in `spec/mcp/tools/` that stubs every Lago call with WebMock and covers each branch.
5. If it needs a new Lago call, add a GET method in `app/clients/lago_api/endpoints/` and list it in the guard spec.

## Before committing

- Run `bin/ci` (RuboCop, bundler-audit, Brakeman, RSpec with 95% line / 85% branch coverage). It must pass.
- Fix RuboCop offenses by extracting methods. Do not raise limits or add `rubocop:disable` comments.
- Commits: imperative summary, blank line, why. One change per commit, one concern per pull request.
- No AI attribution anywhere: no `Co-Authored-By` trailer and no "Generated with" line in commits or PRs.

## Open decisions (do not build ahead of them)

- Per-user sign-in (OAuth with Google SSO) is pending a decision. Today HTTP uses one shared bearer token.
- Operations must sign off before any production use or any access for people outside engineering.
- Write tools, if added, stay off by default behind an explicit setting, with a preview-then-confirm flow.
