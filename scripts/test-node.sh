#!/usr/bin/env bash
# Smoke tests for the node devcontainer template.
# Usage: scripts/test-node.sh [scenario_name ...]   (no args = all scenarios)
#        KEEP=1 scripts/test-node.sh ...            (keep containers/workspaces for debugging)
set -euo pipefail
shopt -s inherit_errexit

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/devcontainer-node-test.XXXXXX")
export REPO_ROOT TEST_ROOT

# shellcheck source-path=SCRIPTDIR source=lib/devcontainer-test-helpers.sh
source "$REPO_ROOT/scripts/lib/devcontainer-test-helpers.sh"

on_exit() {
  if [ "${KEEP:-0}" = "1" ]; then
    log "KEEP=1: leaving $TEST_ROOT and its containers"
    return
  fi
  cleanup_all_workspaces
  rm -rf "$TEST_ROOT"
}
trap on_exit EXIT

scenario_empty_project() {
  local ws
  ws=$(make_workspace empty)
  dc_up "$ws"
  assert_file_missing "$ws/eslint.config.mjs"
  assert_file_missing "$ws/.prettierrc.json"
  assert_file_missing "$ws/package.json"
  assert_success "node 24" dc_exec "$ws" 'node --version | grep -q ^v24'
  assert_success "pnpm via corepack" dc_exec "$ws" 'pnpm --version'
  assert_success "docker daemon reachable" dc_exec "$ws" 'docker version'
}

compose_file=examples/compose-postgres/docker-compose.yml

make_compose_workspace() {
  local ws
  ws=$(make_workspace "$1")
  mkdir -p "$ws/examples"
  cp -R "$REPO_ROOT/node/examples/compose-postgres" "$ws/examples/"
  echo "$ws"
}

scenario_docker_compose() {
  local ws
  ws=$(make_compose_workspace compose)
  dc_up "$ws"
  assert_success "docker run hello-world" dc_exec "$ws" 'docker run --rm hello-world'
  assert_success "compose up --wait" dc_exec "$ws" "docker compose -f $compose_file up -d --wait"
  assert_success "postgres reachable on localhost:5432" dc_exec "$ws" \
    "node -e \"require('net').connect(5432,'localhost').on('connect',()=>process.exit(0)).on('error',()=>process.exit(1))\""
  assert_success "psql select 1" dc_exec "$ws" "docker compose -f $compose_file exec -T db psql -U app -d app -c 'select 1'"
}

scenario_cache_persists() {
  local ws
  ws=$(make_compose_workspace cache)
  dc_up "$ws"
  assert_success "pull postgres" dc_exec "$ws" "docker compose -f $compose_file pull"
  dc_up "$ws" --remove-existing-container
  assert_success "image survives rebuild" dc_exec "$ws" 'docker image inspect postgres:17-alpine'
}

LINT_DEV_DEPS=(eslint @eslint/js typescript-eslint prettier eslint-config-prettier globals)
ESLINT_MARKER='// devcontainer-template: base config'

# dev_deps_of <package.json> — prints devDependency names, one per line.
dev_deps_of() {
  node -e "console.log(Object.keys(require(process.argv[1]).devDependencies || {}).join('\n'))" "$1"
}

assert_has_lint_dev_deps() {
  local deps dep
  deps=$(dev_deps_of "$1/package.json")
  for dep in "${LINT_DEV_DEPS[@]}"; do
    grep -qx -- "$dep" <<<"$deps" || fail "missing devDependency $dep in $1/package.json"
  done
}

assert_no_lint_dev_deps() {
  local deps
  deps=$(dev_deps_of "$1/package.json")
  [ -z "$deps" ] || fail "expected no devDependencies, got: $deps"
}

write_minimal_package_json() {
  printf '{\n  "name": "t",\n  "version": "1.0.0",\n  "private": true,\n  "type": "module"\n}\n' >"$1/package.json"
}

scenario_lint_bootstrap() {
  local ws
  ws=$(make_workspace lint)
  write_minimal_package_json "$ws"
  mkdir -p "$ws/src"
  printf "export const greeting = 'hello';\n" >"$ws/src/index.ts"
  printf 'var unused = 1;\n' >"$ws/src/bad.ts"
  dc_up "$ws"
  assert_file_exists "$ws/eslint.config.mjs"
  assert_file_exists "$ws/.prettierrc.json"
  assert_contains "$ws/eslint.config.mjs" "$ESLINT_MARKER"
  assert_has_lint_dev_deps "$ws"
  assert_file_missing "$ws/pnpm-lock.yaml"
  assert_success "eslint passes on clean file" dc_exec "$ws" 'npx eslint src/index.ts'
  assert_failure "eslint flags bad file" dc_exec "$ws" 'npx eslint src/bad.ts'
  assert_success "prettier check passes" dc_exec "$ws" 'npx prettier --check src/index.ts'
  dc_exec "$ws" 'bash .devcontainer/lint-bootstrap.sh' >"$ws.rerun.log" 2>&1
  assert_contains "$ws.rerun.log" 'lint-bootstrap: dev deps already present'
  assert_not_contains "$ws.rerun.log" 'lint-bootstrap: copied'
}

scenario_existing_config() {
  local ws
  ws=$(make_workspace existing)
  printf '{\n  "name": "t",\n  "private": true,\n  "type": "module",\n  "prettier": { "semi": false }\n}\n' >"$ws/package.json"
  printf '// custom\nexport default [];\n' >"$ws/eslint.config.mjs"
  cp "$ws/eslint.config.mjs" "$ws.eslint.orig"
  dc_up "$ws"
  assert_success "eslint config untouched" cmp -s "$ws/eslint.config.mjs" "$ws.eslint.orig"
  assert_file_missing "$ws/.prettierrc.json"
  assert_no_lint_dev_deps "$ws"
}

scenario_late_package_json() {
  local ws
  ws=$(make_workspace late)
  dc_up "$ws"
  assert_file_missing "$ws/eslint.config.mjs"
  dc_exec "$ws" 'npm init -y >/dev/null && bash .devcontainer/lint-bootstrap.sh'
  assert_file_exists "$ws/eslint.config.mjs"
  assert_file_exists "$ws/.prettierrc.json"
  assert_has_lint_dev_deps "$ws"
}

scenario_pnpm_project() {
  local ws
  ws=$(make_workspace pnpm)
  dc_up "$ws"
  dc_exec "$ws" 'npm init -y >/dev/null && pnpm install && bash .devcontainer/lint-bootstrap.sh' >"$ws.pnpm.log" 2>&1
  assert_contains "$ws.pnpm.log" 'lint-bootstrap: installing dev deps with pnpm'
  assert_file_missing "$ws/package-lock.json"
  assert_has_lint_dev_deps "$ws"
}

# Edge cases share one container: each case is a project dir under /tmp/cases running the bootstrap.
scenario_package_manager_edge_cases() {
  local ws
  ws=$(make_workspace edge)
  dc_up "$ws"
  # shellcheck disable=SC2016 # expanded inside the container
  dc_exec "$ws" '
    set -uo pipefail
    boot="$PWD/.devcontainer/lint-bootstrap.sh"
    fails=0
    check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
    new_case() { rm -rf "/tmp/cases/$1"; mkdir -p "/tmp/cases/$1"; cd "/tmp/cases/$1"; }
    has_dev_dep() { node -e "process.exit(require(\"./package.json\").devDependencies?.[process.argv[1]] ? 0 : 1)" "$1"; }

    new_case yarn_no_ts
    echo "{\"name\":\"y\",\"version\":\"1.0.0\",\"private\":true,\"packageManager\":\"yarn@1.22.22\"}" >package.json
    yarn install >/dev/null 2>&1
    echo "export const a = 1;" >index.js
    bash "$boot" >log 2>&1
    check "yarn: installs with yarn" "grep -q \"with yarn\" log"
    check "yarn: typescript peer installed" "has_dev_dep typescript"
    check "yarn: eslint runs" "npx eslint index.js >/dev/null 2>&1"

    new_case pnpm_field_no_lock
    echo "{\"name\":\"p\",\"version\":\"1.0.0\",\"private\":true,\"packageManager\":\"pnpm@10.0.0\"}" >package.json
    bash "$boot" >log 2>&1
    check "packageManager pnpm: installs with pnpm" "grep -q \"with pnpm\" log"
    check "packageManager pnpm: no package-lock.json" "[ ! -e package-lock.json ]"

    new_case legacy_eslint_key
    echo "{\"name\":\"l\",\"version\":\"1.0.0\",\"private\":true,\"eslintConfig\":{\"root\":true}}" >package.json
    bash "$boot" >log 2>&1
    check "eslintConfig key: eslint config not copied" "[ ! -e eslint.config.mjs ]"
    check "eslintConfig key: eslint not installed" "! has_dev_dep eslint"

    new_case invalid_json
    printf "{ \"name\": \"i\", \"prettier\": {}, }\n" >package.json
    bash "$boot" >log 2>&1; rc=$?
    check "invalid package.json: exits 0" "[ $rc -eq 0 ]"
    check "invalid package.json: says skipping" "grep -q \"invalid package.json\" log"
    check "invalid package.json: nothing copied" "[ ! -e .prettierrc.json ] && [ ! -e eslint.config.mjs ]"

    new_case yarn_workspaces_root
    echo "{\"name\":\"w\",\"version\":\"1.0.0\",\"private\":true,\"workspaces\":[\"packages/*\"],\"packageManager\":\"yarn@1.22.22\"}" >package.json
    yarn install >/dev/null 2>&1
    bash "$boot" >log 2>&1; rc=$?
    check "yarn workspaces root: exits 0" "[ $rc -eq 0 ]"
    check "yarn workspaces root: eslint installed" "has_dev_dep eslint"

    new_case pnpm_workspace_root
    echo "{\"name\":\"pw\",\"version\":\"1.0.0\",\"private\":true,\"packageManager\":\"pnpm@10.0.0\"}" >package.json
    printf "packages:\n  - packages/*\n" >pnpm-workspace.yaml
    bash "$boot" >log 2>&1; rc=$?
    check "pnpm workspace root: exits 0" "[ $rc -eq 0 ]"
    check "pnpm workspace root: eslint installed" "has_dev_dep eslint"

    exit $fails
  ' >"$ws.edge.log" 2>&1 || { cat "$ws.edge.log" >&2; fail "package manager edge cases failed"; }
}

scenario_nested_devcontainer() {
  local ws
  ws=$(make_workspace nested)
  dc_up "$ws"
  dc_exec "$ws" '
    set -euo pipefail
    mkdir -p /tmp/nested/.devcontainer
    echo "{\"image\": \"mcr.microsoft.com/devcontainers/base:bookworm\"}" >/tmp/nested/.devcontainer/devcontainer.json
    devcontainer up --workspace-folder /tmp/nested >/tmp/nested-up.log 2>&1 || { tail -n 30 /tmp/nested-up.log; exit 1; }
    devcontainer exec --workspace-folder /tmp/nested bash -c "test -d /workspaces/nested && echo nested-ok"
  ' >"$ws.nested.log" 2>&1 || { tail -n 30 "$ws.nested.log" >&2; fail "nested devcontainer up/exec failed"; }
  assert_contains "$ws.nested.log" 'nested-ok'
}

all_scenarios() {
  declare -F | awk '{print $3}' | grep '^scenario_'
}

main() {
  local scenarios failed=0 s
  if [ $# -gt 0 ]; then scenarios=("$@"); else mapfile -t scenarios < <(all_scenarios); fi
  for s in "${scenarios[@]}"; do
    echo "RUN  $s"
    set +e
    (
      set -euo pipefail
      "$s"
    )
    local rc=$?
    set -e
    if [ $rc -eq 0 ]; then echo "PASS $s"; else echo "FAIL $s"; failed=$((failed + 1)); fi
  done
  echo "---"
  echo "$(( ${#scenarios[@]} - failed ))/${#scenarios[@]} scenarios passed"
  [ $failed -eq 0 ]
}

main "$@"
