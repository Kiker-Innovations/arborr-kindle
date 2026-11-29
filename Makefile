# arborr-kindle — plugin do KOReader (Lua). Sem dependência além de luajit + luacheck.
.DEFAULT_GOAL := help
.PHONY: help lint test zip install-mac prints

VERSION := $(shell sed -n 's/^Api.VERSION = "\(.*\)"/\1/p' arborr.koplugin/arborr_api.lua)

help: ## Lista os comandos
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
	  awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

lint: ## luacheck (mesma base do KOReader) + invariantes das skills
	luacheck arborr.koplugin spec tools/simulador-kindle --formatter plain
	bun scripts/check-skills.mjs

test: ## Testes da fila e do cliente HTTP (sem KOReader, sem rede)
	luajit spec/run.lua

zip: ## dist/arborr.koplugin-<versão>.zip — o que vai no GitHub Release
	@mkdir -p dist
	rm -f dist/arborr.koplugin-$(VERSION).zip
	zip -qr dist/arborr.koplugin-$(VERSION).zip arborr.koplugin
	@echo "dist/arborr.koplugin-$(VERSION).zip"

install-mac: ## Liga o plugin no KOReader do macOS (extra_plugin_paths) — reinicie o KOReader
	@bash scripts/dev-install-mac.sh

prints: ## Prints do tutorial: KOReader real num Paperwhite simulado + celular (Arborr local no ar)
	tools/simulador-kindle/rodar.sh
	@echo "prints do celular/navegador: tools/simulador-kindle/prints-web.mjs (CODE, TOPIC — ver o cabeçalho)"
