-- Mesma base do KOReader (`std = "luajit"`, globais dele). Plugin roda dentro do KOReader.
std = "luajit"
unused_args = false
self = false
globals = { "G_reader_settings", "G_defaults" }
max_line_length = 140
-- Roteiro do simulador: guarda o estado entre a biblioteca e o leitor em globais de propósito.
files["tools/simulador-kindle/tutorial.koplugin/main.lua"] = { globals = { "ARBORR_TOUR_STARTED", "ARBORR_TOUR_READER", "ARBORR_TOUR_TRAIL" } }
