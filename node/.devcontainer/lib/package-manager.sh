#!/usr/bin/env bash
# Shared by post-create.sh and lint-bootstrap.sh. Run from the project root.

# Prints npm|pnpm|yarn|bun. The "packageManager" field wins over lockfiles because a fresh
# project may declare its manager before any lockfile exists.
detect_package_manager() {
  local declared
  declared=$(node -p 'require("./package.json").packageManager || ""' 2>/dev/null || true)
  case "$declared" in
    pnpm@*) echo pnpm; return ;;
    yarn@*) echo yarn; return ;;
    bun@*) echo bun; return ;;
    npm@*) echo npm; return ;;
  esac
  if [ -f pnpm-lock.yaml ]; then
    echo pnpm
  elif [ -f yarn.lock ]; then
    echo yarn
  elif [ -f bun.lock ] || [ -f bun.lockb ]; then
    echo bun
  else
    echo npm
  fi
}

# Fails (with a message) when the package manager binary isn't available, e.g. bun isn't in the image.
require_package_manager() {
  command -v "$1" >/dev/null 2>&1 || { echo "$1 is not installed in this container" >&2; return 1; }
}
