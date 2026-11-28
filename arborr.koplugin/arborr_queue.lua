--[[--
Fila offline do Arborr: o que o aparelho ainda não conseguiu mandar.

Módulo PURO (sem KOReader, sem rede): recebe e devolve tabelas, e é por isso que tem teste
(`spec/run.lua`). Quem chama guarda o estado em `LuaSettings` e decide quando mandar.

Uma entrada por livro (`docHash`), coalescida: destaques por chave (`pos|texto`), progresso
"último vence", tempo de leitura como TOTAL acumulado do dia (o servidor grava com `$max`, então
reenviar nunca soma duas vezes). O servidor também é idempotente nos destaques — perder o
"ok" de uma resposta e mandar de novo não duplica nada.
]]

local Queue = {}

--- Máximos do `POST /api/books/sync` (iguais ao `src/shared/kindle.ts` do backend).
Queue.MAX_ITEMS = 50
Queue.MAX_HIGHLIGHTS = 500

local function count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

--- Chave de um destaque na fila: mesma posição + mesmo texto = mesmo destaque.
function Queue.key(h)
    return (h.pos or "") .. "|" .. (h.text or "")
end

local function isEmpty(e)
    return e.progress == nil and count(e.highlights) == 0 and count(e.days) == 0
end

--- Junta `item` na fila. `item = { docHash, title, author, progress?, days?, highlights? }`.
function Queue.put(state, item)
    state.items = state.items or {}
    local e = state.items[item.docHash]
    if not e then
        e = { docHash = item.docHash, highlights = {}, days = {} }
        state.items[item.docHash] = e
    end
    e.title = item.title or e.title
    e.author = item.author or e.author or ""
    if item.progress then e.progress = item.progress end
    for day, secs in pairs(item.days or {}) do
        if (e.days[day] or 0) < secs then e.days[day] = secs end
    end
    for _, h in ipairs(item.highlights or {}) do
        e.highlights[Queue.key(h)] = h
    end
    return state
end

function Queue.pending(state)
    local n = 0
    for _, e in pairs(state.items or {}) do
        n = n + 1 + count(e.highlights)
    end
    return n
end

--- Fotografia do que vai num `POST /api/books/sync`: até 50 livros, até 500 destaques cada
--- (o resto fica para o próximo lote). Devolve `payload` (corpo) e `sent` (para o `ack`).
function Queue.batch(state)
    local items, sent = {}, {}
    local hashes = {}
    for hash in pairs(state.items or {}) do hashes[#hashes + 1] = hash end
    table.sort(hashes)
    for _, hash in ipairs(hashes) do
        if #items >= Queue.MAX_ITEMS then break end
        local e = state.items[hash]
        local keys = {}
        for k in pairs(e.highlights) do keys[#keys + 1] = k end
        table.sort(keys)
        local hls, sentHls = {}, {}
        for i = 1, math.min(#keys, Queue.MAX_HIGHLIGHTS) do
            hls[i] = e.highlights[keys[i]]
            sentHls[keys[i]] = hls[i]
        end
        local days = {}
        for d, s in pairs(e.days) do days[d] = s end
        items[#items + 1] = {
            docHash = hash,
            title = e.title,
            author = e.author or "",
            source = "koreader",
            progress = e.progress,
            readingByDay = count(days) > 0 and days or nil,
            -- Lista vazia sai do JSON como objeto `{}` (o servidor espera array): omitida, vale o padrão `[]`.
            highlights = #hls > 0 and hls or nil,
        }
        sent[hash] = { highlights = sentHls, progress = e.progress, days = days }
    end
    return { items = items }, sent
end

--- Servidor respondeu 2xx: tira EXATAMENTE o que foi mandado. O que chegou depois da fotografia
--- (destaque novo, progresso novo, mais segundos no dia) continua na fila.
function Queue.ack(state, sent)
    for hash, s in pairs(sent) do
        local e = state.items[hash]
        if e then
            -- Por identidade: nota editada depois da fotografia é OUTRA tabela e continua na fila.
            for k, h in pairs(s.highlights) do
                if e.highlights[k] == h then e.highlights[k] = nil end
            end
            if e.progress == s.progress then e.progress = nil end
            for d, secs in pairs(s.days) do
                if e.days[d] == secs then e.days[d] = nil end
            end
            if isEmpty(e) then state.items[hash] = nil end
        end
    end
    return state
end

--- Servidor recusou o lote (4xx de validação): mandar de novo daria o mesmo erro para sempre e
--- travaria a fila inteira. Descarta o que foi mandado (quem chama registra no log).
function Queue.drop(state, sent)
    for hash in pairs(sent) do state.items[hash] = nil end
    return state
end

return Queue
