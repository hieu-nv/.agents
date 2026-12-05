#!/usr/bin/env bash
set -euo pipefail

AGENTS_DIR="${AGENTS_DIR:-$HOME/.agents}"
STATUS=0

fail() {
  echo "FAIL: $*" >&2
  STATUS=1
}

check_no_match() {
  local label="$1"
  local pattern="$2"
  shift 2
  local matches rc
  set +e
  matches=$(rg -n "$pattern" "$@")
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    fail "$label matched prohibited pattern '$pattern':"$'\n'"$matches"
  elif [ "$rc" -ne 1 ]; then
    fail "$label failed to scan (rg exited with status $rc)"
  fi
}

check_symlink() {
  local link_path="$1"
  local expected_target="$2"
  if [ ! -L "$link_path" ]; then
    fail "Expected symlink at $link_path"
    return
  fi
  if [ ! -e "$link_path" ]; then
    fail "Broken symlink at $link_path"
    return
  fi
  if [ ! -e "$expected_target" ]; then
    fail "Expected symlink target missing: $expected_target"
    return
  fi
  local resolved expected_resolved
  resolved=$(realpath "$link_path")
  expected_resolved=$(realpath "$expected_target")
  if [ "$resolved" != "$expected_resolved" ]; then
    fail "Symlink $link_path resolves to $resolved (expected $expected_resolved)"
  fi
}

check_size() {
  local path="$1"
  local max_bytes=24000
  if [ ! -f "$path" ]; then
    fail "Expected regular file at $path"
    return
  fi
  local size
  size=$(wc -c < "$path" | tr -d ' ')
  if [ "$size" -gt "$max_bytes" ]; then
    fail "$path is $size bytes (exceeds Antigravity ${max_bytes}-byte per-file cap)"
  fi
}

PROJECT_LEAK_PATTERN='\.xcodeproj|packages/macos|apps/macos|docs/agent-notes|\.claude/settings\.json|scripts/test\.sh|scripts/build\.sh|XcodeGen|/Users/[A-Za-z0-9._-]+|[A-Za-z]+ProjectIntegrityTests|[A-Za-z]+ComplianceAuditTests'
check_no_match "Project or machine-local leaks in global files" "$PROJECT_LEAK_PATTERN" \
  "$AGENTS_DIR/AGENTS.md" \
  "$AGENTS_DIR/GEMINI.md" \
  "$AGENTS_DIR/CLAUDE.md" \
  "$AGENTS_DIR/toolchains/swift.md"

SWIFT_PATTERN='SourceKit-LSP|SwiftPM|swift-lsp|\.swift\b|\bswift build\b|\bswift test\b|\.build/|DispatchSemaphore|@MainActor|#expect\('
check_no_match "Swift leaks in language-agnostic global files" "$SWIFT_PATTERN" \
  "$AGENTS_DIR/AGENTS.md" \
  "$AGENTS_DIR/GEMINI.md" \
  "$AGENTS_DIR/CLAUDE.md"

check_symlink "$AGENTS_DIR/toolchains/swift.md" "$AGENTS_DIR/skills/swift-workflow/SKILL.md"

if [ "${CHECK_HOME_SYMLINKS:-auto}" = "1" ] || {
  [ "${CHECK_HOME_SYMLINKS:-auto}" = "auto" ] &&
  [ -d "$AGENTS_DIR" ] && [ -d "$HOME/.agents" ] &&
  [ "$(realpath "$AGENTS_DIR")" = "$(realpath "$HOME/.agents")" ]
}; then
  check_symlink "$HOME/.gemini/config/AGENTS.md" "$AGENTS_DIR/AGENTS.md"
  check_symlink "$HOME/.gemini/config/GEMINI.md" "$AGENTS_DIR/GEMINI.md"
  check_symlink "$HOME/.gemini/config/rules/swift.md" "$AGENTS_DIR/skills/swift-workflow/SKILL.md"
  check_symlink "$HOME/.claude/CLAUDE.md" "$AGENTS_DIR/CLAUDE.md"
  check_symlink "$HOME/.claude/rules/agents.md" "$AGENTS_DIR/AGENTS.md"
  check_symlink "$HOME/.claude/rules/swift.md" "$AGENTS_DIR/skills/swift-workflow/SKILL.md"
  check_symlink "$HOME/.codex/AGENTS.md" "$AGENTS_DIR/AGENTS.md"
  check_symlink "$HOME/.codex/skills/swift-workflow" "$AGENTS_DIR/skills/swift-workflow"
  if [ -L "$HOME/.codex/skills/swift-workflow/SKILL.md" ] || [ ! -f "$HOME/.codex/skills/swift-workflow/SKILL.md" ]; then
    fail "$HOME/.codex/skills/swift-workflow/SKILL.md must be a regular file inside the symlinked skill directory (Codex skips symlinked SKILL.md files)"
  fi
fi

for f in \
  "$AGENTS_DIR/AGENTS.md" \
  "$AGENTS_DIR/GEMINI.md" \
  "$AGENTS_DIR/CLAUDE.md" \
  "$AGENTS_DIR/toolchains/swift.md"; do
  check_size "$f"
done

if [ "$STATUS" -eq 0 ]; then
  echo "OK: global agent rules are portable, Swift-isolated, symlink-verified, and within size budgets."
fi
exit "$STATUS"
