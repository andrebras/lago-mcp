# Contributing to lago-mcp

Thanks for helping. This guide covers how to propose a change and what a pull request needs to be merged.

## Before you start

- **Bugs:** open an issue with the steps to reproduce, what you expected and what happened.
  Never paste API keys, customer data or real invoices; use made-up values.
- **New tools or larger changes:** open an issue first to agree on the scope. A tool should answer a question
  people actually ask, and it must stay read-only (see [Security model](README.md#security-model)).
- **Security issues:** do not open a public issue. Follow [SECURITY.md](SECURITY.md).

## Development setup

```sh
bin/setup
bin/ci
```

`bin/ci` runs the same checks as GitHub Actions: RuboCop, bundler-audit, Brakeman and RSpec.

## Pull requests

1. Branch from `main`.
2. Keep each pull request to one change. Small pull requests get reviewed faster.
3. Add or update specs. Tests must not call Lago: stub HTTP with WebMock (see `spec/support/`).
4. Run `bin/ci` and make sure it passes.
5. Add a line under **Unreleased** in [CHANGELOG.md](CHANGELOG.md) if users will notice the change.
6. Fill in the pull request template.

## Conventions

- Style follows the community [Ruby](https://rubystyle.guide), [Rails](https://rails.rubystyle.guide) and
  [RSpec](https://rspec.rubystyle.guide) style guides, enforced by RuboCop. Deviations are listed, with reasons,
  in [`.rubocop.yml`](.rubocop.yml).
- Commit messages: a short summary line in the imperative ("Add plan_catalog tool"), a blank line, then why.
- Tool descriptions are prompts: write them for the model, saying what the tool returns and when to use it.
- Never log free text that may hold personal data; list such arguments in `redacted_arguments`.
