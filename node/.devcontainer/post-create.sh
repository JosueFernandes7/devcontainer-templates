#!/usr/bin/env bash
# One-time setup after the container is created. Idempotent and safe on empty projects.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=lib/package-manager.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/package-manager.sh"

fix_cache_ownership() {
  # Named volumes are created root-owned on first mount.
  sudo chown -R "$(id -u):$(id -g)" "$HOME/.cache"
}

enable_corepack() {
  sudo corepack enable
  # Keep the pnpm store on the persisted cache volume.
  pnpm config set store-dir "$HOME/.cache/pnpm" --global
}

install_devcontainer_cli() {
  npm install -g @devcontainers/cli@0
}

install_project_deps() {
  if [ ! -f package.json ]; then
    echo "post-create: no package.json, skipping dependency install"
    return 0
  fi
  local pm
  pm=$(detect_package_manager)
  echo "post-create: installing dependencies with $pm"
  require_package_manager "$pm" || { echo "post-create: skipping dependency install"; return 0; }
  "$pm" install
}

main() {
  fix_cache_ownership
  enable_corepack
  install_devcontainer_cli
  install_project_deps
}

main "$@"
