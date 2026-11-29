---
name: arborr-kindle-plugin
description: >-
  Como o plugin do KOReader do Arborr (`arborr.koplugin`, Lua/LuaJIT) funciona e como mexer nele
  sem quebrar o aparelho de ninguém: módulos (main, arborr_api, arborr_queue), eventos do KOReader
  que ele escuta, login do aparelho (RFC 8628, device_token não rotativo → JWT com `did`), fila
  offline idempotente, tempo de leitura, vínculo livro ↔ tópico, contrato com o backend, testes
  sem KOReader, emulador e release por tag. Consulte ao mexer em qualquer arquivo deste repo, ao
  mudar `src/shared/kindle.ts` ou as rotas `/api/devices`, `/api/books` e `/kosync` do backend, e
  antes de publicar uma versão do plugin.
when_to_use: >-
  "o plugin não aparece no KOReader", "pareamento do Kindle", "a fila não esvazia", "destaque não
  chegou", "tempo de leitura errado", "concluir tópico pelo Kindle", "lançar versão do plugin",
  "testar no emulador", "o JSON foi como objeto", "rapidjson null", "Wi-Fi do Kindle".
---

# arborr-kindle — plugin do KOReader

## Invariantes (não quebre)

1. **Nunca ligar o Wi-Fi em segundo plano.** Envio automático só com `NetworkMgr:isOnline()`
   verdadeiro (ao fechar o livro, suspender, reconectar, 15 s depois de destacar). `runWhenOnline`
   só em ação do menu — é o padrão de kosync, Hardcover e koNotes, e é o que a bateria agradece.
2. **Contrato espelhado à mão.** Fonte: `arborr-backend/src/shared/kindle.ts` (limites 50 itens /
   500 destaques por item, campos do `bookSyncItem`) e as rotas. O guard do backend só deixa o
   token de aparelho chegar a `DEVICE_ROUTES` — rota nova que o plugin precise entra lá também.
3. **Lista vazia não vai no JSON.** O rapidjson codifica `{}` vazio como OBJETO; o Zod espera
   array e recusa o lote. A fila omite `highlights`/`readingByDay` vazios (vale o default do Zod).
   `null` do JSON chega como `rapidjson.null`, não `nil`: use `api:isnull(v)`. E **nunca persista uma
   view crua**: o `LuaSettings` grava o `null` como `["link"] = ,` (Lua inválido) e o `arborr.lua`
   não abre mais — passe por `api:plain(v)` antes de guardar (achado rodando o KOReader de verdade).
4. **Módulos `arborr_*`.** `package.loaded` é global no KOReader; `require("api")` colidiria com
   outro plugin. Todo `require` no topo do arquivo (o loader só põe a pasta no `package.path`
   enquanto carrega o `main.lua`).
5. **Repo público.** Nenhum segredo, nenhuma URL interna. Só `https://api.arborr.com.br`.
6. **`UIManager:unschedule(nil)` é assert** no KOReader em modo debug: crie a tarefa antes de
   desagendar. **`QRMessage` sem `width`/`height` desenha o QR no tamanho nativo** (ilegível):
   sempre passe ~80% do lado menor da tela.
7. **Sem KPM.** O repositório oficial do KPM recusa plugins de KOReader
   (KindleModding/repo#4); instalação é por USB ou pelo plugin AppStore (tópico `koreader-plugin`).
   Não abra PR lá.

## Módulos

| Arquivo | Papel | Testável sem KOReader |
|---|---|---|
| `arborr.koplugin/_meta.lua` | nome e descrição no gerenciador de plugins | — |
| `arborr.koplugin/main.lua` | `WidgetContainer`: menu (`sorting_hint = "tools"`), eventos, diálogos | só a sintaxe |
| `arborr.koplugin/arborr_api.lua` | HTTP (`socket.http` + `ltn12` + `socketutil`), JSON, troca de token, pareamento | sim (`request`/`json` injetáveis) |
| `arborr.koplugin/arborr_queue.lua` | fila offline pura: `put`, `batch`, `ack`, `drop`, `pending` | sim |
| `arborr.koplugin/arborr_update.lua` | atualização sem cabo: `newer`, `fromRelease`, `install` (troca atômica com rollback) | sim (`deps` injetadas) |

Estado em `DataStorage:getSettingsDir()/arborr.lua` (`LuaSettings`): `cfg` (servidor, tokens),
`queue`, `reading` (segundos por livro por dia, 30 dias), `books` (última view do servidor por
`docHash`: id e vínculo), `synced` (carimbo do último destaque já enfileirado por livro).

## Login do aparelho

`POST /api/devices/code` → diálogo com código + "Mostrar QR" (`QRMessage` com
`verification_uri_complete`) → `UIManager:scheduleIn(interval)` consultando `/api/devices/token`
(`authorization_pending` segue; `slow_down` soma 5 s para sempre; `access_denied`/`expired_token`
encerram). O `device_token` NÃO rotaciona e é trocado em `/api/devices/session` por JWT de 15 min
(`access_exp` com 60 s de folga — relógio do Kindle erra). 401 numa chamada → troca de novo uma vez;
401 na troca → aparelho revogado, `forget()` apaga os tokens (a fila fica).

## Fila e sincronização

- `collect()` (sem rede): conta o tempo, monta o item do livro aberto (título/autor de `doc_props`,
  `percent` de `paging`/`rolling:getLastPercent()`, capítulo de `toc:getTocTitleByPage`, destaques de
  `ui.annotation.annotations` com `drawer` e carimbo `datetime_updated|datetime` > `synced[hash]`) e
  faz `Queue.put`. A marca `synced` avança AO ENFILEIRAR — a fila é persistente.
- **Apagados**: `known[hash]` guarda as chaves (`pos|texto`) da última coleta; `Queue.removed`
  devolve as que sumiram e elas vão em `deleted` (o servidor recalcula a chave e apaga só o que veio
  do KOReader). Primeira coleta de um livro (`known` vazio) não apaga nada. Desfazer (recriar o mesmo
  trecho) tira da lista de apagados. Destaque só com nota (sem texto) não é rastreado.
- `drain()`: até 20 lotes. 2xx → `ack` (tira exatamente a fotografia mandada; nota editada durante
  a requisição é outra tabela e fica) e guarda a view do livro. 4xx de validação → `drop` + log
  (senão travaria a fila para sempre). Rede/5xx/401/429 → para e tenta depois.
- Idempotente nas duas pontas: servidor faz upsert por `{ bookId, sha256(pos|texto) }` e `$max` no
  total do dia. Reenviar nunca duplica.
- `docHash` = `partial_md5_checksum` do KOReader (o mesmo `document` do KOSync), então plugin e
  "Progress sync" nativo caem no mesmo livro no Arborr.

## Tempo de leitura

Intervalo entre viradas de página (`onPageUpdate`) até 300 s conta; acima disso é aparelho parado.
`onSuspend` fecha a conta e pausa; `onResume` reinicia. Dia = `os.date("%Y-%m-%d")` local.
Limite conhecido: dois aparelhos no mesmo livro no mesmo dia → vale o maior total.

## Tópico do livro e fim do livro

`books[hash].link` vem do servidor já resolvido (`roadmapTitle`, `nodeLabel`, `canComplete`). Sem
vínculo: `GET /api/books/:id/suggestions` → botões para vincular. `onEndOfBook` com `canComplete`
→ `ConfirmBox` (1 s depois, por cima do diálogo de fim de livro do KOReader) → `POST
/api/roadmaps/:rid/resources/:id/check` com `{ checked: true }`. O servidor revalida a ordem do
checklist; a mensagem de recusa dele aparece como veio.

## Testes e emulador

- `make test` = `luajit spec/run.lua`: asserts puros, servidor e JSON falsos (sem luarocks, sem
  busted — é o que o CI tem com `apt install luajit lua-check`). Teste novo vai no mesmo arquivo.
- `make lint` = `luacheck` (`std = "luajit"`, globais do KOReader) + `check-skills.mjs`.
- **Simulador (`tools/simulador-kindle/`, `make prints`)**: KOReader OFICIAL (build Linux da versão
  fixada) num container com a tela do Paperwhite 10ª geração (`EMULATE_READER_W/H/DPI`,
  `EMULATE_BB_TYPE=BB8`), `SDL_VIDEODRIVER=dummy`, pt_BR, `color_rendering = false` e um user patch
  que tira os atalhos de teclado (Paperwhite não tem). O `tutorial.koplugin` (só do simulador, liga
  com `ARBORR_TOUR=1`) executa os passos e salva prints com `Screen:shot`; `aprovar.py` faz o papel
  do celular; `prints-web.mjs` (Playwright) tira os do Arborr web. Rodar com o Arborr local e conta
  de teste. Cuidado: cada rodada pede 1 código e o limite é 10/15 min por IP. O livro de exemplo
  (`livro.py`, Dom Casmurro, domínio público) sai byte a byte igual — mesmo `docHash` toda vez.
  `aprovar.py --preparar` zera livros/aparelhos da conta e desmarca o recurso do livro antes de cada
  rodada (senão o fim de livro e a sugestão de tópico não aparecem). O roteiro tem 3 fases:
  biblioteca (01–06, 17), leitor (07–13, 18, 21, 22) e EPUB da trilha (19, 20, 23, liga com
  `ARBORR_TOUR_TRAIL`); web 14–16 e 24–29. REGRA (CLAUDE.md §4): toda funcionalidade tem passo no
  roteiro + print + seção em `docs/funcionalidades.md`; o `README.md` raiz só tem instalar/parear/
  configurar com prints e linka `docs/funcionalidades.md`.
  Achou dois bugs que teste puro não pega: QR minúsculo e `unschedule(nil)`.
- Emulador com tela: KOReader do macOS/Linux, `make install-mac` (põe o repo em
  `extra_plugin_paths`), menu Arborr › Servidor → `http://localhost:3001`. Sem hot reload.

## Atualização sem cabo

- `Update.LATEST_URL` = API de `releases/latest` deste repo (sem token; 60 req/h por IP). Checagem em
  segundo plano no máximo a cada 24 h (`cfg.update.checked_at`), só com rede já ligada (abrir livro,
  reconectar); avisa uma vez por versão (`cfg.update.notified`).
- Menu: "Atualizar Arborr (atual → nova)" com as notas da release, ou "Procurar atualização".
- Instala: baixa o asset `arborr.koplugin-X.Y.Z.zip` (o `socket.http` do KOReader segue o
  redirecionamento HTTPS do GitHub), extrai com `ffi/archiver` em `<plugin>.new`, confere `_meta.lua`
  e `main.lua`, recusa caminho com `..`, renomeia `<plugin>` → `.old`, `.new` → `<plugin>`, apaga
  `.old`; falha = volta a `.old`. `self.path` é a pasta do plugin. Depois, `askForRestart`.
- **Consequência para release**: todo `main` + tag vira atualização oferecida a todo Kindle. Nunca
  publique release com `_meta.lua`/`main.lua` fora de `arborr.koplugin/` no zip (o `make zip` garante).
- Testado contra o GitHub real com as libs do KOReader (consulta, redirect, Archiver, troca).

## Release

1. Suba `Api.VERSION` em `arborr_api.lua` (semver) — é por ela que o aparelho decide se atualiza.
2. **Só `develop` e `main`**: commit direto em `develop`, PR `develop` → `main`, tag anotada `vX.Y.Z`
   no merge commit, `gh release create vX.Y.Z --verify-tag`.
3. O `release.yml` confere tag == `Api.VERSION` e anexa `arborr.koplugin-X.Y.Z.zip`. O link
   "plugin do Arborr" da tela Kindle aponta para `releases/latest`.
