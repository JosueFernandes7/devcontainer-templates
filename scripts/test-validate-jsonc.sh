#!/usr/bin/env bash
# Unit tests for scripts/lib/validate-jsonc.mjs (fast, no Docker).
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
VALIDATOR="$REPO_ROOT/scripts/lib/validate-jsonc.mjs"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
failed=0

expect() {
  local want=$1 name=$2 content=$3 rc=0
  printf '%s' "$content" >"$TMP/$name.json"
  node "$VALIDATOR" "$TMP/$name.json" >/dev/null 2>&1 || rc=$?
  if { [ "$want" = valid ] && [ $rc -eq 0 ]; } || { [ "$want" = invalid ] && [ $rc -ne 0 ]; }; then
    echo "PASS $name"
  else
    echo "FAIL $name (expected $want, exit $rc)"
    failed=1
  fi
}

expect valid line_comment '{ // note
  "a": 1 }'
expect valid block_comment '{ /* note */ "a": 1 }'
expect valid slashes_in_string '{ "url": "https://example.com" }'
expect valid trailing_comma '{ "a": [1, 2,], }'
expect valid escaped_quote '{ "a": "say \"hi\" // not a comment" }'
expect invalid missing_comma '{ "a": 1 "b": 2 }'
expect invalid truncated '{ "a": 1, '
expect invalid unterminated_block '{ /* "a": 1 }'

for config in "$REPO_ROOT"/*/.devcontainer/devcontainer.json; do
  if node "$VALIDATOR" "$config" >/dev/null; then echo "PASS repo config ${config#"$REPO_ROOT"/}"; else echo "FAIL repo config $config"; failed=1; fi
done

exit $failed
