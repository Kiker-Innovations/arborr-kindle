#!/usr/bin/env bash
# Simulador de Kindle Paperwhite 10ª geração (tela 1072×1448, 300 ppi, tons de cinza) rodando o
# KOReader DE VERDADE (build Linux oficial) num container, com o plugin deste repo. Executa o
# roteiro do tutorial e salva os prints em docs/prints/.
#
# Precisa: docker, python3 e o Arborr local no ar (backend; o QR mostra o APP_URL dele).
# Uso:
#   ARBORR_EMAIL=voce@exemplo.com ARBORR_PASSWORD=... tools/simulador-kindle/rodar.sh
# Variáveis: ARBORR_API (padrão http://127.0.0.1:3101), KOREADER_VERSION (padrão v2026.07.1).
#   ARBORR_TOUR_ONLY=navegador  só parear + navegador (pastas → tópico → ações), sem a fase do livro.
#   SIM_W/SIM_H/SIM_DPI + ARBORR_TOUR_TAG  outra tela (ex.: Kindle Basic 600×800 167 ppi, tag
#   "-basic"): prints com sufixo, só Início/trilha/tópico — conferir responsividade.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
VERSION="${KOREADER_VERSION:-v2026.07.1}"
API="${ARBORR_API:-http://127.0.0.1:3101}"
case "$(uname -m)" in arm64|aarch64) ARCH=arm64 ;; *) ARCH=x86_64 ;; esac
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/arborr-kindle-sim"
KO="$CACHE/koreader-$VERSION-$ARCH"

if [ ! -x "$KO/lib/koreader/luajit" ]; then
  mkdir -p "$KO"
  echo "· baixando KOReader $VERSION ($ARCH)"
  curl -fsSL "https://github.com/koreader/koreader/releases/download/$VERSION/koreader-linux-$ARCH-$VERSION.tar.xz" \
    | tar -xJ -C "$KO"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/home/settings" "$WORK/home/patches" "$WORK/books" "$WORK/out"
# Paperwhite não tem teclado: sem isto o emulador desenha atalhos de tecla (Q, W…) nas listas.
echo 'require("device").hasKeyboard = function() return false end; require("ui/widget/menu").is_enable_shortcut = false' \
  > "$WORK/home/patches/2-paperwhite-sem-teclado.lua"
python3 "$HERE/livro.py" "$WORK/books/dom-casmurro.epub"

# Configuração de um KOReader recém-instalado, em português, com o plugin do repo e o roteiro.
cat > "$WORK/home/settings.reader.lua" <<LUA
return {
    ["language"] = "pt_BR",
    ["home_dir"] = "/books",
    ["lastdir"] = "/books",
    ["quickstart_shown_version"] = 9999999999,
    ["color_rendering"] = false,
    ["extra_plugin_paths"] = { "/plugins", "/tour" },
}
LUA
# Só no simulador: o servidor aponta para o Arborr local (no Kindle, o padrão é api.arborr.com.br).
API_FROM_DOCKER="${API/127.0.0.1/host.docker.internal}"
API_FROM_DOCKER="${API_FROM_DOCKER/localhost/host.docker.internal}"
printf 'return {\n    ["cfg"] = { ["base_url"] = "%s" },\n}\n' "$API_FROM_DOCKER" > "$WORK/home/settings/arborr.lua"

python3 "$HERE/aprovar.py" --preparar "$API"
python3 "$HERE/aprovar.py" "$WORK/out" "$API" &
APPROVER=$!

docker run --rm \
  -v "$KO/lib/koreader":/ko:ro \
  -v "$REPO":/plugins:ro \
  -v "$HERE":/tour:ro \
  -v "$WORK/home":/kohome \
  -v "$WORK/books":/books \
  -v "$WORK/out":/out \
  -e KO_HOME=/kohome -e ARBORR_TOUR=1 -e LC_ALL=C.UTF-8 \
  -e ARBORR_TOUR_ONLY="${ARBORR_TOUR_ONLY:-}" -e ARBORR_TOUR_TAG="${ARBORR_TOUR_TAG:-}" \
  -e SDL_VIDEODRIVER=dummy -e EMULATE_READER_W="${SIM_W:-1072}" -e EMULATE_READER_H="${SIM_H:-1448}" \
  -e EMULATE_READER_DPI="${SIM_DPI:-300}" -e EMULATE_BB_TYPE=BB8 \
  debian:bookworm-slim sh -c 'cp -r /ko /tmp/ko && cd /tmp/ko && timeout 420 ./reader.lua -d' \
  > "$WORK/koreader.log" 2>&1 || true

wait "$APPROVER" || true
cp "$WORK/koreader.log" "$CACHE/ultimo.log"   # log da última execução, para depurar o roteiro
if [ ! -f "$WORK/out/done" ]; then
  grep -E "TOUR|ERROR|attempt to|traceback" "$WORK/koreader.log" | tail -30
  echo "✗ roteiro não terminou (log acima)"; exit 1
fi
mkdir -p "$REPO/docs/prints"
cp "$WORK/out/"*.png "$REPO/docs/prints/"
echo "✓ $(ls "$WORK/out/"*.png | wc -l | tr -d ' ') prints em docs/prints/"
