#!/usr/bin/env bash
# Claude Code PreToolUse hook: blocks deleting tests, skipping tests,
# or weakening the test gates. Exit code 2 blocks the tool call.
INPUT="$(cat)"
block() { echo "Blocked: $1. Fix the code instead of the tests." >&2; exit 2; }

if echo "$INPUT" | grep -Eq '(rm|git rm|mv)[^"]*Tests/'; then block "removing or moving test files"; fi
if echo "$INPUT" | grep -Eq 'XCTSkip|throw XCTSkip|\.disabled\('; then block "skipping tests"; fi
if echo "$INPUT" | grep -Eq '\.test-baseline|check-test-count\.sh|\.github/workflows'; then
  if echo "$INPUT" | grep -Eq '"tool_name": *"(Edit|Write|MultiEdit)"|(rm|>|sed -i)[^"]*(\.test-baseline|check-test-count|workflows)'; then
    block "changing the test gates (ask Anshuman first)"
  fi
fi
exit 0
