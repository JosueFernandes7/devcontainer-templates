🇺🇸 [Read in English](README.md)

# Devcontainer Templates

Uma coleção de configurações de [Dev Container](https://containers.dev/) prontas para uso em diferentes linguagens e stacks. Basta copiar a pasta `.devcontainer` relevante para qualquer projeto para ter um ambiente de desenvolvimento consistente e isolado, já com lint, formatação, debug e gerenciamento de dependências configurados.

## Por quê

Configurar um bom ambiente de desenvolvimento do zero toda vez é repetitivo: instalar as extensões certas, configurar linters e formatadores, ligar o type checking, lidar com cache, etc. Este repositório mantém essas configurações em um só lugar para reuso e melhoria contínua.

## Estrutura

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

Cada pasta contém um setup `.devcontainer` independente para aquela linguagem/stack.

## Uso

1. Copie a pasta `.devcontainer` da stack desejada para a raiz do seu projeto:

   ```bash
   cp -r devcontainer-templates/python/.devcontainer ./meu-projeto/
   ```

2. Abra o projeto no VS Code.
3. Execute **Dev Containers: Reopen in Container** (Command Palette).
4. O VS Code vai buildar o container, instalar as extensões e rodar o setup automaticamente.

## Templates Disponíveis

### Python

- Imagem base: `mcr.microsoft.com/devcontainers/python:3.12`
- Lint e formatação via [Ruff](https://docs.astral.sh/ruff/) (format on save, auto-fix, organização de imports)
- Type checking via Pylance (modo `basic`)
- Debug via `debugpy`
- Instala automaticamente dependências de `requirements.txt` ou `pyproject.toml` se existirem
- Cache do pip persistido via volume Docker

### Node

- Imagem base: `mcr.microsoft.com/devcontainers/typescript-node:24-bookworm` (Node 24 LTS, TypeScript, npm; pnpm e yarn via corepack)
- **Docker-in-Docker**: o container roda seu próprio daemon Docker, então `docker`, `docker compose` e até devcontainers aninhados funcionam sem configuração
  - Portas publicadas pelo `docker compose` respondem em `localhost` dentro do devcontainer (ex.: Postgres em `localhost:5432`)
  - Exige container privilegiado (a feature cuida disso)
  - Cache de imagens persistido por projeto no volume `dind-var-lib-docker-<id>`, rebuilds não baixam as imagens de novo
- [`@devcontainers/cli`](https://github.com/devcontainers/cli) instalado globalmente: rode `devcontainer up` de outro projeto lá de dentro
- ESLint + Prettier: integração no editor (format on save, fix do ESLint ao salvar) e um **bootstrap de config base**, veja abaixo
- Portas 3000 (Nest/Express/Next) e 5173 (Vite) encaminhadas
- Instala dependências com o gerenciador do projeto (`pnpm-lock.yaml` → pnpm, `yarn.lock` → yarn, senão npm)
- Caches do npm/pnpm persistidos no volume `node-pkg-cache`

**Bootstrap de lint** (`.devcontainer/lint-bootstrap.sh`, roda a cada start do container):

- Não faz nada enquanto o projeto não tiver `package.json`, então `nest new .` / `npm create vite@latest .` rodam numa pasta limpa e mantêm as próprias configs.
- Sem config de ESLint (`eslint.config.*`, `.eslintrc*`), copia um `eslint.config.mjs` base (JS + typescript-eslint + compatibilidade com Prettier).
- Sem config de Prettier (`.prettierrc*`, `prettier.config.*`, chave `"prettier"` no `package.json`), copia um `.prettierrc.json` base.
- Instala os pacotes que essas configs copiadas precisam (`eslint`, `@eslint/js`, `typescript-eslint`, `typescript` na faixa suportada pelo typescript-eslint, `eslint-config-prettier`, `globals`, `prettier`) se estiverem faltando.
- **Nunca sobrescreve** config existente. Depois de copiados, os arquivos são do projeto: edite à vontade (plugins de React/Nest, regras). Para não usar, tenha sua própria config antes de abrir o container.
- Para rodar manualmente: `bash .devcontainer/lint-bootstrap.sh`.

**Exemplo com Postgres**: `node/examples/compose-postgres/docker-compose.yml`

```bash
docker compose -f examples/compose-postgres/docker-compose.yml up -d --wait
# DATABASE_URL=postgres://app:app@localhost:5432/app
```

### Go *(planejado)*

### Rust *(planejado)*

## Requisitos

- [Docker](https://docs.docker.com/get-docker/) (ou Docker Engine no Linux/WSL)
- [VS Code](https://code.visualstudio.com/) com a extensão [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)

## Desenvolvimento

Ative o hook de pre-commit do repo uma vez por clone:

```bash
git config core.hooksPath .githooks
```

Ele roda `shellcheck` (via Docker), valida todos os `devcontainer.json` e, quando o commit mexe em `node/` ou `scripts/`, os smoke tests do Node. Para rodar direto (Docker precisa estar rodando; leva alguns minutos):

```bash
scripts/test-node.sh                                  # todos os cenários
scripts/test-node.sh scenario_docker_compose          # um cenário
KEEP=1 scripts/test-node.sh scenario_lint_bootstrap   # mantém os containers para debug
```

## Contribuindo

Ao adicionar um novo template:

- Mantenha minimalista e genérico — evite suposições específicas de projeto.
- Documente configurações não óbvias neste README.
- Teste se o container builda corretamente e se o `postCreateCommand` não falha em projetos sem arquivos de dependência.

## Licença

MIT
