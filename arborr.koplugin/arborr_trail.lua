--[[--
Trilhas no aparelho: cache em disco, regras do checklist e fila de ações (status, checklist,
excluir tópico).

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

--- Aplica a ação no grafo em memória (a tela muda na hora; o servidor confirma depois).
--- `op = { kind = "status"|"check"|"delete", rid, nid, id?, status?, checked? }`.
function Trail.apply(g, op)
    if op.kind == "status" then
        local n = Trail.node(g, op.nid)
        if n then n.status = op.status end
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
--- ordem. Status do mesmo tópico: o último vence (no lugar do anterior). Excluir tópico tira da
--- fila tudo o que ainda iria para ele.
function Trail.opPut(ops, op)
    if op.kind == "status" then
        for i, o in ipairs(ops) do
            if o.kind == "status" and o.rid == op.rid and o.nid == op.nid then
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
