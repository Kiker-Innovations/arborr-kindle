--[[--
Trilhas no aparelho: cache em disco, regras do checklist, fila de ações (status, checklist,
notas, excluir tópico), ordem de estudo, sequência de dias, busca e o grafo de conhecimento da pasta
compactado para o aparelho (só leitura: o estado dos conceitos vem pronto do servidor).

Módulo PURO (sem KOReader, sem rede): recebe e devolve tabelas; o disco entra por `io` e o JSON
é injetado. É por isso que tem teste (`spec/run.lua`).

As regras são as do `arborr-backend/src/shared/graph-utils.ts` (`lockedNodeIds`,
`blockingPrereqs`, `checklistBoundary`, `deriveStatusFromChecklist`, `computeProgress`) — o
servidor revalida tudo; o aparelho aplica antes só para a tela mudar na hora (e sem Wi-Fi).
]]

local Trail = {}

Trail.STATUS = { not_started = "Não iniciado", in_progress = "Em andamento", done = "Concluído" }
--- Glifo SEMPRE acompanhado do texto: estado nunca depende só da forma (e-ink, modo noturno).
Trail.MARK = { not_started = "○", in_progress = "◐", done = "✓" }

local function byOrder(a, b)
    local oa, ob = tonumber(a.orderIndex) or 0, tonumber(b.orderIndex) or 0
    if oa ~= ob then return oa < ob end
    return tostring(a.label or a.title or a.id) < tostring(b.label or b.title or b.id)
end

local function str(v) return type(v) == "string" and v or nil end

-- ---------------------------------------------------------------------------
-- Regras do grafo (espelho de graph-utils.ts)
-- ---------------------------------------------------------------------------

--- Ids travados: não concluídos com ≥1 aresta `prereq` cuja origem não está concluída.
function Trail.locked(g)
    local status = {}
    for _, n in ipairs(g.nodes or {}) do status[n.id] = n.status end
    local out = {}
    for _, e in ipairs(g.edges or {}) do
        local kind = str(e.kind) or "prereq"
        if kind == "prereq" and status[e.sourceId] ~= "done" and status[e.targetId] ~= "done" then
            out[e.targetId] = true
        end
    end
    return out
end

--- Rótulos dos pré-requisitos pendentes de um tópico ("Conclua antes: …").
function Trail.blocking(g, nid)
    local byId = {}
    for _, n in ipairs(g.nodes or {}) do byId[n.id] = n end
    local out = {}
    for _, e in ipairs(g.edges or {}) do
        local src = byId[e.sourceId]
        if (str(e.kind) or "prereq") == "prereq" and e.targetId == nid and src and src.status ~= "done" then
            out[#out + 1] = str(src.label) or src.id
        end
    end
    return out
end

function Trail.node(g, nid)
    for _, n in ipairs(g.nodes or {}) do
        if n.id == nid then return n end
    end
end

--- Recursos (checklist) de um tópico, na ordem.
function Trail.resources(g, nid)
    local out = {}
    for _, r in ipairs(g.resources or {}) do
        if r.nodeId == nid then out[#out + 1] = r end
    end
    table.sort(out, byOrder)
    return out
end

--- Concluídos formam um prefixo: `done`, `total`, próximo a marcar e último marcado.
function Trail.boundary(list)
    local done = 0
    while done < #list and list[done + 1].checked == true do done = done + 1 end
    return {
        done = done,
        total = #list,
        next_id = list[done + 1] and list[done + 1].id or nil,
        last_id = done > 0 and list[done].id or nil,
    }
end

function Trail.derive(done, total)
    if total == 0 then return "not_started" end
    if done >= total then return "done" end
    return done > 0 and "in_progress" or "not_started"
end

--- Progresso: só tópicos contam (grupo é organização visual).
function Trail.progress(g)
    local done, total = 0, 0
    for _, n in ipairs(g.nodes or {}) do
        if n.type ~= "group" then
            total = total + 1
            if n.status == "done" then done = done + 1 end
        end
    end
    return done, total
end

--- Filhos diretos de um grupo (`nil` = raiz da trilha), na ordem.
function Trail.children(g, group_id)
    local out = {}
    for _, n in ipairs(g.nodes or {}) do
        local parent = str(n.parentGroupId)
        if parent == group_id then out[#out + 1] = n end
    end
    table.sort(out, byOrder)
    return out
end

--- Primeiro tópico não concluído e destravado, na ordem de leitura (grupos abertos no lugar).
function Trail.nextTopic(g)
    local locked = Trail.locked(g)
    local function walk(group_id)
        for _, n in ipairs(Trail.children(g, group_id)) do
            if n.type == "group" then
                local found = walk(n.id)
                if found then return found end
            elseif n.status ~= "done" and not locked[n.id] then
                return n
            end
        end
    end
    return walk(nil)
end

-- ---------------------------------------------------------------------------
-- O que o aparelho pode fazer (mesmas recusas e mensagens do servidor)
-- ---------------------------------------------------------------------------

--- Status manual só em tópico SEM checklist (com checklist, o status vem dele — como no web).
function Trail.canSetStatus(g, nid, status)
    local n = Trail.node(g, nid)
    if not n then return false, "o tópico não existe mais" end
    if #Trail.resources(g, nid) > 0 then
        return false, "o status deste tópico vem do checklist"
    end
    if status ~= "not_started" and n.status ~= "done" and Trail.locked(g)[nid] then
        return false, "nó bloqueado por pré-requisitos"
    end
    return true
end

function Trail.canCheck(g, res_id, checked)
    local res
    for _, r in ipairs(g.resources or {}) do
        if r.id == res_id then res = r end
    end
    if not res then return false, "o item não existe mais" end
    local n = Trail.node(g, res.nodeId)
    if not n then return false, "o tópico não existe mais" end
    if Trail.locked(g)[n.id] and n.status ~= "done" then
        return false, "nó bloqueado por pré-requisitos"
    end
    local b = Trail.boundary(Trail.resources(g, n.id))
    if checked and res_id ~= b.next_id then return false, "conclua os itens anteriores primeiro" end
    if not checked and res_id ~= b.last_id then return false, "desmarque o último item primeiro" end
    return true
end

--- Trilha guardada pela 0.5 trazia o markdown de todos os tópicos: tira (vira `hasContent`) para o
--- cache ficar só com a estrutura. `true` = mudou (regravar).
function Trail.stripContent(g)
    local changed = false
    for _, n in ipairs(g.nodes or {}) do
        if type(n.content) == "string" then
            n.hasContent, n.content, changed = n.content:find("%S") ~= nil, nil, true
        end
    end
    return changed
end

--- Teto do `PATCH /:rid/nodes/:id/notes` (`MAX_TOPIC_NOTES` no backend). `#` conta bytes, que
--- nunca é menos que as unidades UTF-16 do Zod: conferir aqui é igual ou mais estrito.
Trail.MAX_NOTES = 100000

function Trail.canNotes(g, nid, notes)
    if not Trail.node(g, nid) then return false, "o tópico não existe mais" end
    if #notes > Trail.MAX_NOTES then return false, "a nota passou do limite de 100 mil caracteres" end
    return true
end

--- Aplica a ação no grafo em memória (a tela muda na hora; o servidor confirma depois).
--- `op = { kind = "status"|"check"|"notes"|"delete", rid, nid, id?, status?, checked?, notes? }`.
function Trail.apply(g, op)
    if op.kind == "status" then
        local n = Trail.node(g, op.nid)
        if n then n.status = op.status end
    elseif op.kind == "notes" then
        local n = Trail.node(g, op.nid)
        if n then n.notes = op.notes end
    elseif op.kind == "check" then
        for _, r in ipairs(g.resources or {}) do
            if r.id == op.id then r.checked = op.checked end
        end
        local n = Trail.node(g, op.nid)
        if n then
            local b = Trail.boundary(Trail.resources(g, op.nid))
            n.status = Trail.derive(b.done, b.total)
        end
    elseif op.kind == "delete" then
        -- Mesma cascata do `DELETE /:rid/nodes/:id`: arestas e recursos do tópico vão junto; filhos
        -- de um grupo apagado sobem para a raiz.
        local function keep(list, fn)
            local out = {}
            for _, x in ipairs(list or {}) do
                if fn(x) then out[#out + 1] = x end
            end
            return out
        end
        g.nodes = keep(g.nodes, function(n) return n.id ~= op.nid end)
        g.edges = keep(g.edges, function(e) return e.sourceId ~= op.nid and e.targetId ~= op.nid end)
        g.resources = keep(g.resources, function(r) return r.nodeId ~= op.nid end)
        for _, n in ipairs(g.nodes) do
            if n.parentGroupId == op.nid then n.parentGroupId = nil end
        end
    end
    return g
end

-- ---------------------------------------------------------------------------
-- Fila de ações (o que foi feito sem rede ou ainda não confirmado)
-- ---------------------------------------------------------------------------

--- Enfileira na ORDEM: o checklist é sequencial, então "marcar A, marcar B" tem de chegar nessa
--- ordem. Status (e notas) do mesmo tópico: o último vence (no lugar do anterior). Excluir tópico
--- tira da fila tudo o que ainda iria para ele.
function Trail.opPut(ops, op)
    if op.kind == "status" or op.kind == "notes" then
        for i, o in ipairs(ops) do
            if o.kind == op.kind and o.rid == op.rid and o.nid == op.nid then
                ops[i] = op
                return ops
            end
        end
    elseif op.kind == "delete" then
        for i = #ops, 1, -1 do
            if ops[i].rid == op.rid and ops[i].nid == op.nid then table.remove(ops, i) end
        end
    end
    ops[#ops + 1] = op
    return ops
end

--- Tira a ação da fila por identidade (a mandada; uma igual enfileirada depois fica).
function Trail.opDone(ops, op)
    for i, o in ipairs(ops) do
        if o == op then
            table.remove(ops, i)
            return ops
        end
    end
    return ops
end

--- Reaplica as ações pendentes de uma trilha sobre o grafo recém-baixado: o servidor ainda não
--- as viu, e a tela não pode "desfazer" o que a pessoa acabou de fazer.
function Trail.replay(g, ops, rid)
    for _, o in ipairs(ops) do
        if o.rid == rid then Trail.apply(g, o) end
    end
    return g
end

-- ---------------------------------------------------------------------------
-- Trilha: ordem, filtros, tempo
-- ---------------------------------------------------------------------------

--- Tópicos na ordem de leitura do quadro (grupos abertos no lugar) — a ordem da lista em árvore.
function Trail.readingOrder(g)
    local out = {}
    local function walk(group_id)
        for _, n in ipairs(Trail.children(g, group_id)) do
            if n.type == "group" then walk(n.id) else out[#out + 1] = n end
        end
    end
    walk(nil)
    return out
end

--- Ordem de estudo = a do EPUB (`arborr-backend/src/lib/epub.ts` `chapterOrder`): Kahn pelas
--- arestas `prereq`, desempate pela posição no quadro (orderIndex, y, x); ciclo vai para o fim.
function Trail.chapterOrder(g)
    local topics, ids, indeg, nexts = {}, {}, {}, {}
    for _, n in ipairs(g.nodes or {}) do
        if n.type ~= "group" then
            topics[#topics + 1] = n
            ids[n.id], indeg[n.id] = n, 0
        end
    end
    local function board(a, b)
        local ka = { tonumber(a.orderIndex) or 0, tonumber(a.posY) or 0, tonumber(a.posX) or 0 }
        local kb = { tonumber(b.orderIndex) or 0, tonumber(b.posY) or 0, tonumber(b.posX) or 0 }
        for i = 1, 3 do
            if ka[i] ~= kb[i] then return ka[i] < kb[i] end
        end
        return tostring(a.id) < tostring(b.id) -- table.sort não é estável; o JS é
    end
    for _, e in ipairs(g.edges or {}) do
        if (str(e.kind) or "prereq") == "prereq" and ids[e.sourceId] and ids[e.targetId] then
            indeg[e.targetId] = indeg[e.targetId] + 1
            nexts[e.sourceId] = nexts[e.sourceId] or {}
            table.insert(nexts[e.sourceId], e.targetId)
        end
    end
    local ready, out, placed = {}, {}, {}
    for _, n in ipairs(topics) do
        if indeg[n.id] == 0 then ready[#ready + 1] = n end
    end
    while #ready > 0 do
        table.sort(ready, board)
        local n = table.remove(ready, 1)
        out[#out + 1], placed[n.id] = n, true
        for _, t in ipairs(nexts[n.id] or {}) do
            indeg[t] = indeg[t] - 1
            if indeg[t] == 0 then ready[#ready + 1] = ids[t] end
        end
    end
    local rest = {}
    for _, n in ipairs(topics) do
        if not placed[n.id] then rest[#rest + 1] = n end
    end
    table.sort(rest, board)
    for _, n in ipairs(rest) do out[#out + 1] = n end
    return out
end

--- Filtro da lista da trilha: `all`, `pending` (não concluídos), `focus` (pendentes e destravados)
--- ou `done`.
function Trail.keep(n, filter, locked)
    if filter == "pending" then return n.status ~= "done" end
    if filter == "focus" then return n.status ~= "done" and not locked[n.id] end
    if filter == "done" then return n.status == "done" end
    return true
end

--- Minutos estimados dos tópicos ainda não concluídos (`nil` = nenhum tem estimativa).
function Trail.remaining(g)
    local sum, any = 0, false
    for _, n in ipairs(g.nodes or {}) do
        local m = tonumber(n.estimateMinutes)
        if n.type ~= "group" and m then
            any = true
            if n.status ~= "done" then sum = sum + m end
        end
    end
    return any and sum or nil
end

--- "45 min", "2 h", "1 h 30 min".
function Trail.minutes(m)
    m = math.floor(tonumber(m) or 0)
    if m < 60 then return string.format("%d min", m) end
    local h, r = math.floor(m / 60), m % 60
    if r == 0 then return string.format("%d h", h) end
    return string.format("%d h %d min", h, r)
end

--- Busca sem rede numa trilha em cache: tópicos com `needle` no título ou no conteúdo. `lower` é
--- injetado (o KOReader tem `utf8proc`; `string.lower` não baixa "É"); `content(n)` devolve o
--- markdown do tópico se ele foi baixado (o conteúdo vem sob demanda, um tópico por vez).
function Trail.search(g, needle, lower, content)
    local out = {}
    for _, n in ipairs(Trail.readingOrder(g)) do
        if lower(str(n.label) or ""):find(needle, 1, true) then
            out[#out + 1] = { node = n, where = "título" }
        elseif lower(content(n) or ""):find(needle, 1, true) then
            out[#out + 1] = { node = n, where = "conteúdo" }
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Sequência de dias (espelho de `computeStreak`, graph-utils.ts — dia em UTC, como o web)
-- ---------------------------------------------------------------------------

--- Dias seguidos com ≥1 conclusão, terminando hoje (sem conclusão hoje = 0).
function Trail.streak(events, now)
    local days = {}
    for _, c in ipairs(events or {}) do
        if str(c.completedAt) then days[c.completedAt:sub(1, 10)] = true end
    end
    local n = 0
    while days[os.date("!%Y-%m-%d", now - n * 86400)] do n = n + 1 end
    return n
end

--- Tópicos concluídos nos últimos 7 dias (o mesmo tópico concluído duas vezes conta uma).
function Trail.week(events, now)
    local since, seen, n = os.date("!%Y-%m-%dT%H:%M:%S", now - 7 * 86400), {}, 0
    for _, c in ipairs(events or {}) do
        local key = tostring(c.roadmapId) .. ":" .. tostring(c.nodeId)
        if str(c.completedAt) and c.completedAt >= since and not seen[key] then
            seen[key], n = true, n + 1
        end
    end
    return n
end

-- ---------------------------------------------------------------------------
-- Grafo de conhecimento da pasta (só leitura; status/locked/nextSteps/bridges vêm do servidor)
-- ---------------------------------------------------------------------------

--- Só o que o aparelho mostra: a view do servidor tem métricas de qualidade, referências, ciclo de
--- vida e posições que não cabem no e-reader (até ~410 KB no teto; compactado, uns 30 KB).
function Trail.kgCompact(view)
    local function list(v) return type(v) == "table" and v or {} end
    local kg = { generatedAt = str(view.generatedAt), nodes = {}, edges = {}, bridges = {},
        next = { mode = "leverage", items = {} } }
    for _, n in ipairs(list(view.nodes)) do
        local refs = {}
        for _, r in ipairs(list(n.resolvedRefs)) do
            refs[#refs + 1] = { roadmapId = str(r.roadmapId), nodeId = str(r.nodeId),
                roadmapTitle = str(r.roadmapTitle), nodeLabel = str(r.nodeLabel) }
        end
        kg.nodes[#kg.nodes + 1] = { id = n.id, label = str(n.label) or n.id, description = str(n.description),
            status = str(n.status) or "not_started", locked = n.locked == true, hidden = n.hidden == true,
            note = str(n.note), refs = refs }
    end
    for _, e in ipairs(list(view.edges)) do
        kg.edges[#kg.edges + 1] = { sourceId = e.sourceId, targetId = e.targetId, kind = str(e.kind) or "prereq",
            reason = str(e.reason), explanation = str(e.explanation) }
    end
    local ns = type(view.nextSteps) == "table" and view.nextSteps or {}
    kg.next.mode = str(ns.mode) or "leverage"
    for i, it in ipairs(list(ns.items)) do
        if i > 5 then break end -- MAX_NEXT_STEPS do servidor
        kg.next.items[i] = { nodeId = it.nodeId, label = str(it.label), reason = str(it.reason),
            unlocks = #list(it.unlocks), degree = tonumber(it.degree) or 0 }
    end
    for _, b in ipairs(list(view.bridges)) do
        kg.bridges[#kg.bridges + 1] = { conceptId = b.conceptId, reach = tonumber(b.reach) or 0 }
    end
    return kg
end

function Trail.kgNode(kg, id)
    for _, n in ipairs(kg.nodes or {}) do
        if n.id == id then return n end
    end
end

--- Estado do conceito para a lista: `done`, `locked`, `in_progress` ou `available`.
function Trail.kgState(n)
    if n.status == "done" then return "done" end
    if n.locked then return "locked" end
    if n.status == "in_progress" then return "in_progress" end
    return "available"
end

Trail.KG_STATE = { available = "Disponível", in_progress = "◐ Em andamento", locked = "Travado",
    done = "✓ Concluído" }

--- Conexões por conceito — conta TODAS as arestas, inclusive de ocultos (igual ao `degreeMap`).
function Trail.kgDegree(kg)
    local d = {}
    for _, e in ipairs(kg.edges or {}) do
        d[e.sourceId] = (d[e.sourceId] or 0) + 1
        d[e.targetId] = (d[e.targetId] or 0) + 1
    end
    return d
end

--- Conceitos visíveis agrupados por estado (cada grupo em ordem alfabética) + quantos estão ocultos.
function Trail.kgByState(kg)
    local out = { available = {}, in_progress = {}, locked = {}, done = {}, hidden = 0 }
    for _, n in ipairs(kg.nodes or {}) do
        if n.hidden then
            out.hidden = out.hidden + 1
        else
            table.insert(out[Trail.kgState(n)], n)
        end
    end
    for _, k in ipairs({ "available", "in_progress", "locked", "done" }) do
        table.sort(out[k], function(a, b) return a.label < b.label end)
    end
    return out
end

--- Vizinhos visíveis: `needs` (pré-requisitos), `unlocks` (o que ele libera) e `related` (sem repetir
--- quem já está nas outras duas). Cada item = `{ node, edge }`.
function Trail.kgNeighbors(kg, cid)
    local out, seen = { needs = {}, unlocks = {}, related = {} }, { [cid] = true }
    local function add(list, id, e)
        local n = Trail.kgNode(kg, id)
        if n and not n.hidden and not seen[id] then
            seen[id] = true
            list[#list + 1] = { node = n, edge = e }
        end
    end
    for _, e in ipairs(kg.edges or {}) do
        if e.kind == "prereq" and e.targetId == cid then add(out.needs, e.sourceId, e) end
        if e.kind == "prereq" and e.sourceId == cid then add(out.unlocks, e.targetId, e) end
    end
    for _, e in ipairs(kg.edges or {}) do
        if e.kind ~= "prereq" and e.sourceId == cid then add(out.related, e.targetId, e) end
        if e.kind ~= "prereq" and e.targetId == cid then add(out.related, e.sourceId, e) end
    end
    return out
end

--- Conceitos visíveis ancorados num tópico da trilha.
function Trail.kgConceptsOfTopic(kg, rid, nid)
    local out = {}
    for _, n in ipairs(kg.nodes or {}) do
        if not n.hidden then
            for _, r in ipairs(n.refs or {}) do
                if r.roadmapId == rid and r.nodeId == nid then
                    out[#out + 1] = n
                    break
                end
            end
        end
    end
    return out
end

--- "Conecta com": tópicos de OUTRAS trilhas ligados a este por um conceito vizinho (profundidade 1,
--- como o `ConnectsWith` do web). Item = `{ ref, concept }`, sem repetir tópico.
function Trail.kgConnects(kg, rid, nid)
    local out, seen = {}, {}
    for _, c in ipairs(Trail.kgConceptsOfTopic(kg, rid, nid)) do
        local nb = Trail.kgNeighbors(kg, c.id)
        for _, list in ipairs({ nb.needs, nb.unlocks, nb.related }) do
            for _, it in ipairs(list) do
                for _, r in ipairs(it.node.refs or {}) do
                    local key = tostring(r.roadmapId) .. ":" .. tostring(r.nodeId)
                    if r.roadmapId ~= rid and not seen[key] then
                        seen[key] = true
                        out[#out + 1] = { ref = r, concept = it.node }
                    end
                end
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Cache em disco (JSON). Escrita atômica: `.tmp` + rename.
-- ---------------------------------------------------------------------------

function Trail.write(path, value, encode)
    local ok, text = pcall(encode, value)
    if not ok or type(text) ~= "string" then return nil, "falha ao codificar" end
    local tmp = path .. ".tmp"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, err end
    f:write(text)
    f:close()
    os.remove(path)
    return os.rename(tmp, path)
end

function Trail.read(path, decode)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    local ok, value = pcall(decode, text)
    if ok and type(value) == "table" then return value end
end

--- Data ISO do servidor (UTC, `2026-12-01T10:00:00.000Z`) → segundos desde a época. `nil` se não
--- for uma data.
function Trail.isoTime(s)
    local y, m, d, H, M, S = tostring(s):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
    if not y then return nil end
    local t = os.time{ year = y, month = m, day = d, hour = H, min = M, sec = S, isdst = false }
    local now = os.time()
    return t + os.difftime(now, os.time(os.date("!*t", now))) -- o os.time leu como hora local
end

--- "há 5 min", "há 3 h", "há 2 dias" (a pessoa sabe se a tela offline está velha).
function Trail.ago(seconds)
    seconds = math.max(0, seconds or 0)
    if seconds < 60 then return "agora" end
    if seconds < 3600 then return string.format("há %d min", math.floor(seconds / 60)) end
    if seconds < 86400 then return string.format("há %d h", math.floor(seconds / 3600)) end
    local d = math.floor(seconds / 86400)
    return string.format("há %d dia%s", d, d > 1 and "s" or "")
end

return Trail
