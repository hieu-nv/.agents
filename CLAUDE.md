# CLAUDE.md

Claude Code–specific portable rules. Universal workflow rules live in `~/.agents/AGENTS.md` (loaded via `~/.claude/rules/agents.md`); toolchain profiles live in `~/.claude/rules/` (path-scoped); repository-specific rules live in each repo's `CLAUDE.md` / `AGENTS.md`.

## Semantic Code Intelligence via `LSP`

- **Tool:** Use the `LSP` tool when a language server is configured for the workspace. Positions are **1-based** `line` and `character`.
- **Subagents:** Dispatch MCP/`LSP`-capable subagents rather than `Explore` for semantic code shards.
- **Load it up front:** On any audit, bug hunt, or refactor, load `LSP` on Turn 1 via `ToolSearch` `select:LSP`.
- **Operation mapping** (generic name → `LSP` operation):
  - Symbol outline → `documentSymbol`
  - Definition → `goToDefinition`
  - Hover → `hover`
  - References → `findReferences`
  - Implementations / conformers → `goToImplementation`
  - Callers → `incomingCalls`
- **Usage:**
  - Locate declaration coordinates with `documentSymbol` in parallel on Turn 1; use `workspaceSymbol` sparingly (fuzzy, returns hundreds of results).
  - Before changing a type, property, or row identity, run `findReferences` on it and on its carrying collection.
  - Subagent shards: use `documentSymbol` for coordinates, then `incomingCalls` / `findReferences` / `hover` instead of opening external source files with `Read` or grepping callers with `rg`.

## Tool Bindings for Shared Orchestration Rules

- **Editing:** `Edit` with an exact `old_string` scoped to the symbol being changed; `Write` only for new files or deliberate full rewrites (full-file overwrite, e.g. `inventory.md`).
- **File read:** `Read` (`<= 80`-line slices on source files).
- **Background work:** Run baseline checks and long builds with `run_in_background: true`; end the turn and wait for the completion notification instead of polling.

## Claude-Specific Paths & Budgets

- **Prompt-cache TTL:** Anthropic prompt caching expires after 5 minutes idle. Waits or dispatch turns longer than `5m` force a cold-cache rebuild.
- **Baton path:** Write `inventory.md` to `<scratchpad>/inventory.md` (never inside the repo working tree).
