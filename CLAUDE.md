# arborr-kindle — instruções

Plugin do KOReader (`arborr.koplugin/`, Lua 5.1 / LuaJIT) que liga e-readers (Kindle com
KOReader, Kobo, PocketBook, Android) ao Arborr. **Repo público, AGPL-3.0** (a licença do KOReader).

Este repo é **um de cinco**. As regras gerais (REGRAS 1–4, mapa de documentação) moram em
**`arborr-contexts/CLAUDE.md`** — leia lá antes de mudar comportamento. A API é o
`arborr-backend`; a ligação é só HTTP.

## Regras que valem aqui

1. **O contrato é do backend.** Rotas, campos e códigos vêm de `arborr-backend/src/shared/kindle.ts`
   e `src/routes/{devices,books}.ts`. Lua não importa Zod: mudou lá, muda `arborr_api.lua` /
   `arborr_queue.lua` aqui no mesmo dia (e vice-versa).
2. **Nunca ligar o Wi-Fi em segundo plano** (`NetworkMgr:isOnline()` antes de qualquer envio
   automático). Só ação do menu usa `runWhenOnline`.
3. **Nada de segredo no repo.** É público. Só a URL pública da API.
4. **Documentação é parte da entrega**: `README.md` (para quem usa) + skill `arborr-kindle-plugin`.
   **Toda funcionalidade tem tutorial com prints do simulador** (`make prints`,
   `tools/simulador-kindle`) mostrando como acessá-la:
   - `README.md` (raiz): só o tutorial inicial — instalar, conectar (parear) e configurar — com
     prints, e links para `docs/`. Todo o resto mora em `docs/*.md` referenciado pelo README:
     `funcionalidades.md`, `garantias-e-limites.md` (o que nunca faz, limites), `desenvolver.md`
     (testes, simulador, prints, release).
   - `docs/funcionalidades.md`: tutorial de cada funcionalidade (plugin e Arborr web), com os prints
     em `docs/prints/`.
   - Funcionalidade nova ou alterada = passo novo no roteiro (`tutorial.koplugin` ou
     `prints-web.mjs`) + print + seção em `docs/funcionalidades.md`, no mesmo commit. Sem print,
     não está pronta.
5. **Commit sem `Co-Authored-By`** nem menção a IA.
6. **Só duas branches: `develop` e `main`.** Sem `feat/*`, `fix/*` nem `hotfix/*` neste repo: o
   trabalho é commitado direto em `develop` (CI roda no push e no PR); release = PR `develop`→`main`
   + tag anotada `vX.Y.Z` + GitHub Release. A tag tem de bater com `Api.VERSION` (o `release.yml`
   confere e anexa o zip) — e é essa release que o "Atualizar" do Kindle instala, então todo merge em
   `main` é uma entrega para os aparelhos. Detalhe: skill `arborr-gitflow` (contexts).

## Skills (`.claude/skills/`)

| Mexeu em | Skill |
|---|---|
| Plugin (eventos, fila, pareamento, HTTP, UI do KOReader, release) | `arborr-kindle-plugin` |

## Comandos

```bash
make test     # luajit spec/run.lua
make lint     # luacheck + check-skills
make zip      # pacote do release
make help
```
