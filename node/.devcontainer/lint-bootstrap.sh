#!/usr/bin/env bash
# Runs on every container start. Gives projects without their own ESLint/Prettier config the
# template's base config, and makes sure the packages those configs need are installed.
# Never touches configs the project already owns.
set -euo pipefail

DEVCONTAINER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_DIR="$DEVCONTAINER_DIR/lint"
# shellcheck source-path=SCRIPTDIR source=lib/package-manager.sh
source "$DEVCONTAINER_DIR/lib/package-manager.sh"
ESLINT_MARKER='// devcontainer-template: base config'
ESLINT_DEPS=(eslint @eslint/js typescript-eslint typescript eslint-config-prettier globals)
PRETTIER_DEPS=(prettier)

say() { echo "lint-bootstrap: $*"; }

has_any_file() {
  local pattern
  for pattern in "$@"; do
    compgen -G "$pattern" >/dev/null && return 0
  done
  return 1
}

has_package_json_key() {
  node -e 'process.exit(require("./package.json")[process.argv[1]] === undefined ? 1 : 0)' "$1"
}

has_eslint_config() {
  has_any_file 'eslint.config.*' '.eslintrc*' && return 0
  has_package_json_key eslintConfig
}

has_prettier_config() {
  has_any_file '.prettierrc' '.prettierrc.*' 'prettier.config.*' && return 0
  has_package_json_key prettier
}

package_json_is_valid() {
  node -e 'JSON.parse(require("fs").readFileSync("package.json", "utf8"))' 2>/dev/null
}

# Workspace roots need an explicit flag to accept root-level dev deps.
workspace_root_flag() {
  case "$1" in
    pnpm) [ -f pnpm-workspace.yaml ] && echo -w ;;
    yarn) [[ "$(yarn --version)" == 1.* ]] && has_package_json_key workspaces && echo -W ;;
  esac
  return 0
}

# copy_if_missing <template file> <has-config function>
copy_if_missing() {
  local file=$1 has_config=$2
  if "$has_config"; then
    say "skipped $file (project config found)"
  else
    cp "$TEMPLATE_DIR/$file" "./$file"
    say "copied $file"
  fi
}

eslint_config_is_template_owned() {
  [ -f eslint.config.mjs ] && [ "$(head -n 1 eslint.config.mjs)" = "$ESLINT_MARKER" ]
}

prettier_config_is_template_owned() {
  [ -f .prettierrc.json ] && cmp -s .prettierrc.json "$TEMPLATE_DIR/.prettierrc.json"
}

# Prints the given packages that package.json does not declare in (dev)dependencies.
missing_packages() {
  node -e '
    const pkg = require("./package.json");
    const declared = { ...pkg.dependencies, ...pkg.devDependencies };
    const missing = process.argv.slice(1).filter((name) => !(name in declared));
    if (missing.length) console.log(missing.join("\n"));
  ' "$@"
}

# Pins typescript to the range typescript-eslint supports: the latest TypeScript may be newer
# than typescript-eslint allows, and yarn doesn't resolve peers for us.
with_compatible_typescript() {
  local pkg range
  for pkg in "$@"; do
    if [ "$pkg" = typescript ]; then
      range=$(npm view typescript-eslint@latest peerDependencies.typescript)
      echo "typescript@$range"
    else
      echo "$pkg"
    fi
  done
}

install_dev_deps() {
  local pm pkgs
  pm=$(detect_package_manager)
  mapfile -t pkgs < <(with_compatible_typescript "$@")
  set -- "${pkgs[@]}"
  say "installing dev deps with $pm: $*"
  require_package_manager "$pm"
  case "$pm" in
    npm) npm install --save-dev "$@" ;;
    bun) bun add -d "$@" ;;
    *)
      local flag
      flag=$(workspace_root_flag "$pm")
      "$pm" add -D ${flag:+"$flag"} "$@"
      ;;
  esac
}

ensure_lint_dev_deps() {
  local wanted=() missing
  eslint_config_is_template_owned && wanted+=("${ESLINT_DEPS[@]}")
  prettier_config_is_template_owned && wanted+=("${PRETTIER_DEPS[@]}")
  if [ ${#wanted[@]} -eq 0 ]; then
    say "no template-owned config, leaving dependencies alone"
    return 0
  fi
  mapfile -t missing < <(missing_packages "${wanted[@]}")
  if [ ${#missing[@]} -eq 0 ]; then
    say "dev deps already present"
    return 0
  fi
  install_dev_deps "${missing[@]}"
}

main() {
  if [ ! -f package.json ]; then
    say "no package.json, nothing to do"
    return 0
  fi
  if ! package_json_is_valid; then
    say "invalid package.json, skipping (fix it and run: bash .devcontainer/lint-bootstrap.sh)"
    return 0
  fi
  copy_if_missing eslint.config.mjs has_eslint_config
  copy_if_missing .prettierrc.json has_prettier_config
  ensure_lint_dev_deps
}

main "$@"
