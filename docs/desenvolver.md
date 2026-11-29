# Arborr para Kindle — desenvolver

Comandos, testes, simulador e release. Instalação no [README](../README.md).

```bash
make test         # fila offline e cliente HTTP (luajit, sem KOReader)
make lint         # luacheck + invariantes das skills
make zip          # dist/arborr.koplugin-<versão>.zip
make install-mac  # aponta o KOReader do macOS para este repo (extra_plugin_paths)
```

Roteiro no emulador (KOReader para macOS/Linux, mesmo código do Kindle):

1. `make up` no workspace do Arborr (API em `http://localhost:3001`, web em `:5173`).
2. `make install-mac`, abra o KOReader, Ferramentas › Arborr › **Servidor** →
   `http://localhost:3001`.
3. Parear: o QR aponta para `APP_URL/dispositivo` do backend local.
4. Abra um EPUB com o mesmo título de um recurso livro da trilha de exemplo, destaque um trecho,
   feche o livro e confira "Do Kindle" no tópico.

Logs: `crash.log` na pasta do KOReader (linhas `Arborr:`).

## Como os prints foram feitos

`tools/simulador-kindle/` roda o **KOReader oficial** (build Linux da versão fixada) num container,
com a tela do Paperwhite 10ª geração (1072×1448, 300 ppi, tons de cinza, sem teclado), em
português, com este plugin. Um plugin-roteiro (`tutorial.koplugin`, só do simulador) executa os
passos do tutorial e salva cada tela com o print do próprio KOReader; um "celular" aprova o
pareamento pela API. Os prints do celular/navegador saem do Arborr web com Playwright.

```bash
# Arborr local no ar (API + web) e uma conta de teste:
ARBORR_EMAIL=... ARBORR_PASSWORD=... make prints
```

O simulador já pegou dois bugs que só aparecem no KOReader de verdade: o QR saía minúsculo (sem
largura, o `QRMessage` desenha no tamanho nativo) e um `unschedule(nil)` no primeiro grifo.

