#!/usr/bin/env bash
# =============================================================================
#  neural_bookmarks/tests/run.sh — run every test file headlessly
# =============================================================================
#  Each tests/test_*.lua file is a plain Neovim Lua script that exits non-zero
#  on failure (via `error()`).  No framework, no dependencies.
#
#      ./run.sh              run all tests
#      ./run.sh verify       run only files whose name contains "verify"
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
NVIM_ROOT="$(cd "$HERE/../../../.." && pwd)"

pass=0
fail=0
failed_names=()

filter="${1:-}"

for f in "$HERE"/test_*.lua; do
  [ -e "$f" ] || continue
  name="$(basename "$f" .lua)"
  if [ -n "$filter" ] && [[ "$name" != *"$filter"* ]]; then
    continue
  fi
  printf '  %-28s ' "$name"
  if out="$(nvim --headless --clean \
        --cmd "set rtp+=$NVIM_ROOT" \
        -l "$f" 2>&1)"; then
    printf 'PASS\n'
    pass=$((pass + 1))
  else
    printf 'FAIL\n'
    echo "$out" | sed 's/^/      /'
    fail=$((fail + 1))
    failed_names+=("$name")
  fi
done

echo
if [ "$fail" -eq 0 ]; then
  echo "OK: $pass passed"
  exit 0
else
  echo "FAILED: $fail of $((pass + fail))  (${failed_names[*]})"
  exit 1
fi
