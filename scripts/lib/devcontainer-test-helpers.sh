#!/usr/bin/env bash
# Helpers for devcontainer smoke tests. Sourced by scripts/test-*.sh.
# Expects REPO_ROOT and TEST_ROOT to be set by the caller.

DEVCONTAINER_CLI=(npx -y @devcontainers/cli@0)

log() { printf '  %s\n' "$*" >&2; }

# make_workspace <name> [template-dir]
# Creates a fresh workspace with the template's .devcontainer copied in and echoes its path.
make_workspace() {
  local name=$1 template=${2:-node}
  local ws="$TEST_ROOT/$name"
  rm -rf "$ws"
  mkdir -p "$ws"
  cp -R "$REPO_ROOT/$template/.devcontainer" "$ws/"
  echo "$ws" >>"$TEST_ROOT/.workspaces"
  echo "$ws"
}

# dc_up <ws> [extra cli args...]
dc_up() {
  local ws=$1
  shift
  local out="$ws.up.log"
  if ! "${DEVCONTAINER_CLI[@]}" up --workspace-folder "$ws" "$@" >"$out" 2>&1; then
    log "devcontainer up failed, tail of $out:"
    tail -n 30 "$out" >&2
    return 1
  fi
  if grep -q '"outcome":"error"' "$out"; then
    log "devcontainer up reported error, tail of $out:"
    tail -n 30 "$out" >&2
    return 1
  fi
}

# dc_exec <ws> <command string>  — runs the command through a login bash inside the container.
dc_exec() {
  local ws=$1 cmd=$2
  "${DEVCONTAINER_CLI[@]}" exec --workspace-folder "$ws" bash -lc "$cmd"
}

# cleanup_workspace <ws> — removes the workspace's containers and their per-project DinD volumes.
cleanup_workspace() {
  local ws=$1 id volumes vol
  for id in $(docker ps -aq --filter "label=devcontainer.local_folder=$ws"); do
    volumes=$(docker inspect -f '{{range .Mounts}}{{if eq .Type "volume"}}{{.Name}} {{end}}{{end}}' "$id")
    docker rm -f "$id" >/dev/null
    for vol in $volumes; do
      case "$vol" in
        dind-var-lib-docker-*) docker volume rm -f "$vol" >/dev/null ;;
      esac
    done
  done
}

cleanup_all_workspaces() {
  local ws
  [ -f "$TEST_ROOT/.workspaces" ] || return 0
  while read -r ws; do
    cleanup_workspace "$ws"
  done <"$TEST_ROOT/.workspaces"
}

fail() {
  log "ASSERTION FAILED: $*"
  return 1
}

assert_file_exists() { [ -e "$1" ] || fail "expected file to exist: $1"; }
assert_file_missing() { [ ! -e "$1" ] || fail "expected file to be missing: $1"; }
assert_contains() { grep -qF -- "$2" "$1" || fail "expected '$1' to contain: $2"; }
assert_not_contains() { ! grep -qF -- "$2" "$1" || fail "expected '$1' not to contain: $2"; }

# assert_success <description> <command...>
assert_success() {
  local desc=$1
  shift
  "$@" >/dev/null 2>&1 || fail "expected success: $desc"
}

# assert_failure <description> <command...>
assert_failure() {
  local desc=$1
  shift
  if "$@" >/dev/null 2>&1; then fail "expected failure: $desc"; fi
}
