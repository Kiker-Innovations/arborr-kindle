--[[--
Navegador do Arborr no KOReader: Início → pasta → trilha → (grupo) → tópico.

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
local Menu = require("ui/widget/menu")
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
local function topicMarkdown(g, n, trail_title)
    local out = {}
    local locked = Trail.locked(g)
    local meta = { "**" .. (locked[n.id] and "Travado" or Trail.STATUS[n.status] or "") .. "**" }
    if tonumber(n.estimateMinutes) then meta[#meta + 1] = T("%1 min", n.estimateMinutes) end
    if trail_title then meta[#meta + 1] = trail_title end
    out[#out + 1] = table.concat(meta, " · ")
    if locked[n.id] then
        out[#out + 1] = "Conclua antes: " .. table.concat(Trail.blocking(g, n.id), ", ")
    end
    if str(n.description) then out[#out + 1] = "*" .. n.description .. "*" end
    out[#out + 1] = "---"
    out[#out + 1] = str(n.content) or "Este tópico ainda não tem conteúdo. Escreva no Arborr web."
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
                go = { kind = "folder", id = f.id, name = f.name },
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
    items[#items + 1] = { text = "Atualizar do Arborr", mandatory = "›", refresh = true }
    return items
end

function Browser:folderItems(idx, folder_id)
    local items = {}
    if folder_id then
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
    if not level.gid then
        local nxt = Trail.nextTopic(g)
        if nxt then
            items[#items + 1] = { text = "Próximo: " .. nxt.label, mandatory = "›", bold = true,
                topic = { rid = level.rid, nid = nxt.id } }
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
-- Navegação
-- ---------------------------------------------------------------------------

function Browser:refresh(keep_page)
    local title, items, subtitle = self:build(self.level)
    self:switchItemTable(title, items, keep_page and -1 or nil, nil, subtitle)
end

function Browser:go(level)
    if level.kind == "trail" or level.kind == "group" then
        local ok = self.plugin:ensureGraph(level.rid)
        if not ok then return end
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
        buttons = {
            { { text = "Abrir", callback = function() close(); self:openTopic(item.topic.rid, item.topic.nid) end } },
            { { text = "Status / checklist", callback = function() close(); self:stateDialog(item.topic.rid, item.topic.nid) end } },
            { { text = "Excluir tópico", callback = function() close(); self:confirmDelete(item.topic.rid, item.topic.nid) end } },
        }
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
    self.plugin:remember(rid, nid)
    local viewer
    local text, format = rendered(topicMarkdown(g, n, self:trailTitle(rid)))
    viewer = TextViewer:new{
        title = n.label,
        text = text,
        text_format = format,
        add_default_buttons = true,
        buttons_table = { {
            { id = "state", text = stateLabel(g, n), callback = function() self:stateDialog(rid, nid, viewer) end },
            { text = "Excluir tópico", callback = function() self:confirmDelete(rid, nid, viewer) end },
            { id = "night", text = nightLabel(), callback = toggleNight },
        } },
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
