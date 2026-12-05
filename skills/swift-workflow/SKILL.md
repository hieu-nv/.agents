---
name: swift-workflow
description: Reusable Swift, SourceKit-LSP, SwiftPM, and Swift Testing workflow rules. Apply when exploring, editing, or testing .swift files, Package.swift, or Xcode projects.
trigger: model_decision
paths:
  - "**/*.swift"
  - "**/Package.swift"
  - "**/project.yml"
---

# Swift & SourceKit-LSP Toolchain Rules

Reusable toolchain layer for Swift, SwiftPM, and Xcode repositories. Apply alongside global `AGENTS.md` and the active repository's `AGENTS.md`.

## SourceKit-LSP on `.swift` Files
- **Primary semantic tool:** When SourceKit-LSP is available (in Claude Code, `LSP` / `swift-lsp`), use it for `.swift` symbol outlines, definitions, hover signatures, references, protocol conformers, and incoming calls. Dispatch MCP/`LSP`-capable subagents rather than `Explore` for Swift shards.
- **SwiftPM index freshness:** Cross-file results come from the SwiftPM index (`Package.swift`). Run `swift build` in the SwiftPM package directory first if cross-file references or callers look stale or empty.
- **Split of work:** SourceKit-LSP owns all `.swift` symbol questions (coordinates, callers, references, conformers, signatures). Reserve `rg` on `.swift` files strictly for intra-body expression sweeps (`?? 0`, `try?`, divisions, `Int(`, force-unwraps, string literals) and non-Swift files.
- **Slice cap:** Locate Swift declarations via symbol outline first, then read `<= 80`-line slices instead of whole `.swift` files.

## Concurrency & Build Isolation
- **No shared `.build/` contention:** Never run multiple subagents concurrently against the same SwiftPM `.build/` directory. Isolate release builds with a dedicated `--scratch-path` when building alongside debug work.

## Swift Testing & Concurrency Hygiene
- **Targeted vs. parallel runs:** Cap test output (`swift test --filter <Target>`, failure lines only). Use `swift test --parallel` by default; pass `--no-parallel --filter <Suite>/<test>` only when isolating a single trapping test (e.g., integer overflow or Signal 5).
- **Avoid process-wide locks and crash traps in parallel tests:**
  - Never call `DispatchSemaphore.wait()` inside `async` tests (use structured async primitives / continuations instead).
  - Never subscript `[0]`/`[1]` immediately after `#expect(...count == ...)` without `#require`, `if`, or `guard` (avoids Signal-5 crashes when an expectation fails).
  - Never call blocking `Process.waitUntilExit()` inside `@MainActor` tests.
  - Bound Swift `fileExists` polling loops with explicit deadlines so missed markers fail fast.

## Rule Enforcement Table

| Rule | Enforcer | Level |
| --- | --- | --- |
| SourceKit-LSP primary for `.swift` symbols, `rg` only for intra-body expressions and non-Swift files | `~/.agents/toolchains/swift.md` | Agent instruction (tool selection) |
