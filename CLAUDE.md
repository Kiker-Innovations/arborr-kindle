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
5. **Commit sem `Co-Authored-By`** nem menção a IA. Gitflow: skill `arborr-gitflow` (contexts) —
   feature de `develop`, PR para `develop`; release = PR `develop`→`main` + tag `vX.Y.Z` (a tag
   tem de bater com `Api.VERSION`; o `release.yml` anexa o zip).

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
