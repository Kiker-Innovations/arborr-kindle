#!/usr/bin/env bash
# Aponta o KOReader do macOS para este repo (`extra_plugin_paths`), sem copiar nada: editar o
# plugin e reiniciar o KOReader basta. Uso: make install-mac
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETTINGS="$HOME/Library/Application Support/koreader/settings.reader.lua"
if [ ! -f "$SETTINGS" ]; then
  echo "✗ abra o KOReader uma vez antes (cria $SETTINGS)"; exit 1
fi
if grep -q "extra_plugin_paths" "$SETTINGS"; then
  echo "· extra_plugin_paths já existe em $SETTINGS — confira se inclui $REPO"; exit 0
fi
# settings.reader.lua é uma tabela Lua: insere a chave logo depois do `return {`.
sed -i '' "s|^return {|return {\n    [\"extra_plugin_paths\"] = { \"$REPO\" },|" "$SETTINGS"
echo "✓ extra_plugin_paths → $REPO (reinicie o KOReader)"
