# CLAUDE.md

Guidance for coding assistants working in this repository. `AGENTS.md` is a symlink to this file, so tools that
read that name get the same instructions.

## Where things are documented

- `README.md`: local setup, hosting, email, and an index of the developer documentation.
- `OPERATIONS.md`: running production (Hatchbox, Cloudflare, Caddy). Internal, not product docs.
- `MCP.md`: the conventions for the MCP endpoint (`/mcp`) and its tools: authentication and OAuth, what a tool may
  return, writes and dry runs, and how to add a tool. Read it before adding or changing an MCP tool, a serializer in
  `app/mcp/`, or the OAuth server.
- `docs/`: user-facing documentation, published to docs.opensplittime.org. Not for developer notes.

## Checks

- Run specs with `bin/rspec`. New or changed logic needs specs.
- CI runs `bundle exec rubocop` and `bundle exec erb_lint` on every file a PR touches, not just the changed lines,
  so fix all offenses in each file you modify. Fix ERB offenses with `bundle exec erb_lint -a`.
