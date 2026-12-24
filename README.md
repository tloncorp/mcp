# Urbit MCP

## A fork of [gwbtc/urbit-mcp](https://github.com/gwbtc/urbit-mcp) by [Groundwire](https://groundwire.io/)

A general-purpose Model Context Protocol interface for Urbit.

The `%mcp` desk ships as a single integrated control plane with three pieces:

1. **Native MCP server** at `/mcp` — runs Hoon-defined tools, prompts and
   resources directly on your ship.
2. **MCP proxy** at `/apps/mcp/mcp` — aggregates the MCP, OpenAPI and Google
   Discovery upstreams you configure. The proxy starts with no upstreams.
   It supports per-server tool filtering and OAuth 2.0 + PKCE token management
   and converts OpenAPI and Discovery specs into MCP tools.
3. **Operator console** at `/apps/mcp/` — a web UI for configuring upstreams,
   OAuth providers, the API key, and inspecting tools.

Both `/mcp` and `/apps/mcp/mcp` authenticate with the same `X-Api-Key` header.
A random key is generated on first install and can be regenerated, set, or
cleared from the operator console.

## Quickstart

The fastest way to get a running Urbit with MCP configured is to [install Groundwire](https://groundwire.io/). The onboarding script will automatically configure your ship for Codex, Claude Code, and Opencode.

```bash
curl -fsSL https://groundwire.io/install.sh | bash
```

If you don't need your LLM to have a self-custodied decentralized ID, you can skip the attestation flow.

```bash
curl -fsSL https://groundwire.io/install.sh | bash -s -- --skip-attestation
```

Note that this will configure a hard-coded cookie which will eventually expire. Your ship's local Codex and Opencode config files link to this README, which has instructions for getting a new cookie.

## Build from source

### 1. Build and Install

- *Requires a running [Urbit](https://docs.urbit.org/get-on-urbit) ship, real or fake, running on a machine you have terminal access to.*
- *Requires [just](https://github.com/casey/just), [mikefarah/yq](https://github.com/mikefarah/yq), `git`, `rsync`, `python3` and, for `just commit`, `socat`.*

Create and mount the desk on your Urbit ship:

```dojo
> |new-desk %mcp
> |mount %mcp
```

In the `urbit-mcp` folder, run `just install`, which assembles the desk in `desk-out/` and replaces the mounted desk with it, deleting anything else there:

```bash
$ cd urbit-mcp
$ just install ~/path/to/zod/mcp
```

```dojo
> |commit %mcp
> |install our %mcp
```

This installs four agents on your ship:

- `%mcp-server` — native MCP server bound to `/mcp`
- `%mcp-proxy` — aggregator bound to `/apps/mcp/api` and `/apps/mcp/mcp`
- `%mcp-fileserver` — serves the operator UI at `/apps/mcp/`
- `%oauth` — OAuth 2.0 + PKCE provider/grant manager

### 2. Open the operator console

Visit `http://localhost:PORT/apps/mcp/`.

The console has three tabs:

- **Endpoint** — the proxy aggregate URL and your `X-Api-Key`. Buttons to
  generate a random key, set a custom one, copy, or clear it. The page also
  shows a `claude mcp add` snippet pre-filled with your ship name and key.
- **Upstreams** — add MCP servers, OpenAPI REST APIs, or Google Discovery
  documents. You can link each upstream to an OAuth provider for automatic
  token injection and allow or block individual tools.
- **OAuth** — manage OAuth 2.0 + PKCE providers. Connect / disconnect grants,
  edit endpoints, store client secrets (the secret is never returned to
  the browser; leaving the field blank in an edit preserves the saved value).
  OAuth providers can be assigned to upstreams and automatically renew
  expired sessions.

### 3A. Register with Claude Code

In the **Endpoint** tab, click `GEN` to mint an API key (or `SET` to use your
own). Then copy the snippet shown under `CLAUDE CLI`, which will look like:

```bash
claude mcp add --transport http zod \
  http://localhost:8080/apps/mcp/mcp \
  --header "X-Api-Key: <your-key>"
```

### 3B. Register with Codex

Codex connects directly to the Streamable HTTP endpoint. Add this to
`~/.codex/config.toml`:

```toml
[mcp_servers.zod]
url = "http://localhost:8080/apps/mcp/mcp"
http_headers = { "X-Api-Key" = "<your-key>" }
```

## Usage

### OAuth refresh and account changes

A new authorization emits `%grant-added`, even when the old and new accounts
have the same scopes. It never inherits the previous account’s refresh token.
A disconnect, revocation or provider removal emits `%grant-removed` if a
grant existed. Each also cancels that provider's pending local sign-ins,
including the first one before a grant exists.
A new subscription also receives a snapshot of existing grants as
`%grant-added` events.

Starting a new local sign-in supersedes older attempts for the same
provider. A completed local login or a grant delivered by the relay retires
any remaining local attempts for that provider. Late callbacks and token
exchange responses cannot restore or replace the account. A normal token
refresh leaves an intentional sign-in and other providers' sign-ins alone.

Scheduled refresh and 401 recovery use the same exchange. Each request gets
a single-use ID. For a managed provider, the ship sends `refresh_id` to
`POST /v1/refresh`. The relay passes it to Pioneer as `refreshId`, and Pioneer
sends `receive-refresh` to `%oauth`. The ID must match the outstanding refresh
for that provider. Replacement, disconnect, timeout or agent reload retires
the ID. The HTTP acknowledgement alone never installs a grant.

A matching refresh preserves omitted scopes and refresh tokens and accepts
rotated tokens. Equivalent scope sets emit `%grant-refreshed`. Changed scopes
emit `%grant-added` so subscribers can require fresh consent. The proxy retries
only requests waiting on a 401, once, after a confirmed refresh. An account
change clears pending calls and account-bound MCP sessions.

For managed providers, update Pioneer and the relay before installing this
desk. Older senders use `receive-grant`, which always replaces the old grant.
That can require another sign-in if the provider omitted its refresh token.

### OAuth tokens for automations

`GET /apps/mcp/api/oauth/token/{provider-id}` returns the complete stored OAuth
grant for a provider, such as `asana`. Authenticate with the same
`X-Api-Key` used by the MCP endpoints; a ship login cookie alone does not
authorize this route.

```bash
curl --fail --silent --show-error \
  -H "X-Api-Key: $MCP_API_KEY" \
  "https://your-ship.example/apps/mcp/api/oauth/token/asana"
```

```json
{
  "providerId": "asana",
  "accessToken": "<access token>",
  "refreshToken": "<refresh token>",
  "tokenType": "Bearer",
  "scopes": "",
  "expiresAt": "~2026.10.20..12.00.00..0000"
}
```

`refreshToken` and `expiresAt` are `null` when absent. `expiresAt` uses the
desk's Urbit `@da` date format. This endpoint returns the grant as stored,
including expired grants, without refreshing it. OAuth client configuration
is separate from the grant. The ship refreshes grants automatically; fetch the
grant when the automation needs it. Responses include `Cache-Control: no-store`.

The endpoint returns `401` for a missing or invalid API key, `404` when no grant
can be read for the provider, and `405` for methods other than `GET`.

### Tools

The ship's [native tools](./desk/fil/mcp/tools) are available directly at
`/mcp`. The proxy removes the automatically generated native upstream when
it loads saved settings.

To expose these tools through the proxy, add an MCP upstream with a distinct
ID such as `native`. Set its URL to `http://localhost:PORT/mcp` using the
ship's HTTP port and add the ship's `X-Api-Key` header. Update that header
if you change the key.

You can ask your LLM to add new Tools. Give it a description (and ideally, examples) and it will do its best, or provide a Hoon thread for it to adapt to run in `%mcp-server`. Threads in `%mcp-server` must be of signature `$-((map @t argument:tool:mcp) shed:khan)`.

### Prompts (slash commands)

Depending on your agent harness, MCP prompts for most default tools may be available as slash commands, e.g. `/mcp__zod__<tool name>`.

Running these will append a prompt snippet to the conversation and call out to the LLM provider. You can ask your LLM to add new Prompts.

### Resources (@ mentions)

Depending on your agent harness, MCP resources may be referenced with an `@` mention to pull their contents into the context window.

```
@zod:https://docs.urbit.org/llms.txt
```

You can ask your LLM to add new Resources by providing an `https://` URI to a public webpage or a `beam://` URI to a file in your Urbit's Clay filesystem.

## Contributing

This repo requires commits to be signed with a [Groundwire](https://groundwire.io/) identity. PRs with unsigned commits will be rejected by CI.

### Setup commit signing

You need an Urbit ship running the `%vitriol` agent.

**Quick install:**

```bash
./hooks/install.sh <your-ship-url>/vitriol "<auth-cookie>"
```

**Manual install:**

```bash
git config gpg.program /path/to/hooks/groundwire-sign
git config commit.gpgsign true
git config groundwire.sign-endpoint <your-ship-url>/vitriol
git config groundwire.sign-token "<auth-cookie>"
```

Once configured, all commits will be automatically signed with your ship's Ed25519 networking key. The CI verifies signatures against on-chain keys via [vitriol.bot](https://vitriol.bot).

### Re-signing existing commits

If you have unsigned commits on a branch:

```bash
git rebase --exec "true" HEAD~N
```

(where N is the number of commits to re-sign)

## Development

### Build Commands

- `just fetch` - Fetch the files listed in `desk-deps.yaml` into `desk-deps/`
- `just build` - Run `fetch`, then lay `desk-deps/` and `/desk` into `desk-out/`
- `just install ~/path/to/desk` - Run `build`, then replace a mounted desk with `desk-out/`, deleting everything else there
- `just install-dev ~/path/to/desk` - Run `build`, then copy `desk-out/` into a mounted desk; files already there are kept
- `just commit ~/path/to/desk` - Run `install-dev`, then ask the running ship to commit that desk
- `just clean` - Remove `desk-out/`
- `just distclean` - Also remove `desk-deps/` and the fetch cache
