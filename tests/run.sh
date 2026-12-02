#!/usr/bin/env bash
# =============================================================================
#  tests/run.sh — invoke the headless keybind conformance suite
#
#  Usage:  ./tests/run.sh        (from repo root or anywhere)
#
#  Exit 0 = all pass, non-zero = failures. Suitable for CI and pre-commit.
# =============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

exec nvim --headless -l tests/run.lua
