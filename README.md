🇧🇷 [Leia em Português](README.pt-BR.md)

# Devcontainer Templates

A collection of ready-to-use [Dev Container](https://containers.dev/) configurations for different languages and stacks. Drop the relevant `.devcontainer` folder into any project to get a consistent, isolated development environment with linting, formatting, debugging, and dependency management already set up.

## Why

Setting up a good dev environment from scratch every time is repetitive: installing the right extensions, configuring linters and formatters, wiring up type checking, handling caching, etc. This repo keeps those setups in one place so they can be reused and improved over time.

## Structure

```
devcontainer-templates/
├── python/
│   └── .devcontainer/
│       └── devcontainer.json
├── node/
│   ├── .devcontainer/
│   │   ├── devcontainer.json
│   │   ├── post-create.sh
│   │   ├── lint-bootstrap.sh
│   │   └── lint/            # base ESLint/Prettier configs
│   └── examples/
│       └── compose-postgres/
├── go/
│   └── .devcontainer/
│       └── devcontainer.json
└── ...
```

Each folder contains a self-contained `.devcontainer` setup for that language/stack.

## Usage

1. Copy the `.devcontainer` folder from the stack you need into your project root:

   ```bash
   cp -r devcontainer-templates/python/.devcontainer ./my-project/
   ```

2. Open the project in VS Code.
3. Run **Dev Containers: Reopen in Container** (Command Palette).
4. VS Code will build the container, install extensions, and run the setup command automatically.

## Available Templates

### Python

- Base image: `mcr.microsoft.com/devcontainers/python:3.12`
- Linting & formatting via [Ruff](https://docs.astral.sh/ruff/) (format on save, auto-fix, import sorting)
- Type checking via Pylance (`basic` mode)
- Debugging via `debugpy`
- Auto-installs `requirements.txt` or `pyproject.toml` dependencies if present
- Pip cache persisted via Docker volume

### Node

- Base image: `mcr.microsoft.com/devcontainers/typescript-node:24-bookworm` (Node 24 LTS, TypeScript, npm; pnpm and yarn via corepack)
- **Docker-in-Docker**: the container runs its own Docker daemon, so `docker`, `docker compose` and even nested devcontainers work out of the box
  - Ports published by `docker compose` answer on `localhost` inside the devcontainer (e.g. Postgres at `localhost:5432`)
  - Requires a privileged container (handled by the feature)
  - Image cache persisted per project in the `dind-var-lib-docker-<id>` volume, so rebuilds don't re-download images
- [`@devcontainers/cli`](https://github.com/devcontainers/cli) installed globally: run `devcontainer up` for another project from inside
- ESLint + Prettier: editor integration (format on save, ESLint fix on save) plus a **base config bootstrap**, see below
- Ports 3000 (Nest/Express/Next) and 5173 (Vite) forwarded
- Auto-installs dependencies with the project's package manager (`pnpm-lock.yaml` → pnpm, `yarn.lock` → yarn, else npm)
- npm/pnpm caches persisted via the `node-pkg-cache` volume

**Lint bootstrap** (`.devcontainer/lint-bootstrap.sh`, runs on every container start):

- Does nothing until the project has a `package.json`, so `nest new .` / `npm create vite@latest .` run on a clean folder and keep their own configs.
- If there is no ESLint config (`eslint.config.*`, `.eslintrc*`), copies a base `eslint.config.mjs` (JS + typescript-eslint + Prettier compat).
- If there is no Prettier config (`.prettierrc*`, `prettier.config.*`, `"prettier"` key in `package.json`), copies a base `.prettierrc.json`.
- Installs the packages those copied configs need (`eslint`, `@eslint/js`, `typescript-eslint`, `typescript` in the range typescript-eslint supports, `eslint-config-prettier`, `globals`, `prettier`) if they are missing.
- **Never overwrites** an existing config. Once copied, the files belong to your project: edit them freely (add React/Nest plugins, change rules). To opt out, add your own config before opening the container.
- Run it manually any time: `bash .devcontainer/lint-bootstrap.sh`.

**Postgres example**: `node/examples/compose-postgres/docker-compose.yml`

```bash
docker compose -f examples/compose-postgres/docker-compose.yml up -d --wait
# DATABASE_URL=postgres://app:app@localhost:5432/app
```

### Go *(planned)*

### Rust *(planned)*

## Requirements

- [Docker](https://docs.docker.com/get-docker/) (or Docker Engine on Linux/WSL)
- [VS Code](https://code.visualstudio.com/) with the [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)

## Development

Enable the repo's pre-commit hook once per clone:

```bash
git config core.hooksPath .githooks
```

It runs `shellcheck` (via Docker), validates every `devcontainer.json`, and, when the commit touches `node/` or `scripts/`, the Node smoke tests. You can run them directly (Docker must be running; takes a few minutes):

```bash
scripts/test-node.sh                                  # all scenarios
scripts/test-node.sh scenario_docker_compose          # one scenario
KEEP=1 scripts/test-node.sh scenario_lint_bootstrap   # keep containers for debugging
```

## Contributing

When adding a new template:

- Keep it minimal and generic — avoid project-specific assumptions.
- Document any non-obvious settings in this README.
- Test that the container builds cleanly and the `postCreateCommand` doesn't fail on a project with no dependency files.

## License

MIT
