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

--- Volta da chave para `{ pos, text }` (o que o servidor precisa para apagar). Posição nunca tem
--- `|` (xpointer do EPUB, `p3:10,20` do PDF), então o primeiro `|` separa.
function Queue.parseKey(k)
    local pos, text = k:match("^([^|]*)|(.*)$")
    if not pos then return { text = k } end
    return { pos = pos ~= "" and pos or nil, text = text }
end

--- Chaves que existiam (`known`) e sumiram (`current`): destaques apagados no aparelho.
--- `known == nil` = primeira vez que este livro é visto: nada a apagar.
function Queue.removed(known, current)
    local out = {}
    if not known then return out end
    local keys = {}
    for k in pairs(known) do
        if not current[k] then keys[#keys + 1] = k end
    end
    table.sort(keys)
    for i, k in ipairs(keys) do out[i] = Queue.parseKey(k) end
    return out
end

local function isEmpty(e)
    return e.progress == nil and count(e.highlights) == 0 and count(e.days) == 0
        and count(e.deleted) == 0
end

--- Junta `item` na fila. `item = { docHash, title, author, progress?, days?, highlights? }`.
function Queue.put(state, item)
    state.items = state.items or {}
    local e = state.items[item.docHash]
    if not e then
        e = { docHash = item.docHash, highlights = {}, days = {}, deleted = {} }
        state.items[item.docHash] = e
    end
    e.deleted = e.deleted or {}
    e.title = item.title or e.title
    e.author = item.author or e.author or ""
    if item.progress then e.progress = item.progress end
    for day, secs in pairs(item.days or {}) do
        if (e.days[day] or 0) < secs then e.days[day] = secs end
    end
    -- Apagados primeiro: um destaque ainda não enviado nem precisa ir. Depois os novos — recriar o
    -- mesmo trecho (desfazer) tira ele da lista de apagados.
    for _, d in ipairs(item.deleted or {}) do
        local k = Queue.key(d)
        e.highlights[k] = nil
        e.deleted[k] = d
    end
    for _, h in ipairs(item.highlights or {}) do
        local k = Queue.key(h)
        e.deleted[k] = nil
        e.highlights[k] = h
    end
    return state
end

function Queue.pending(state)
    local n = 0
    for _, e in pairs(state.items or {}) do
        n = n + 1 + count(e.highlights) + count(e.deleted)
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
        local dkeys = {}
        for k in pairs(e.deleted or {}) do dkeys[#dkeys + 1] = k end
        table.sort(dkeys)
        local dels, sentDels = {}, {}
        for i = 1, math.min(#dkeys, Queue.MAX_HIGHLIGHTS) do
            dels[i] = e.deleted[dkeys[i]]
            sentDels[dkeys[i]] = dels[i]
        end
        items[#items + 1] = {
            docHash = hash,
            title = e.title,
            author = e.author or "",
            source = "koreader",
            progress = e.progress,
            readingByDay = count(days) > 0 and days or nil,
            -- Lista vazia sai do JSON como objeto `{}` (o servidor espera array): omitida, vale o padrão `[]`.
            highlights = #hls > 0 and hls or nil,
            deleted = #dels > 0 and dels or nil,
        }
        sent[hash] = { highlights = sentHls, progress = e.progress, days = days, deleted = sentDels }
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
            for k, d in pairs(s.deleted or {}) do
                if e.deleted[k] == d then e.deleted[k] = nil end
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
