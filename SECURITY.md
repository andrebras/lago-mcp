# Security policy

lago-mcp gives AI assistants access to billing data, so we take security reports seriously.

## Reporting a vulnerability

Please **do not open a public issue**. Report it privately through
[GitHub private vulnerability reporting](https://github.com/andrebras/lago-mcp/security/advisories/new).

Include what you found, how to reproduce it and its impact. We aim to acknowledge reports within 3 working days
and to agree on a fix and disclosure timeline with you.

## Supported versions

Only the latest version on `main` receives security fixes while the project is pre-1.0.

## Scope

In scope: this server's code, its Docker image and its default configuration. For example, a tool that can change
billing data, a way to read another environment's data, authentication bypass on `/mcp`, or secrets in logs
or responses.

Out of scope: vulnerabilities in Lago itself (report them to [Lago](https://getlago.com)) and in MCP clients.

## Operating it safely

- Use a separate server, and a separate API key, per Lago environment.
- If your Lago plan includes [API key permissions](https://getlago.com/docs/guide/security/api-keys), give the
  key read access only.
- Keep `MCP_HTTP_TOKEN` in a secret manager and rotate it if it leaks.
- Audit logs contain customer identifiers: store them with the same access controls and retention as billing data.
