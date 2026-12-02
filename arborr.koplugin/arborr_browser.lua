--[[--
Navegador do Arborr no KOReader: Início → pasta → trilha → (grupo) → tópico, e o grafo de
conhecimento da pasta como hipertexto: índice → conceito → conceito (só leitura, sem desenho —
o Kindle é o lugar de estudar; montar e organizar é no web).

Feito com o `Menu` do próprio KOReader de propósito: ele já pagina (nada de rolagem em e-ink),
respeita "itens por página" e o tamanho de fonte da pessoa, anda pelas teclas de virar página e
pelo D-pad (Kindle 4, Oasis, Voyage), refaz o layout ao girar a tela e usa o refresh "ui" certo
para listas. Estado é sempre TEXTO ("✓ Concluído", "Travado", "3/8"), nunca só cor ou forma.

O conteúdo do tópico é markdown convertido pelo conversor do KOReader e mostrado no `TextViewer`
como HTML (MuPDF, KOReader ≥ 2026.07); em versão antiga, o markdown aparece como texto.

Os dados (cache, fila, rede) são do plugin (`main.lua`): esta tela só lê e pede ações.
]]

local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local Menu = require("ui/widget/menu")
local NetworkMgr = require("ui/network/manager")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local T = require("ffi/util").template
local Trail = require("arborr_trail")

local TYPE = { book = "Livro", article = "Artigo", video = "Vídeo", course = "Curso",
    paper = "Artigo científico", other = "Outro" }

local function notify(text, timeout)
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout })
end

--- Modo escuro = o "Modo noturno" do próprio KOReader (inverte a tela toda, vale para o leitor e a
--- biblioteca e fica salvo). Usar o evento nativo em vez de cor própria: e-ink é tons de cinza, e o
--- HTML do tópico, os diálogos e as listas invertem juntos sem nenhuma cor nossa.
local function nightLabel()
    return G_reader_settings:isTrue("night_mode") and "Modo claro" or "Modo escuro"
end

local function toggleNight()
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end

--- Cabeçalho de seção: negrito e não selecionável (sem cinza: informação não fica clara demais).
local function header(text) return { text = text, bold = true, select_enabled = false } end
--- Linha de informação (não navega).
local function info(text) return { text = text, select_enabled = false } end

--- Mesma frase do `NEXT_STEPS_DEGREE_NOTE` (arborr-backend/src/shared/knowledge-graph.ts).
local DEGREE_NOTE = "Esta pasta tem poucos pré-requisitos; a ordem segue quantas conexões cada conceito tem."
local KG_GROUP = { available = "Disponíveis", in_progress = "Em andamento", locked = "Travados",
    done = "Concluídos" }
local FILTER = { all = "Todos", pending = "Pendentes", focus = "Modo foco", done = "Concluídos" }
local ORDER = { board = "Ordem do quadro", study = "Ordem de estudo" }

--- Minúsculas com acento ("É" → "é"); `string.lower` só baixa ASCII.
local function lower(text)
    local ok, Utf8Proc = pcall(require, "ffi/utf8proc")
    if ok and Utf8Proc.lowercase then return Utf8Proc.lowercase(text) end
    return text:lower()
end

local function nlinks(n) return n == 1 and "1 conexão" or T("%1 conexões", n) end

local function percent(done, total)
    if total == 0 then return "0/0" end
    return T("%1/%2 · %3%", done, total, math.floor(done * 100 / total + 0.5))
end

--- Texto do status de um tópico na lista (glifo + palavra, nunca só o glifo).
local function statusText(g, n, locked)
    if locked[n.id] then return "Travado" end
    return Trail.MARK[n.status] .. " " .. (Trail.STATUS[n.status] or "")
end

--- Botão de estado no leitor do tópico: checklist (se houver) ou status manual.
local function stateLabel(g, n)
    local res = Trail.resources(g, n.id)
    if #res > 0 then
        local b = Trail.boundary(res)
        return T("Checklist %1/%2", b.done, b.total)
    end
    if Trail.locked(g)[n.id] then return "Status: travado" end
    return "Status: " .. (Trail.STATUS[n.status] or ""):lower()
end

--- Markdown da página do tópico: estado, descrição, conteúdo e checklist.
local function topicMarkdown(g, n, trail_title, content)
    local out = {}
    local locked = Trail.locked(g)
    local meta = { "**" .. (locked[n.id] and "Travado" or Trail.STATUS[n.status] or "") .. "**" }
    if tonumber(n.estimateMinutes) then meta[#meta + 1] = "estimativa " .. Trail.minutes(n.estimateMinutes) end
    for _, pr in ipairs(type(g.priorities) == "table" and g.priorities or {}) do
        if pr.id == n.priorityId and str(pr.name) then meta[#meta + 1] = "prioridade " .. pr.name:lower() end
    end
    if trail_title then meta[#meta + 1] = trail_title end
    out[#out + 1] = table.concat(meta, " · ")
    if locked[n.id] then
        out[#out + 1] = "Conclua antes: " .. table.concat(Trail.blocking(g, n.id), ", ")
    end
    if str(n.description) then out[#out + 1] = "*" .. n.description .. "*" end
    out[#out + 1] = "---"
    out[#out + 1] = str(content) or "Este tópico ainda não tem conteúdo. Escreva no Arborr web."
    local res = Trail.resources(g, n.id)
    if #res > 0 then
        local lines = { "## Checklist" }
        for _, r in ipairs(res) do
            local link = str(r.url) and (" — " .. r.url) or ""
            lines[#lines + 1] = T("- %1 %2 (%3)%4", r.checked == true and "☑" or "☐", r.title,
                TYPE[r.type] or "Outro", link)
        end
        out[#out + 1] = table.concat(lines, "\n")
    end
    if str(n.notes) then out[#out + 1] = "## Suas notas\n\n" .. n.notes end
    return table.concat(out, "\n\n")
end

--- Estilo inline nas tags: o KOReader põe o nosso documento DENTRO do `<body>` dele, e o MuPDF só
--- lê `<style>` do `<head>` (achado no simulador). Recuo da lista em `em` porque o padrão do MuPDF
--- é em px — com a fonte grande do Paperwhite 12 o "1." saía cortado à esquerda.
local INLINE = {
    ["<ol>"] = '<ol style="margin-left: 0; padding-left: 1.8em;">',
    ["<ul>"] = '<ul style="margin-left: 0; padding-left: 1.8em;">',
    ["<pre>"] = '<pre style="white-space: pre-wrap; font-family: monospace;">',
}

--- Markdown → HTML com o conversor do próprio KOReader. KOReader antigo (sem HTML no
--- TextViewer) ou falha na conversão: o markdown aparece como texto, legível do mesmo jeito.
local function rendered(md)
    if not (TextViewer.html_text_formats and TextViewer.html_text_formats.html) then return md, nil end
    local ok, html = pcall(function()
        return require("apps/filemanager/filemanagerconverter"):mdToHtml(md, "")
    end)
    if not (ok and type(html) == "string") then return md, nil end
    return (html:gsub("<[ou]l>", INLINE):gsub("<pre>", INLINE)), "html"
end

local Browser = Menu:extend{
    covers_fullscreen = true,
    is_borderless = true,
    is_popout = false,
    title_bar_fm_style = true,
    title_bar_left_icon = "appbar.contrast", -- modo claro/escuro em 1 toque, em toda tela
    title_shrink_font_to_fit = true,
}

function Browser:init()
    -- `levels` = pilha do que ficou para trás (com a página); `level` = onde estamos. Ficam fora
    -- do `self.paths` do Menu porque o `Menu:init` (girar a tela) zera o `paths`.
    self.levels = self.levels or {}
    self.level = self.level or { kind = "home" }
    self.title, self.item_table, self.subtitle = self:build(self.level)
    Menu.init(self)
    self.paths = self.levels
    if #self.levels > 0 then self:updateItems() end
end

function Browser:onCloseWidget()
    if self.plugin.browser == self then self.plugin.browser = nil end
    return Menu.onCloseWidget(self)
end

-- ---------------------------------------------------------------------------
-- Telas
-- ---------------------------------------------------------------------------

function Browser:crumbs()
    local parts = {}
    for _, l in ipairs(self.levels) do
        if l.level.name then parts[#parts + 1] = l.level.name end
    end
    return table.concat(parts, " › ")
end

function Browser:build(level)
    local p = self.plugin
    local idx = p:index() or { folders = {}, roadmaps = {} }
    if level.kind == "home" then
        return "Arborr", self:homeItems(idx), p:freshness()
    elseif level.kind == "folder" then
        return level.name, self:folderItems(idx, level.id), self:crumbs()
    elseif level.kind == "kg" or level.kind == "concept" then
        local kg = p:cachedKg(level.fid)
        local sub = self:crumbs()
        if kg and p:kgOutdated(kg) and not NetworkMgr:isOnline() then
            sub = "Sem Wi-Fi · pode estar desatualizado · " .. sub
        end
        if level.kind == "kg" then return level.name, self:kgItems(kg), sub end
        return level.name, self:conceptItems(kg, level), sub
    elseif level.kind == "links" then
        return level.name, self:linkItems(idx, level), self:crumbs()
    elseif level.kind == "search" then
        return level.name, self:searchItems(idx, level.q), "Títulos e tópicos já lidos, sem Wi-Fi"
    else
        return level.name, self:trailItems(level), self:crumbs()
    end
end

--- Progresso de uma trilha: do grafo baixado (inclui o que foi feito aqui) ou do índice.
function Browser:trailProgress(r)
    local g = self.plugin:cachedGraph(r.id)
    if g then return Trail.progress(g) end
    local pr = type(r.progress) == "table" and r.progress or {}
    return tonumber(pr.done) or 0, tonumber(pr.total) or 0
end

--- Pastas e trilhas sob uma pasta (`nil` = trilhas sem pasta).
local function subfolders(idx, parent)
    local out = {}
    for _, f in ipairs(idx.folders or {}) do
        if str(f.parentId) == parent then out[#out + 1] = f end
    end
    table.sort(out, function(a, b)
        if (a.orderIndex or 0) ~= (b.orderIndex or 0) then return (a.orderIndex or 0) < (b.orderIndex or 0) end
        return a.name < b.name
    end)
    return out
end

local function trailsIn(idx, folder_id)
    local out = {}
    for _, r in ipairs(idx.roadmaps or {}) do
        local ids = type(r.folderIds) == "table" and r.folderIds or {}
        local hit = folder_id == nil and #ids == 0
        for _, id in ipairs(ids) do
            if id == folder_id then hit = true end
        end
        if hit then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.title or "") < (b.title or "") end)
    return out
end

--- Soma do progresso das trilhas de uma pasta e das subpastas (trilha em duas pastas conta uma vez).
function Browser:folderProgress(idx, folder_id)
    local seen, done, total = {}, 0, 0
    local function walk(id)
        for _, r in ipairs(trailsIn(idx, id)) do
            if not seen[r.id] then
                seen[r.id] = true
                local d, t = self:trailProgress(r)
                done, total = done + d, total + t
            end
        end
        for _, f in ipairs(subfolders(idx, id)) do walk(f.id) end
    end
    walk(folder_id)
    return done, total
end

function Browser:homeItems(idx)
    local items = {}
    if type(idx.completions) == "table" then
        local now = os.time()
        local days = Trail.streak(idx.completions, now)
        items[#items + 1] = info(T("Sequência: %1 dia%2 · %3 concluído%4 em 7 dias (todas as trilhas)",
            days, days == 1 and "" or "s", Trail.week(idx.completions, now),
            Trail.week(idx.completions, now) == 1 and "" or "s"))
    end
    local recent = self.plugin:recentTopic()
    if recent then
        items[#items + 1] = {
            text = "Continuar: " .. recent.label,
            mandatory = "›",
            bold = true,
            topic = { rid = recent.rid, nid = recent.nid },
        }
    end
    local names = {}
    for _, f in ipairs(idx.folders or {}) do names[f.id] = f end
    for _, n in ipairs(type(idx.next_up) == "table" and idx.next_up or {}) do
        local f = names[n.folderId]
        if f and type(n.top) == "table" and str(n.top.label) then
            items[#items + 1] = {
                text = "Estudar agora: " .. n.top.label,
                mandatory = f.name .. " ›",
                study = { fid = f.id, cid = n.top.nodeId, folder = f.name },
            }
        end
    end
    for _, f in ipairs(subfolders(idx, nil)) do
        local d, t = self:folderProgress(idx, f.id)
        items[#items + 1] = {
            text = f.name,
            mandatory = T("%1/%2 ›", d, t),
            go = { kind = "folder", id = f.id, name = f.name },
        }
    end
    if #trailsIn(idx, nil) > 0 then
        local d, t = self:folderProgress(idx, nil)
        items[#items + 1] = { text = "Sem pasta", mandatory = T("%1/%2 ›", d, t),
            go = { kind = "folder", id = nil, name = "Sem pasta" } }
    end
    if #(idx.roadmaps or {}) == 0 then
        items[#items + 1] = { text = "Nenhuma trilha ainda. Crie a primeira em arborr.com.br.",
            select_enabled = false }
    end
    items[#items + 1] = { text = "Buscar nas trilhas", mandatory = "›", search = true }
    items[#items + 1] = { text = "Atualizar do Arborr", mandatory = "›", refresh = true }
    return items
end

function Browser:folderItems(idx, folder_id)
    local items = {}
    if folder_id then
        local kg = self.plugin:cachedKg(folder_id)
        local what = "baixar ›"
        if kg and kg.none then
            what = "não gerado ›"
        elseif kg then
            local n = 0
            for _, c in ipairs(kg.nodes or {}) do
                if not c.hidden then n = n + 1 end
            end
            local at = Trail.isoTime(kg.generatedAt)
            what = T("%1 conceitos%2 ›", n, at and (" · gerado " .. Trail.ago(os.time() - at)) or "")
        end
        items[#items + 1] = { text = "Grafo de conhecimento", mandatory = what, bold = true,
            go = { kind = "kg", fid = folder_id, name = "Grafo de conhecimento" } }
        for _, f in ipairs(subfolders(idx, folder_id)) do
            local d, t = self:folderProgress(idx, f.id)
            items[#items + 1] = { text = f.name, mandatory = T("%1/%2 ›", d, t),
                go = { kind = "folder", id = f.id, name = f.name } }
        end
    end
    for _, r in ipairs(trailsIn(idx, folder_id)) do
        local d, t = self:trailProgress(r)
        items[#items + 1] = {
            text = r.title,
            mandatory = percent(d, t),
            go = { kind = "trail", rid = r.id, name = r.title },
            trail = r,
        }
    end
    if #items == 0 then
        items[1] = { text = "Pasta vazia. Mova trilhas para cá no Arborr web.", select_enabled = false }
    end
    return items
end

function Browser:trailItems(level)
    local g = self.plugin:cachedGraph(level.rid)
    if not g then
        return { { text = "Trilha ainda não baixada. Conecte o Wi-Fi e abra de novo.", select_enabled = false } }
    end
    local items = {}
    local locked = Trail.locked(g)
    local view = self.plugin:trailView()
    if not level.gid then
        local done, total = Trail.progress(g)
        local left = Trail.remaining(g)
        items[#items + 1] = info(T("%1 concluídos%2", percent(done, total),
            left and (" · faltam " .. Trail.minutes(left)) or ""))
        items[#items + 1] = { text = T("Ver: %1 · %2", FILTER[view.filter], ORDER[view.order]:lower()),
            mandatory = "›", view = true }
        local nxt = Trail.nextTopic(g)
        if nxt then
            items[#items + 1] = { text = "Próximo: " .. nxt.label, mandatory = "›", bold = true,
                topic = { rid = level.rid, nid = nxt.id } }
        end
        -- Filtro ou ordem de estudo: lista plana (grupos somem; a ordem é de tópicos).
        if view.filter ~= "all" or view.order == "study" then
            local list = view.order == "study" and Trail.chapterOrder(g) or Trail.readingOrder(g)
            local shown = 0
            for i, n in ipairs(list) do
                if Trail.keep(n, view.filter, locked) then
                    shown = shown + 1
                    items[#items + 1] = { text = (view.order == "study" and (i .. ". ") or "") .. n.label,
                        mandatory = statusText(g, n, locked), topic = { rid = level.rid, nid = n.id } }
                end
            end
            if shown == 0 then items[#items + 1] = info("Nenhum tópico neste filtro.") end
            return items
        end
    end
    for _, n in ipairs(Trail.children(g, level.gid)) do
        if n.type == "group" then
            local done, total = 0, 0
            for _, k in ipairs(Trail.children(g, n.id)) do
                if k.type ~= "group" then
                    total = total + 1
                    if k.status == "done" then done = done + 1 end
                end
            end
            items[#items + 1] = { text = n.label, mandatory = T("%1/%2 ›", done, total), bold = true,
                go = { kind = "group", rid = level.rid, gid = n.id, name = n.label } }
        else
            items[#items + 1] = { text = n.label, mandatory = statusText(g, n, locked),
                topic = { rid = level.rid, nid = n.id } }
        end
    end
    if #items == 0 then
        items[1] = { text = "Trilha sem tópicos. Monte no Arborr web.", select_enabled = false }
    end
    return items
end

-- ---------------------------------------------------------------------------
-- Grafo de conhecimento (hipertexto: listas e páginas ligadas, sem desenho)
-- ---------------------------------------------------------------------------

local function conceptLine(n, deg)
    return { text = n.label, mandatory = nlinks(deg[n.id] or 0) .. " ›", concept = n.id }
end

function Browser:kgItems(kg)
    if not kg or kg.none then return { info("Esta pasta ainda não tem grafo. Gere no Arborr web.") } end
    local items, deg = {}, Trail.kgDegree(kg)
    if #kg.next.items > 0 then
        items[#items + 1] = header(T("Estudar agora (%1)", #kg.next.items))
        if kg.next.mode == "degree" then items[#items + 1] = info(DEGREE_NOTE) end
        for _, it in ipairs(kg.next.items) do
            local why = str(it.reason) or (it.unlocks > 0 and T("Libera %1", it.unlocks)) or nlinks(it.degree)
            items[#items + 1] = { text = it.label or it.nodeId, mandatory = why .. " ›", concept = it.nodeId }
        end
    end
    local bridges = {}
    for _, b in ipairs(kg.bridges) do
        local n = Trail.kgNode(kg, b.conceptId)
        if n and not n.hidden then bridges[#bridges + 1] = { n = n, reach = b.reach } end
    end
    if #bridges > 0 then
        items[#items + 1] = header(T("Pontes entre trilhas (%1)", #bridges))
        for _, b in ipairs(bridges) do
            items[#items + 1] = { text = b.n.label, mandatory = T("%1 · liga %2 trilhas ›",
                Trail.KG_STATE[Trail.kgState(b.n)], b.reach), concept = b.n.id }
        end
    end
    local by = Trail.kgByState(kg)
    for _, k in ipairs({ "available", "in_progress", "locked", "done" }) do
        if #by[k] > 0 then
            items[#items + 1] = header(T("%1 (%2)", KG_GROUP[k], #by[k]))
            for _, n in ipairs(by[k]) do items[#items + 1] = conceptLine(n, deg) end
        end
    end
    if by.hidden > 0 then
        items[#items + 1] = info(T("%1 conceito(s) oculto(s) no Arborr web não aparece(m) aqui.", by.hidden))
    end
    if #items == 0 then items[1] = info("O grafo está vazio. Gere de novo no Arborr web.") end
    return items
end

function Browser:conceptItems(kg, level)
    local c = kg and not kg.none and Trail.kgNode(kg, level.cid)
    if not c or c.hidden then return { info("Este conceito não está mais no grafo.") } end
    local items = {}
    local nb = Trail.kgNeighbors(kg, c.id)
    -- Uma linha de estado no topo, com o porquê do "travado" (o que falta).
    local state = Trail.kgState(c)
    local line = Trail.KG_STATE[state]
    if state == "locked" then
        local missing = {}
        for _, it in ipairs(nb.needs) do
            if it.node.status ~= "done" then missing[#missing + 1] = it.node.label end
        end
        if #missing > 0 then line = line .. " — conclua antes: " .. table.concat(missing, ", ") end
    end
    items[#items + 1] = info(line)
    if str(c.description) or str(c.note) then
        items[#items + 1] = { text = str(c.note) and "Ler descrição e sua nota" or "Ler descrição",
            mandatory = "›", about = c }
    end
    if #c.refs > 0 then
        items[#items + 1] = header(T("Está nas trilhas (%1)", #c.refs))
        for _, r in ipairs(c.refs) do
            items[#items + 1] = { text = T("%1 — %2", r.nodeLabel or r.nodeId, r.roadmapTitle or "Trilha"),
                mandatory = "abrir ›", topic = { rid = r.roadmapId, nid = r.nodeId } }
        end
    end
    for _, sec in ipairs({ { "needs", "Depende de" }, { "unlocks", "Libera" }, { "related", "Relacionado" } }) do
        local list = nb[sec[1]]
        if #list > 0 then
            items[#items + 1] = header(T("%1 (%2)", sec[2], #list))
            for _, it in ipairs(list) do
                local reason = str(it.edge.reason)
                items[#items + 1] = { text = it.node.label .. (reason and (" — " .. reason) or ""),
                    mandatory = Trail.KG_STATE[Trail.kgState(it.node)] .. " ›", concept = it.node.id,
                    edge = it.edge, from = c, to = it.node }
            end
        end
    end
    if #nb.needs + #nb.unlocks + #nb.related > 0 then
        items[#items + 1] = info("Segure uma conexão para ler por que ela existe.")
    end
    return items
end

--- Conexões de um tópico: as arestas da trilha e, pelo grafo da pasta (se baixado), os conceitos
--- dele e os tópicos de outras trilhas ligados a eles ("Conecta com").
function Browser:linkItems(idx, level)
    local g = self.plugin:cachedGraph(level.rid)
    local n = g and Trail.node(g, level.nid)
    if not n then return { info("Este tópico não existe mais no Arborr.") } end
    local items, locked, byId = {}, Trail.locked(g), {}
    for _, x in ipairs(g.nodes or {}) do byId[x.id] = x end
    local secs = { needs = {}, unlocks = {}, suggested = {} }
    for _, e in ipairs(g.edges or {}) do
        local kind = str(e.kind) or "prereq"
        if kind == "prereq" and e.targetId == n.id then table.insert(secs.needs, byId[e.sourceId]) end
        if kind == "prereq" and e.sourceId == n.id then table.insert(secs.unlocks, byId[e.targetId]) end
        if kind ~= "prereq" and (e.sourceId == n.id or e.targetId == n.id) then
            table.insert(secs.suggested, byId[e.sourceId == n.id and e.targetId or e.sourceId])
        end
    end
    for _, sec in ipairs({ { "needs", "Depende de" }, { "unlocks", "Libera" }, { "suggested", "Sugeridos" } }) do
        if #secs[sec[1]] > 0 then
            items[#items + 1] = header(T("%1 (%2)", sec[2], #secs[sec[1]]))
            for _, x in ipairs(secs[sec[1]]) do
                items[#items + 1] = { text = x.label, mandatory = statusText(g, x, locked) .. " ›",
                    topic = { rid = level.rid, nid = x.id } }
            end
        end
    end
    -- Grafo da pasta: a primeira pasta da trilha cujo grafo já está baixado e ancora este tópico.
    local trail
    for _, r in ipairs(idx.roadmaps or {}) do
        if r.id == level.rid then trail = r end
    end
    local found
    for _, fid in ipairs(trail and type(trail.folderIds) == "table" and trail.folderIds or {}) do
        local kg = self.plugin:cachedKg(fid)
        if kg and not kg.none then
            local concepts = Trail.kgConceptsOfTopic(kg, level.rid, n.id)
            if #concepts > 0 then
                found = true
                items[#items + 1] = header(T("Conceitos deste tópico (%1)", #concepts))
                for _, c in ipairs(concepts) do
                    items[#items + 1] = { text = c.label, mandatory = Trail.KG_STATE[Trail.kgState(c)] .. " ›",
                        go = { kind = "concept", fid = fid, cid = c.id, name = c.label } }
                end
                local links = Trail.kgConnects(kg, level.rid, n.id)
                if #links > 0 then
                    items[#items + 1] = header(T("Conecta com (%1)", #links))
                    for _, l in ipairs(links) do
                        items[#items + 1] = { text = T("%1 — %2", l.ref.nodeLabel or "Tópico", l.ref.roadmapTitle or "Trilha"),
                            mandatory = "via " .. l.concept.label .. " ›",
                            topic = { rid = l.ref.roadmapId, nid = l.ref.nodeId } }
                    end
                end
                break
            end
        end
    end
    if not found then
        items[#items + 1] = info("Conecta com: abra o Grafo de conhecimento da pasta uma vez para ver as ligações com outras trilhas.")
    end
    if #items == 1 and not found then table.insert(items, 1, info("Este tópico não tem conexões na trilha.")) end
    return items
end

--- Busca sem rede em título e conteúdo das trilhas baixadas (uma por vez em memória).
function Browser:searchItems(idx, q)
    local items, needle = {}, lower(q)
    for _, r in ipairs(idx.roadmaps or {}) do
        local g = self.plugin:readTrail(r.id)
        if g then
            local locked = Trail.locked(g)
            local function content(n) return self.plugin:cachedContent(r.id, n.id) end
            for _, hit in ipairs(Trail.search(g, needle, lower, content)) do
                items[#items + 1] = { text = T("%1 — %2", hit.node.label, r.title),
                    mandatory = T("%1 · %2 ›", hit.where, statusText(g, hit.node, locked)),
                    topic = { rid = r.id, nid = hit.node.id } }
            end
        end
    end
    if #items == 0 then
        items[1] = info(T("Nada encontrado para “%1”. A busca olha os títulos das trilhas que você abriu "
            .. "e o conteúdo dos tópicos que você já leu no Kindle.", q))
    end
    return items
end

function Browser:askSearch()
    local dialog
    dialog = InputDialog:new{
        title = "Buscar nas trilhas baixadas",
        input_hint = "palavra do título ou do conteúdo",
        buttons = { {
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Buscar", is_enter_default = true, callback = function()
                local q = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if q == "" then return end
                UIManager:close(dialog)
                self:go({ kind = "search", q = q, name = T("Busca: %1", q) })
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- "Estudar agora" do Início: conceito com 1 lugar nas trilhas abre o tópico; com vários, a página
--- do conceito. Sem o grafo da pasta (e sem rede), abre a pasta como antes.
function Browser:studyNow(s)
    local folder = { kind = "folder", id = s.fid, name = s.folder }
    local p = self.plugin
    if not p:cachedKg(s.fid) and not NetworkMgr:isOnline() then return self:go(folder) end
    if not p:ensureKg(s.fid) then return end
    local c = Trail.kgNode(p:cachedKg(s.fid), s.cid)
    if not c then return self:go(folder) end
    if #c.refs == 1 then return self:openTopic(c.refs[1].roadmapId, c.refs[1].nodeId) end
    self:go({ kind = "concept", fid = s.fid, cid = c.id, name = c.label })
end

function Browser:viewDialog()
    local dialog
    local view = self.plugin:trailView()
    local function pick(key, value, label)
        return { text = (view[key] == value and "✓ " or "") .. label, callback = function()
            UIManager:close(dialog)
            self.plugin:setTrailView(key, value)
            self:refresh(true)
        end }
    end
    dialog = ButtonDialog:new{
        title = "Ver a trilha",
        title_align = "center",
        buttons = {
            { pick("filter", "all", FILTER.all), pick("filter", "pending", FILTER.pending) },
            { pick("filter", "focus", "Modo foco (só destravados)"), pick("filter", "done", FILTER.done) },
            { pick("order", "board", ORDER.board), pick("order", "study", ORDER.study) },
            { { text = "Cancelar", callback = function() UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
end

local function showText(title, text)
    UIManager:show(TextViewer:new{ title = title, text = text, add_default_buttons = true })
end

-- ---------------------------------------------------------------------------
-- Navegação
-- ---------------------------------------------------------------------------

function Browser:refresh(keep_page)
    local title, items, subtitle = self:build(self.level)
    self:switchItemTable(title, items, keep_page and -1 or nil, nil, subtitle)
end

function Browser:go(level)
    if level.kind == "trail" or level.kind == "group" or level.kind == "links" then
        local ok = self.plugin:ensureGraph(level.rid)
        if not ok then return end
    elseif level.kind == "kg" or level.kind == "concept" then
        if not self.plugin:ensureKg(level.fid) then return end
    end
    table.insert(self.levels, { level = self.level, page = self.page })
    self.level = level
    self:refresh()
end

function Browser:onReturn()
    local prev = table.remove(self.levels)
    if not prev then return true end
    self.level = prev.level
    local title, items, subtitle = self:build(self.level)
    self:switchItemTable(title, items, math.max(0, (prev.page - 1) * self.perpage + 1), nil, subtitle)
    return true
end

--- Voltar (tecla Back, X do título): sobe um nível; no Início, fecha.
function Browser:onClose()
    if #self.levels > 0 then return self:onReturn() end
    UIManager:close(self)
    return true
end

function Browser:onMenuSelect(item)
    if item.select_enabled == false then return true end
    if item.topic then
        self:openTopic(item.topic.rid, item.topic.nid)
    elseif item.concept then
        -- Conceito → conceito empilha: Voltar refaz o caminho; o subtítulo mostra por onde veio.
        local n = Trail.kgNode(self.plugin:cachedKg(self.level.fid), item.concept)
        self:go({ kind = "concept", fid = self.level.fid, cid = item.concept, name = n and n.label or "Conceito" })
    elseif item.about then
        local parts = { str(item.about.description) or "Sem descrição." }
        if str(item.about.note) then parts[#parts + 1] = "Sua nota:\n" .. item.about.note end
        showText(item.about.label, table.concat(parts, "\n\n"))
    elseif item.study then
        self:studyNow(item.study)
    elseif item.view then
        self:viewDialog()
    elseif item.search then
        self:askSearch()
    elseif item.refresh then
        self.plugin:refreshAll(function() self:refresh(true) end)
    elseif item.go then
        self:go(item.go)
    end
    return true
end

function Browser:onMenuHold(item)
    local dialog
    local function close() UIManager:close(dialog) end
    local buttons
    if item.topic then
        local t = item.topic
        buttons = {
            { { text = "Abrir", callback = function() close(); self:openTopic(t.rid, t.nid) end } },
            { { text = "Status / checklist", callback = function() close(); self:stateDialog(t.rid, t.nid) end } },
        }
        if self.plugin:cachedContent(t.rid, t.nid) then
            table.insert(buttons, { { text = "Apagar do Kindle", callback = function()
                close()
                self:confirmForget(T("Apagar do Kindle o conteúdo de “%1”?\n\nSó libera espaço neste aparelho: "
                    .. "o tópico continua no Arborr e na trilha. Para ler de novo, abra o tópico com Wi-Fi.",
                    item.text), function() self.plugin:deleteContent(t.rid, t.nid) end)
            end } })
        end
        -- Excluir no Arborr fica por último e separado: é a ação destrutiva de verdade.
        table.insert(buttons, { { text = "Excluir tópico do Arborr", callback = function()
            close(); self:confirmDelete(t.rid, t.nid) end } })
    elseif item.go and item.go.kind == "kg" then
        local kg = self.plugin:cachedKg(item.go.fid)
        if not kg or kg.none then return true end
        buttons = { { { text = "Apagar do Kindle", callback = function()
            close()
            self:confirmForget(T("Apagar do Kindle o grafo de conhecimento de “%1”?\n\nSó libera espaço neste "
                .. "aparelho: o grafo continua no Arborr. Para ver de novo, abra com Wi-Fi.", self.level.name),
                function() self.plugin:deleteKg(item.go.fid) end)
        end } } }
    elseif item.edge then
        local e = item.edge
        local first, second = item.from, item.to
        if e.sourceId ~= first.id then first, second = second, first end
        local arrow = e.kind == "prereq" and T("“%1” vem antes de “%2”.", first.label, second.label)
            or T("“%1” e “%2” se relacionam.", first.label, second.label)
        showText("Por quê?", table.concat({ arrow, str(e.reason) or "", str(e.explanation) or "" }, "\n\n"))
        return true
    elseif item.trail then
        buttons = {
            { { text = "Atualizar trilha", callback = function()
                close()
                self.plugin:refreshTrailNow(item.trail.id, function() self:refresh(true) end)
            end } },
            { { text = "Baixar EPUB", callback = function() close(); self.plugin:downloadTrail(item.trail) end } },
        }
    else
        return true
    end
    buttons[#buttons + 1] = { { text = "Cancelar", callback = close } }
    dialog = ButtonDialog:new{ title = item.text, title_align = "center", buttons = buttons }
    UIManager:show(dialog)
    return true
end

--- Ícone ◐ do título: alterna modo claro/escuro (o X fecha; "Atualizar do Arborr" está no Início).
function Browser:onLeftButtonTap()
    toggleNight()
    return true
end

-- ---------------------------------------------------------------------------
-- Tópico
-- ---------------------------------------------------------------------------

function Browser:trailTitle(rid)
    for _, r in ipairs((self.plugin:index() or {}).roadmaps or {}) do
        if r.id == rid then return r.title end
    end
end

function Browser:openTopic(rid, nid)
    if not self.plugin:ensureGraph(rid) then return end
    local g = self.plugin:cachedGraph(rid)
    local n = g and Trail.node(g, nid)
    if not n then return notify("Este tópico não existe mais no Arborr.") end
    -- Markdown sob demanda: só este tópico é baixado (e fica no Kindle até a pessoa apagar).
    local content = ""
    if n.hasContent ~= false then
        content = self.plugin:ensureContent(rid, nid, function() self:openTopic(rid, nid) end)
        if not content then return end
    end
    self.plugin:remember(rid, nid)
    local book = self.plugin:bookOfTopic(rid, nid)
    local viewer
    local text, format = rendered(topicMarkdown(g, n, self:trailTitle(rid), content))
    viewer = TextViewer:new{
        title = n.label,
        text = text,
        text_format = format,
        add_default_buttons = true,
        buttons_table = {
            {
                { text = "Conexões", callback = function()
                    UIManager:close(viewer)
                    self:go({ kind = "links", rid = rid, nid = nid, name = "Conexões: " .. n.label })
                end },
                { text = "Notas", callback = function() self:editNotes(rid, nid, viewer) end },
                book and { text = "Continuar lendo", callback = function()
                    UIManager:close(viewer)
                    self.plugin:openBook(book)
                end } or nil,
            },
            {
                { id = "state", text = stateLabel(g, n), callback = function() self:stateDialog(rid, nid, viewer) end },
                { text = "Excluir tópico", callback = function() self:confirmDelete(rid, nid, viewer) end },
                { id = "night", text = nightLabel(), callback = toggleNight },
            },
        },
    }
    -- O modo pode mudar por fora (ícone do checklist, gesto, menu do KOReader): o rótulo segue. O
    -- broadcast chega aqui ANTES do KOReader gravar o modo novo — por isso lê no próximo tick.
    function viewer.onToggleNightMode()
        UIManager:nextTick(function()
            local btn = viewer.button_table:getButtonById("night")
            btn:setText(nightLabel(), btn.width)
            UIManager:setDirty(viewer, "ui")
        end)
    end
    UIManager:show(viewer)
end

--- Notas do tópico (ADR 0008): editor em tela cheia; salvar = ação na fila (vai quando houver
--- rede). O leitor fecha e reabre ao sair, para mostrar a nota nova.
function Browser:editNotes(rid, nid, viewer)
    local g = self.plugin:cachedGraph(rid)
    local n = g and Trail.node(g, nid)
    if not n then return notify("Este tópico não existe mais no Arborr.") end
    if viewer then UIManager:close(viewer) end
    local before = str(n.notes) or ""
    local dialog
    dialog = InputDialog:new{
        title = "Notas: " .. n.label,
        input = before,
        fullscreen = true,
        condensed = true,
        allow_newline = true,
        add_nav_bar = true,
        cursor_at_end = true,
        save_callback = function(content)
            if content == before then return false, "Nada mudou." end
            if not self.plugin:act({ kind = "notes", rid = rid, nid = nid, notes = content }) then return false end
            before = content
            self:refresh(true)
            return true, #self.plugin.ops > 0 and "Nota guardada. Vai para o Arborr quando houver Wi-Fi."
                or "Nota salva no Arborr."
        end,
        close_callback = function() self:openTopic(rid, nid) end,
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Depois de uma ação: lista atualizada por baixo e o botão do leitor com o estado novo.
function Browser:afterAction(rid, nid, viewer)
    self:refresh(true)
    if not viewer then return end
    local g = self.plugin:cachedGraph(rid)
    local n = g and Trail.node(g, nid)
    local btn = viewer.button_table and viewer.button_table:getButtonById("state")
    if n and btn then
        btn:setText(stateLabel(g, n), btn.width)
        UIManager:setDirty(viewer, "ui")
    end
end

function Browser:stateDialog(rid, nid, viewer)
    local g = self.plugin:cachedGraph(rid)
    local n = g and Trail.node(g, nid)
    if not n then return notify("Este tópico não existe mais no Arborr.") end
    if #Trail.resources(g, nid) > 0 then return self:checklist(rid, nid, viewer) end

    local locked = Trail.locked(g)[nid] and n.status ~= "done"
    local dialog
    local function button(status)
        local current = n.status == status
        return { {
            text = (current and "✓ " or "") .. Trail.STATUS[status],
            enabled = not current and (status == "not_started" or not locked),
            callback = function()
                UIManager:close(dialog)
                if self.plugin:act({ kind = "status", rid = rid, nid = nid, status = status }) then
                    self:afterAction(rid, nid, viewer)
                end
            end,
        } }
    end
    dialog = ButtonDialog:new{
        title = locked and ("Travado. Conclua antes: " .. table.concat(Trail.blocking(g, nid), ", "))
            or n.label,
        title_align = "center",
        buttons = {
            button("not_started"), button("in_progress"), button("done"),
            { { text = "Cancelar", callback = function() UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
end

function Browser:checklist(rid, nid, viewer)
    local menu
    local function items()
        local g = self.plugin:cachedGraph(rid)
        local list = {}
        for _, r in ipairs(g and Trail.resources(g, nid) or {}) do
            list[#list + 1] = {
                text = (r.checked == true and "☑ " or "☐ ") .. r.title,
                mandatory = TYPE[r.type] or "Outro",
                res = r,
            }
        end
        return list
    end
    menu = Menu:new{
        title = "Checklist",
        subtitle = "Toque para marcar, na ordem",
        item_table = items(),
        covers_fullscreen = true,
        is_borderless = true,
        is_popout = false,
        title_bar_fm_style = true,
        title_bar_left_icon = "appbar.contrast",
        onLeftButtonTap = toggleNight,
        onMenuSelect = function(_, item)
            local ok = self.plugin:act({ kind = "check", rid = rid, nid = nid, id = item.res.id,
                checked = item.res.checked ~= true })
            if ok then
                menu:switchItemTable(nil, items(), -1)
                self:afterAction(rid, nid, viewer)
            end
            return true
        end,
    }
    UIManager:show(menu)
end

--- Apagar só a cópia local (conteúdo de tópico, grafo de pasta): confirma dizendo o que é e que o
--- Arborr não muda; depois, a lista se redesenha.
function Browser:confirmForget(text, fn)
    UIManager:show(ConfirmBox:new{
        text = text,
        ok_text = "Apagar do Kindle",
        ok_callback = function()
            fn()
            self:refresh(true)
            notify("Apagado deste Kindle.", 2)
        end,
    })
end

function Browser:confirmDelete(rid, nid, viewer)
    local g = self.plugin:cachedGraph(rid)
    local n = g and Trail.node(g, nid)
    if not n then return end
    UIManager:show(ConfirmBox:new{
        text = T("Excluir o tópico “%1”?\n\nApaga também o checklist e as conexões dele, aqui e no Arborr. Não dá para desfazer.",
            n.label),
        ok_text = "Excluir tópico",
        ok_callback = function()
            if self.plugin:act({ kind = "delete", rid = rid, nid = nid }) then
                if viewer then UIManager:close(viewer) end
                self:refresh(true)
            end
        end,
    })
end

return Browser
