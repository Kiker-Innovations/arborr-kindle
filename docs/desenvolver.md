# Arborr para Kindle — desenvolver

Comandos, testes, simulador e release. Instalação no [README](../README.md).

```bash
make test         # fila offline, cliente HTTP e regras da trilha (luajit, sem KOReader)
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

# Só o navegador (parear + Início → tópico → checklist → status → excluir → ver/ordem de estudo →
# notas → grafo da pasta → conceito → conexões → busca → sem Wi-Fi → apagar do Kindle → continuar
# lendo), prints 30–42, 44–57, 59–65.
# A conta de teste precisa das trilhas de exemplo (`make seed` no backend); o `--preparar` do
# aprovar.py devolve "Fundamentos de Teoria Musical" ao estado do seed e recria o "Rascunho".
ARBORR_TOUR_ONLY=navegador ARBORR_EMAIL=... ARBORR_PASSWORD=... tools/simulador-kindle/rodar.sh

# Outras telas (responsividade): Início, trilha, tópico, grafo (em modo escuro) e conceito, com
# sufixo no nome do print. Versionados: 30/32/34/48/49 com -basic e -pw12; deitado (SIM_W > SIM_H)
# é só conferência.
SIM_W=600 SIM_H=800 SIM_DPI=167 ARBORR_TOUR_TAG=-basic ARBORR_TOUR_ONLY=navegador ... rodar.sh
SIM_W=1264 SIM_H=1680 SIM_DPI=300 ARBORR_TOUR_TAG=-pw12 ARBORR_TOUR_ONLY=navegador ... rodar.sh

# Print 43 (a trilha no web depois do roteiro), com o web local apontando para a mesma API:
WEB=http://localhost:5173 EMAIL=... PASSWORD=... ONLY=navegador TRAIL=/r/<id> \
  node tools/simulador-kindle/prints-web.mjs docs/prints
```

O simulador já pegou bugs que só aparecem no KOReader de verdade: o QR saía minúsculo (sem
largura, o `QRMessage` desenha no tamanho nativo), um `unschedule(nil)` no primeiro grifo e, no
navegador, a lista numerada do markdown cortada à esquerda no Paperwhite 12 (o MuPDF ignora
`<style>` fora do `<head>`; o recuo vai inline na tag).

