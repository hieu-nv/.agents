# AGENTS.md

Universal, language-agnostic, harness-agnostic workflow rules. Harness-specific bindings live in each harness's global config (`GEMINI.md`, `CLAUDE.md`); toolchain profiles live in `~/.agents/toolchains/`; repository-specific rules live in each repo's `AGENTS.md`.

## Code Intelligence & Multi-Agent Workflow Guidelines

### Tool Selection Policy
- **Semantic Code Operations (Primary when an LSP / code-intelligence tool is available):** Always use the workspace's semantic LSP as the **primary** tool for symbol structure, definitions, hover signatures, references, implementations/conformers, and caller graphs—never substitute `rg`/`grep` regexes for symbol or caller lookups:
  - **Harness-specific bindings:** Tool names, call syntax, and position base live in harness config (`CLAUDE.md` for Claude Code `LSP`, etc.). Operations referenced below by generic name: symbol outline, definition, hover, references, implementations, incoming/outgoing calls, type hierarchy, diagnostics, code actions, rename, availability.
  - Point `character` at the symbol identifier, not at the declaration keyword. Locate declaration coordinates **primarily with the symbol-outline operation**, using `rg -n` only when the declaring file is unknown. Avoid workspace-wide symbol search for broad substrings (fuzzy search returns hundreds of results).
  - Run a build first if cross-file references or callers look stale or empty.
  - **Load it up front (Turn-1 Prefix Freeze & Parent Context Diet):** Loading LSP tools mid-run alters tool context. On any audit, bug hunt, or refactor, load them on Turn 1. Read **only** the active root `SKILL.md` and the active playbook on Turn 1—skip worker-only skills, defer downstream skills (`interrogate`, `unslop`, `no-comments`, `technical-writing`) until their phase runs, and read leaf `principle-*.md` files only when a principle's detailed steps are actually needed beyond its inline summary (never cite unread leaf skills). Never edit `AGENTS.md`, rules, or `SKILL.md` mid-session so the prompt prefix stays cached.
  - **Split of work:** Semantic LSP owns all symbol questions: symbol coordinates (symbol outline), caller reachability (incoming calls), cross-file usages (references), interface/protocol conformers (implementations / type hierarchy), and exact initializer/method signatures (hover). `rg` is strictly for **intra-body expression sweeps** (fallback operators, error suppression, casts, divisions, string literals) and files without LSP support.
  - **Before changing a type, property, or row identity** (e.g. an `id`, a dictionary key, a struct field), run the references operation on it **and** on the collection that carries it, and list every consumer in the plan. A consumer that assumed the old uniqueness or shape is a regression waiting to happen.
- **Text & Regex Search (Secondary — Body Patterns & Non-LSP Files Only):** Use `rg` (ripgrep) for intra-body expression patterns, string literals, error messages, comments, logs, and files without LSP coverage (e.g., Markdown, JSON, YAML, shell scripts). Never use `rg` as a substitute for symbol outline, references, or call hierarchy on LSP-indexed declarations.
- **Surgical Code Editing:** Use the exact-match edit tool scoped to the symbol being changed. Use the full-file write tool only for new files or deliberate full rewrites.

### Subagent Responsibilities (Workers)
1. **Focused Context:** On LSP-indexed source files, locate assigned symbol coordinates primarily with the symbol-outline operation, then read only the slice (file read, `<= 80` lines).
2. **Isolated Execution:** Make changes strictly within the assigned symbols using the edit tool, and check compiler/type errors on edited files with the diagnostics operation when needed.
3. **Reference Verification:** Before modifying a function signature or type property, run references and incoming-calls operations to make sure callers are updated or unaffected.

### Concurrency & Conflict Prevention
- **Parallel Disjoint-File Workers:** Never run multiple subagents concurrently on the **same file** or a shared build output directory. Tasks that touch disjoint source and test files may run in parallel, each worker owning its files.
- **Sequential / Grouped Fallback:** If multiple tasks modify the same file, either assign that file to a single worker or run overlapping workers sequentially.


## Baton Pass (Pre-Compaction & Exploration Protocol — Parent Baton + Subagent Shards)

**Objective:** Prevent silent auto-compaction or `/compact` from wiping verified `file:line` evidence, dead ends, and rationale, while keeping subagent runs fast, small, and inside the prompt-cache TTL (harness-specific values in `CLAUDE.md` / `GEMINI.md`).
**Scope:** The **Parent / Orchestrator Agent** owns `inventory.md`; read-only **subagents** (LSP-capable when available) execute bounded shards and write **no** baton files.

### 1. Initialize the Parent Baton Early (Mandatory Hard Gate)
For **any** debugging session, bug hunt, audit, code review, or multi-file task (`3+` files), the **Main / Orchestrator Agent MUST** create `inventory.md` in the session scratch directory (path in harness config—**never** inside the repo working tree) **before** opening a 3rd source file (even when following an active `SKILL.md`). Subagents write **no** baton files.

### 2. Input-LOC Sharding & Single-Report Subagent Contract
- On LSP-indexed source files, require semantic LSP operations (symbol outline / call hierarchy / references / hover) plus targeted line ranges (file read, `<= 80` lines) over whole-file reads (`> 200` lines) or `rg` symbol/caller guesses.
- Cap command/test output to failure lines only—never dump full build/test logs into context.
- **Shard by Input Size Before Dispatch:** Run `wc -l` on target files first and give **each read-only subagent `<= 5 files` / `<= 1,800 LOC` max, or 1 call-chain / hypothesis** (unless harness config sets a higher cap). Run baseline checks locally or in the background during heavy sweeps so no straggler busts the prompt-cache TTL.
- Every subagent prompt **MUST** enforce:
  1. **Two-Pass Triage -> Surgical Slice Reads (`<= 12` Reads Max):** Skip re-reading `README.md` or high-level repo docs inside subagents (pass domain invariants in the prompt). On LSP-indexed source files, call the symbol-outline operation **in parallel on Turn 1** to map symbol coordinates, paired with at most **one** `rg -n` pass strictly for intra-body bug patterns (`<= 40` output lines; use `rg` header passes **only** on non-LSP files). Read **only** the 2–4 suspect symbol ranges (`<= 80` lines per slice; **never** tile `1-80, 81-160, ...` end-to-end across a whole file, and cap total file-read calls at `<= 12`). Check caller reachability, references, and signatures outside your slice **via incoming calls, references, and hover** instead of opening external source files with file-read or grepping callers with `rg` (use `rg -n -C 6` for callers **only** on non-LSP files or stringly-typed notifications).
  2. **Single Report & Bail-and-Relay Valve (`<= 4` Model Turns, No Subagent Baton):** Write no baton/temp files and never chase cross-module files with file-read. Return **one** final report when finished — or **bail and exit within `<= 4` model turns (`< 2.5m`)** if unread candidates remain — with `Confirmed`, `Ruled-Out`, and `Remaining` sections, so the parent updates `inventory.md` and spawns a clean-context relay subagent on `Remaining` if needed.

### 3. Rolling Checkpoints on Parent (Beat Auto-Compaction)
Never hold findings solely in memory until the end. Update the parent `inventory.md` **after each completed subagent wave or investigated area** and **always before `/compact` or phase transitions** (once per joined wave, not per individual worker; keep `inventory.md` `< 100` lines and update cleanly via a full-file overwrite—or read exact target lines before editing—to avoid stale-target retry turns) with:
- **Goal & Verified State:** Scope, active branch, `git status -s`, last test/repro command & result.
- **Confirmed Findings:** Severity, exact `file:line`, trigger scenario, expected vs. actual, repro evidence, suggested fix.
- **Ruled-Out / Dead Ends:** Checked files/hypotheses that are safe or failed (with 1-line reason).
- **Remaining Queue:** Unchecked targets in priority order, or `READY TO REPORT`.

### 4. Post-Compaction Pickup
- **After compaction or session resume:** Read the parent `inventory.md` **first on Turn 1**. Trust `Confirmed Findings` and `Ruled-Out` (never re-read ruled-out files), then immediately write the report or continue from the top of `Remaining Queue`.


## Test Execution

- **Never block synchronously `>= 4m` (protect the cache TTL, never poll):** Never run full test suites or slow release/app builds synchronously. Launch them in the background (redirecting logs to a temp file), end the turn cleanly and wait for the completion notification instead of polling, and then read only failure lines.
- **Keep targeted runs fast and isolate traps:** A targeted filtered test run (`< 30s`) is fine synchronously for RED/GREEN checks. A test that crashes or traps kills the test process, so run crashing tests one at a time by name.
- **Bound test wait loops and keep parallel tests lock-free:** Every polling or marker-wait loop in tests or test wrappers must enforce an explicit iteration limit or deadline and fail fast on timeout. Keep parallel tests free of blocking process-wide locks and unguarded collection indexing immediately after non-halting count assertions.


## Rule Enforcement Table

| Rule | Enforcer | Level |
| --- | --- | --- |
| Non-blocking background execution for full test suites and long builds | Global `AGENTS.md` Test Execution policy | Agent instruction (runtime orchestration) |
| Semantic LSP primary for indexed symbols, `rg` only for body expressions and non-LSP files | Global `AGENTS.md` Tool Selection Policy | Agent instruction (tool selection) |
