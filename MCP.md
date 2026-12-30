# OpenSplitTime MCP conventions

OpenSplitTime's MCP endpoint (`/mcp`) lets AI assistants help administrators with work that would otherwise take a
Rails console (#2314). The first tools review duplicate people. Follow these conventions for every tool, so
assistants can rely on one shape and reviewers have something to check against. They follow Edify's
(edifyapporg/edify, `docs/api.md`), adapted to OST.

**The server is vendor-neutral.** Claude (claude.ai, the Claude apps and Claude Code) and ChatGPT connect through
OAuth, and any MCP client can use a personal API token. Nothing a tool needs may live with one client, such as a Claude skill or a ChatGPT custom
instruction: see "Guidance for assistants".

This is developer documentation. User-facing help lives in `docs/`, published to docs.opensplittime.org.

## Shape of the server

- **Tools run in-process.** A tool calls OST's models, queries and interactors directly. There is no hop through
  `/api/v1`, which stays the stable contract with every API consumer (OST Remote, timing integrations and anyone
  else using it), and no `/api/v2`. MCP tools can change with OST; the API can't.
- **Stateless.** `OstMcp::Server.transport` builds a fresh server and transport for each request: no sessions, no
  server-sent events, and every POST is authenticated on its own. `McpController` hands the request to the MCP gem's
  transport and copies back its answer.
- **Layout:** `app/mcp/ost_mcp/` holds `server.rb` (the tool list and the instructions every client sees),
  `token_verifier.rb`, `tool.rb` (the base class) and `tools/` and `serializers/`. `app/mcp` is an autoload root, so
  the namespace is `OstMcp`, kept distinct from the gem's `MCP`.

## Authentication and scope

- Every request carries `Authorization: Bearer <token>`: either a personal API token, created under **Settings >
  API Tokens** (`ApiToken`, prefixed `ost_`), or an OAuth access token an admin granted a client (see "OAuth").
  `OstMcp::TokenVerifier` tells them apart by the prefix and applies the same checks to both.
- **Admins only, for now.** The verifier refuses tokens owned by anyone else, and the consent screen refuses to issue
  them. The server is meant to serve race directors, stewards and other users later. Opening it up means deciding,
  tool by tool, what each role may see, and then updating everything that assumes an administrator:
  - `OstMcp::TokenVerifier#check_user!` and `Oauth::AuthorizationsController#refuse_unserved_user`, which refuse
    non-admins
  - `ApiTokenPolicy#index?`, which also hides API Tokens and Connected Apps from the settings sidebar
  - who may grant `write` on the consent screen and when creating an API token (today, any admin)
  - `OstMcp::Server::INSTRUCTIONS`, the tool descriptions and any prompts, which address "an administrator"
  - `reconcile_efforts`, which already gives a non-admin what the reconcile pages do: links only to possible matches,
    and changes to a person's details, never the email, only when an email, phone or birthdate agrees. Its description
    covers admins only
  - this document's introduction, and the user guides on Connected Apps (#2356)
- **API tokens scoped to an event group are refused.** Those are for posting raw times through `/api/v1` (#2252).
- **The user comes only from the token.** Tools never take a user id.
- **The owner is emailed about new access** (`AccountSecurityMailer`), so a hijacked session can't quietly add any:
  when an API token is created (`ApiToken`'s `after_create_commit`, however it's made) and when they choose Allow on
  the consent screen (`Oauth::AuthorizationsController#after_successful_authorization`, so not on Deny, the code
  exchange or a refresh). Neither email ever includes a token.
- **Every tool authorizes with Pundit**, using the policy the web UI uses for the same data, so an account sees
  through MCP exactly what it sees in the UI.
- **Scopes:** every token has `read`, which `/mcp` requires. Write tools also need `write` (see "Writes").

## OAuth

Web and desktop assistants can't send a pasted token, so OST is also an OAuth authorization server (Doorkeeper):

- **Discovery:** an unauthenticated `/mcp` request gets `401` with
  `WWW-Authenticate: Bearer scope="read", resource_metadata="…/.well-known/oauth-protected-resource/mcp"`. That
  document (`Oauth::ProtectedResourceMetadataController`) names this host as the only authorization server, whose
  `/.well-known/oauth-authorization-server` (`Oauth::MetadataController`) lists the endpoints, S256 PKCE, public
  clients and Client ID Metadata Documents.
- **Clients** identify themselves with a Client ID Metadata Document, an https `client_id` URL
  (`Oauth::ClientIdMetadataDocument`). Only URLs on `TRUSTED_HOSTS` are accepted, re-fetched after a day: today
  `claude.ai`, which also covers Claude Code (with a loopback redirect on any port), and `chatgpt.com`
  (`https://chatgpt.com/oauth/client.json`). Adding a client means adding its host there. There is no dynamic client
  registration. Every client is public, even when its document prefers another method: ChatGPT's prefers
  `private_key_jwt` but also supports `none`, which is all OST advertises.
- **Scopes:** `read` is the default, and `write` is optional (see below). `offline_access` is also optional and
  grants nothing extra: ChatGPT asks for it to get a refresh token, and every client already gets one. The consent
  screen always lists `read`, since every token can read.
- **Flow:** authorization code with required S256 PKCE, behind Devise sign-in and a consent screen
  (`Oauth::AuthorizationsController`). Consent is refused while impersonating and for users `/mcp` won't serve.
- **Hosts:** `Oauth::McpResource::SERVED_HOSTS` lists the hosts `/mcp` answers on (production and staging). Clients
  must use `https://www.opensplittime.org/mcp`: the bare domain redirects at Cloudflare, and MCP clients don't follow
  a redirect on POST.
- **Tokens:** access tokens last an hour; refresh tokens rotate on each use and stop working after 30 days unused
  (`OauthAccessToken`). Everything is stored as a SHA-256 digest.
- **Write is the admin's choice, not the client's.** The challenge asks only for `read`. The consent screen offers a
  checkbox to also allow `write`, and refreshing keeps the scopes, so changing a connection's access means
  disconnecting and connecting again.
- **Revoking:** **Settings > Connected Apps** lists the clients a user has connected, whether each can write, and
  disconnects them.

## Responses

- **Plain JSON, not JSON:API.** `respond_with` returns the same hash as text (for clients that read only text) and as
  `structuredContent`.
- **The top level echoes the arguments used**, defaults included, next to a named collection:
  `{ "tier": null, "limit": 25, "offset": 0, "pending_counts": { ... }, "pairs": [ ... ] }`.
- **snake_case keys, ISO 8601 dates, enum values as their Rails names**, and `null` rather than a missing key.
- **Lists are bounded:** `limit` with a default and a maximum, and `offset` for paging.
- **Ids appear when a follow-up call needs them** (a pair's id, a person's id).

## Writes

- **They need `write`.** A write tool calls `write_access?` first and otherwise answers `read_only`: a tool error
  telling the user how to allow changes. `/mcp` itself requires only `read`, so read-only connections keep working.
- **They preview by default.** Every write takes a boolean `dry_run` (`DRY_RUN_PROPERTY`) defaulting to `true`. A
  preview saves nothing, is computed from unsaved records, and answers the same shape as a commit:
  `{ "dry_run": true, "pair": { ... } }`, the record as it would look afterwards. The descriptions and the server's
  instructions tell the assistant to show the preview and commit only after the user confirms.
- **A write that can't be undone previews the whole change.** `merge_people` answers with what
  `DuplicatePeople::MergePlan` will do: the survivor and why, each personal field's source, reason and deciding
  date, what moves, and the refusals that stop it, found before anything runs. The commit runs
  `Interactors::MergePeople` with that plan, and the prompt asks for a preview and confirmation of every merge, even
  in an approved batch.
- **Refusals are tool errors** with a message for the assistant (an unknown id, a pair already dismissed).
- **Who did it is recorded** the same way the UI records it (`reviewed_by` for a dismissal). A tool that changes a
  versioned model must set PaperTrail's whodunnit to the user, since `McpController` doesn't.
  `DuplicatePersonPair#dismiss!` and `#merge!` set it themselves, and save the evidence as it stood in
  `evidence_at_review`.

## Serializers: what assistants may see

Every object a tool returns is built by a module in `app/mcp/ost_mcp/serializers/` whose `self.call` returns a hash
naming each field. They are separate from the `/api/v1` JSON:API serializers, which add private fields for anyone who
can edit a person, and admins can edit everyone.

- **Allowlist only.** Never `as_json`, `to_json` or `attributes` on a model: a new column would leak.
- **Never** an email, phone number, birthdate, address, emergency contact, or a historical fact's `comments` (which
  can hold an old email or an emergency contact), nor any part of one: no email domain, area code or birth year.
- **Comparisons instead of values.** `DuplicatePeople::Evidence` compares every email, phone and birthdate two
  people have given, on their person records, on their efforts, lottery entries and historical facts, and on the
  user account that claimed them, and the ages on their efforts, and returns only categories, booleans, counts,
  distances and dates of activity: how close two values are (`same`, a typo, a transposition), whether each side's
  value is usable, missing, filler or shared by many people, which kinds of record a matched value appears on and how
  often, whether a person record's value is the one used most recently, whether an email or any record gives a
  surname other than the person's own, how close the places they have given are, whether their genders agree, and
  whether the birth dates their effort ages allow overlap. The values never leave the server.
- **Names and ages go through the privacy helpers** (`display_full_name_conditionally_obscured`,
  `current_age_conditionally_obscured`), so a person who asked to be obscured stays obscured.
- The specs in `spec/mcp/ost_mcp/serializers/` pin each serializer's exact output, and request specs check that
  private values never appear in a response. Adding a field means changing a spec, deliberately.

## Errors and limits

- Token problems get HTTP statuses: `401` with `WWW-Authenticate` for a missing, unknown, revoked or expired token or
  a user the server doesn't serve, and `403 insufficient_scope` for a token without `read`.
- Everything else (an unauthorized account, a bad argument, a refusal) is a tool error, `isError: true`, with a
  message written for the assistant to relay. Input schemas set `additionalProperties: false`.
- `/mcp` allows 60 requests a minute per token (`McpController::REQUESTS_PER_MINUTE`), then answers `429` with
  `Retry-After: 60` and a JSON-RPC error. The server's instructions tell assistants the limit.
- Every call is logged with the tool, user, token and arguments (`log_call`), never the results.

## Guidance for assistants

An admin may use the tools from any MCP client, so everything an assistant needs to use them well comes from the
server, in three layers:

- **Tool descriptions**, which every client reads. Each one stands alone: what the tool returns, when to use it, and
  any rule that keeps it from being misused (such as previewing a write).
- **Server instructions** (`OstMcp::Server::INSTRUCTIONS`), sent when a client connects: what the server is for,
  privacy, confirming before writes, pacing, and the judgment rules that span tools.
- **Prompts**, server-defined procedures a client may offer, such as a slash command. Not every client shows them,
  so a prompt can add detail and structure, but nothing essential may live only in a prompt. Prompts live in
  `app/mcp/ost_mcp/prompts/` (subclasses of `MCP::Prompt`) and are listed in `OstMcp::Server::PROMPTS`.

Client-side guidance (a Claude skill, ChatGPT custom instructions, a repo file) reaches only one client, and only
someone who set it up. Don't rely on it.

## Adding a tool

1. Prefer a general tool to a one-off: a question that would otherwise need a console is a good candidate, but bulk
   repairs belong in a reviewed data migration in `db/data/`, and there is no general SQL tool.
2. Put real query logic in a query object or model scope the UI can share; the tool stays thin.
3. Add or reuse a serializer, pinned by a spec.
4. Subclass `OstMcp::Tool`: a `tool_name`, a `title`, a description written for the assistant (what it returns,
   when to use it), an input schema with `additionalProperties: false`, and annotations (`read_only_hint`,
   `destructive_hint`, `idempotent_hint`). Call `log_call`, authorize with Pundit, and for a write check
   `write_access?` and honor `dry_run`.
5. Add it to `OstMcp::Server::TOOLS`, and update the server's instructions if it changes what the server is for.
6. Write request specs in `spec/requests/mcp/`: the result, each refusal, a read-only token for a write, and that
   private values never appear.
7. When the tool changes how a task is done, update the server's instructions and any prompt for that task (see
   "Guidance for assistants").

## Tools

| Tool | Kind | What it does |
|---|---|---|
| `list_duplicate_pairs` | read | Pending pairs by tier, with person summaries, an evidence summary and pending counts |
| `get_duplicate_pair` | read | One pair, or any two people by `person_ids`, with the full evidence and each person's efforts, lottery entries and historical facts |
| `dismiss_duplicate_pair` | write | Dismisses a pending pair as not the same runner |
| `merge_people` | write | Merges a pair, or two people, previewing `DuplicatePeople::MergePlan`: survivor, each field's kept value, what moves |
| `search_people` | read | People whose name contains a substring (`name_contains`), optionally by gender and state |
| `get_person` | read | One person with their efforts (with ids, ages and locations), lottery entries and historical facts |
| `unlink_efforts` | write | Unlinks efforts from a person; flags, and optionally clears, an email, phone or birthdate only those efforts gave |
| `list_unreconciled_efforts` | read | Unreconciled efforts by name (`name_contains`), with the likeliest people ranked and leveled by `DuplicatePeople::ReconcileCandidates` |
| `list_event_group_efforts` | read | An event group's efforts with their person ids and which contact details each holds (never the values), filterable by event and by linked |
| `reconcile_efforts` | write | Links unreconciled efforts to a person, or one new person, through `Interactors::AssignPeopleToEfforts` |
| `compare_efforts` | read | Compares efforts pairwise (`DuplicatePeople::EffortComparison`, the evidence's relations) and groups those that match on a detail |
| `get_person_history` | read | A person's PaperTrail versions with emails, phones and birthdates as `DuplicatePeople::DetailTokens`, who holds each value now, and the person moves of related efforts, historical facts and lottery entries |
| `get_effort_history` | read | An effort's PaperTrail versions, even once destroyed; tokens optionally numbered in a person's frame |
| `get_historical_fact_history` | read | A historical fact's PaperTrail versions, even once destroyed; comments, address and emergency contact named only |
| `get_lottery_entrant_history` | read | A lottery entry's PaperTrail versions, even once destroyed: whether it was created with a value or given it by a sync |
| `get_historical_facts` | read | A person's historical facts with the first and last name, gender and location each was given with, and the comment only for kinds on an allowlist (never an emergency contact, old email or free text) |
| `check_lottery_entrants` | read | A lottery's entrants whose records in its organization may be split across person records (`DuplicatePeople::LotteryCheck`): other entrants, people and unreconciled efforts or facts found by a shared detail or surname and first initial, with the evidence summary and what the other record holds. Pages by entrant: the candidate index covers the whole organization, the evidence only the page's entrants |
| `restore_person_details` | write | Restores a person's email, phone, birthdate or location to before a version; refuses claimed records. Names the person's lottery entries holding a value it removes (a lottery sync copies them from the person record), and with `clear_lottery_entries` clears them there too |
| `set_person_privacy` | write | Sets a person's `obscure_name` and `hide_age`, as the person edit page does; previews how public pages would show them. Turning one off is refused on a claimed record |

| Prompt | What it does |
|---|---|
| `review_duplicate_pairs` | The duplicate review procedure: batches, evidence, the survivor rule, confirming each action. Takes an optional starting `tier` |
