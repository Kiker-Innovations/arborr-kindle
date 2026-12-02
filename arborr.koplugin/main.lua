--[[--
Arborr para KOReader: o e-reader alimenta a trilha de estudos.

- Pareia o aparelho com a conta (código + QR, RFC 8628), sem digitar senha no e-reader.
- Manda destaques, notas, progresso e tempo de leitura do livro aberto (fila offline).
- Mostra o tópico da trilha ligado ao livro; no fim do livro, oferece concluir o tópico.
- Navegador (`arborr_browser.lua`): Início → pastas → trilhas → tópicos → conteúdo markdown, com
  status, checklist, notas e excluir tópico; grafo de conhecimento da pasta como páginas ligadas
  (só leitura); busca, ordem de estudo e sequência de dias. Tudo lido do cache (funciona sem Wi-Fi)
  e as ações em fila.
- Download da trilha em EPUB.

Nunca liga o Wi-Fi sozinho: em segundo plano só sincroniza se já houver rede (fechar o livro,
suspender, reconectar). Ações do menu pedem a rede como o resto do KOReader.

@module koplugin.Arborr
]]

local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local Device = require("device")
local Dispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local LuaSettings = require("luasettings")
local NetworkMgr = require("ui/network/manager")
local QRMessage = require("ui/widget/qrmessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local util = require("util")
local T = require("ffi/util").template
-- Nomes `arborr_*`: o `package.loaded` é global no KOReader, e um `require("api")` genérico
-- colidiria com o módulo de outro plugin.
local Api = require("arborr_api")
local Browser = require("arborr_browser")
local Queue = require("arborr_queue")
local Trail = require("arborr_trail")
local Update = require("arborr_update")

--- Intervalo entre duas viradas de página acima disto não é leitura (o aparelho ficou parado).
local IDLE_SECONDS = 300
--- Tempo de leitura guardado por livro: 30 dias bastam (o servidor já tem o resto).
local KEEP_DAYS = 30

local Arborr = WidgetContainer:extend{
    name = "arborr",
    -- Carrega também no gerenciador de arquivos: parear, "o que estudar agora" e baixar trilha
    -- não dependem de livro aberto. Tudo que lê o livro confere `self.ui.document`.
    is_doc_only = false,
}

function Arborr:init()
    self.store = LuaSettings:open(DataStorage:getSettingsDir() .. "/arborr.lua")
    self.cfg = self.store:readSetting("cfg") or {}
    self.queue = self.store:readSetting("queue") or { items = {} }
    self.reading = self.store:readSetting("reading") or {}
    self.books = self.store:readSetting("books") or {}
    self.synced = self.store:readSetting("synced") or {}
    -- Chaves (`pos|texto`) dos destaques que existiam na última coleta, por livro: o que sumir
    -- delas foi apagado no aparelho e é apagado no Arborr também.
    self.known = self.store:readSetting("known") or {}
    -- Ações do navegador ainda não confirmadas pelo servidor (status, checklist, excluir), em ordem.
    self.ops = self.store:readSetting("ops") or {}
    self.recent = self.store:readSetting("recent")
    -- Caminho do arquivo de cada livro aberto aqui (por docHash), para "Continuar lendo" a partir do
    -- tópico. À parte de `books` porque o `drain` sobrescreve `books[hash]` com a view do servidor.
    self.files = self.store:readSetting("files") or {}
    self.api = Api.new{ cfg = self.cfg, save = function() self:save() end }
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
end

function Arborr:save()
    self.store:saveSetting("cfg", self.cfg)
    self.store:saveSetting("queue", self.queue)
    self.store:saveSetting("reading", self.reading)
    self.store:saveSetting("books", self.books)
    self.store:saveSetting("synced", self.synced)
    self.store:saveSetting("known", self.known)
    self.store:saveSetting("ops", self.ops)
    self.store:saveSetting("recent", self.recent)
    self.store:saveSetting("files", self.files)
    self.store:flush()
end

function Arborr:onDispatcherRegisterActions()
    Dispatcher:registerAction("arborr_sync", {
        category = "none", event = "ArborrSync", title = "Arborr: sincronizar agora", general = true,
    })
    -- Gesto/atalho para abrir o navegador direto (Configurações › Gestos).
    Dispatcher:registerAction("arborr_open", {
        category = "none", event = "ArborrOpen", title = "Arborr: abrir trilhas", general = true,
    })
end

local function notify(text, timeout)
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout })
end

--- Mostra "aguarde" ANTES da chamada bloqueante (a tela de e-ink só atualiza depois do
--- `forceRePaint`) e fecha ao terminar.
local function busy(text, fn)
    local msg = InfoMessage:new{ text = text }
    UIManager:show(msg)
    UIManager:forceRePaint()
    local ok, err = pcall(fn)
    UIManager:close(msg)
    if not ok then
        logger.err("Arborr:", err)
        notify("Arborr: algo deu errado. Detalhes no crash.log.")
    end
end

-- ---------------------------------------------------------------------------
-- Livro aberto
-- ---------------------------------------------------------------------------

function Arborr:docHash()
    if not self.ui.document then return nil end
    local hash = self.ui.doc_settings and self.ui.doc_settings:readSetting("partial_md5_checksum")
    if not hash and self.ui.document.file then hash = util.partialMD5(self.ui.document.file) end
    return hash
end

function Arborr:bookMeta()
    local props = self.ui.doc_props or {}
    local title = props.display_title or props.title or "Sem título"
    local author = (props.authors or ""):gsub("\n", ", ")
    return title:sub(1, 300), author:sub(1, 300)
end

function Arborr:progress()
    local doc = self.ui.document
    local percent
    if doc.info.has_pages then
        percent = self.ui.paging:getLastPercent()
    else
        percent = self.ui.rolling:getLastPercent()
    end
    local ok, chapter = pcall(function()
        return self.ui.toc:getTocTitleByPage(self.ui:getCurrentPage())
    end)
    percent = math.max(0, math.min(1, tonumber(percent) or 0))
    return { percent = percent, chapter = ok and chapter ~= "" and chapter or nil }
end

--- Posição estável do destaque: xpointer no EPUB; página + coordenada no PDF.
local function positionOf(a)
    if type(a.pos0) == "string" then return a.pos0 end
    if type(a.pos0) == "table" then
        return string.format("p%s:%d,%d", tostring(a.pos0.page or a.pageno),
            math.floor(a.pos0.x or 0), math.floor(a.pos0.y or 0))
    end
    return a.pageno and ("p" .. tostring(a.pageno)) or nil
end

local function cleanText(a)
    local text = a.text or ""
    if util.cleanupSelectedText then text = util.cleanupSelectedText(text) end
    return text:sub(1, 5000)
end

--- Chaves de TODOS os destaques do livro agora (para descobrir os apagados).
function Arborr:currentKeys()
    local keys = {}
    for _, a in ipairs(self.ui.annotation and self.ui.annotation.annotations or {}) do
        if a.drawer then
            local text = cleanText(a)
            if text ~= "" then keys[Queue.key({ pos = positionOf(a), text = text })] = true end
        end
    end
    return keys
end

--- Destaques novos ou editados desde a última vez que entraram na fila.
function Arborr:newHighlights(hash)
    local since = self.synced[hash] or ""
    local latest = since
    local out = {}
    local annotations = self.ui.annotation and self.ui.annotation.annotations or {}
    for _, a in ipairs(annotations) do
        -- Sem `drawer` = marcador de página, não destaque.
        local stamp = a.datetime_updated or a.datetime or ""
        if a.drawer and stamp > since then
            local text = cleanText(a)
            if text ~= "" or (a.note and a.note ~= "") then
                out[#out + 1] = {
                    text = text,
                    note = a.note and a.note ~= "" and a.note:sub(1, 10000) or nil,
                    chapter = a.chapter and a.chapter:sub(1, 300) or nil,
                    page = (a.pageref or a.pageno) and tostring(a.pageref or a.pageno) or nil,
                    pos = positionOf(a),
                    color = a.color,
                    at = a.datetime,
                }
            end
            if stamp > latest then latest = stamp end
        end
    end
    return out, latest
end

-- --- tempo de leitura ---

function Arborr:addReading(secs)
    local hash = self.doc_hash
    if not hash or secs <= 0 then return end
    local day = os.date("%Y-%m-%d")
    local days = self.reading[hash] or {}
    days[day] = math.min(86400, (days[day] or 0) + secs)
    self.reading[hash] = days
end

--- Conta o intervalo desde a última atividade (se não passou do ocioso) e reinicia o relógio.
function Arborr:tick()
    local now = os.time()
    if self.last_activity then
        local delta = now - self.last_activity
        if delta > 0 and delta <= IDLE_SECONDS then self:addReading(delta) end
    end
    self.last_activity = now
end

function Arborr:pruneReading(hash)
    local cutoff = os.date("%Y-%m-%d", os.time() - KEEP_DAYS * 86400)
    for day in pairs(self.reading[hash] or {}) do
        if day < cutoff then self.reading[hash][day] = nil end
    end
end

--- Livro aberto → fila (sem rede). Destaques já enfileirados avançam a marca `synced`.
function Arborr:collect()
    local hash = self.doc_hash
    if not hash then return end
    self:tick()
    self:pruneReading(hash)
    local title, author = self:bookMeta()
    local highlights, latest = self:newHighlights(hash)
    local current = self:currentKeys()
    local deleted = Queue.removed(self.known[hash], current)
    self.known[hash] = current
    Queue.put(self.queue, {
        docHash = hash,
        title = title,
        author = author,
        progress = self:progress(),
        days = self.reading[hash],
        highlights = highlights,
        deleted = deleted,
    })
    self.synced[hash] = latest
    self:save()
end

-- ---------------------------------------------------------------------------
-- Sincronização
-- ---------------------------------------------------------------------------

--- Esvazia a fila em lotes. Rede/5xx/401: para e tenta depois. 4xx de validação: descarta o
--- lote (repetir daria o mesmo erro para sempre e travaria a fila). Devolve `ok, err`.
function Arborr:drain()
    if not self.api:isPaired() then return false, "Pareie o aparelho primeiro." end
    local ops_ok, ops_err = self:drainOps()
    if not ops_ok then return false, ops_err end
    for _ = 1, 20 do
        if not next(self.queue.items or {}) then break end
        local payload, sent = Queue.batch(self.queue)
        local data, err, code = self.api:syncBooks(payload)
        if data then
            Queue.ack(self.queue, sent)
            for _, b in ipairs(data.books or {}) do
                if not self.api:isnull(b.docHash) then self.books[b.docHash] = self.api:plain(b) end
            end
        elseif code and code >= 400 and code < 500 and code ~= 401 and code ~= 429 then
            logger.warn("Arborr: lote recusado e descartado:", code, err)
            Queue.drop(self.queue, sent)
        else
            self:save()
            return false, err
        end
    end
    self:save()
    return true
end

--- Em segundo plano: só se já houver rede. Nunca liga o Wi-Fi.
function Arborr:backgroundSync()
    if not self.api:isPaired() or (not next(self.queue.items or {}) and #self.ops == 0) then return end
    if NetworkMgr:isOnline() then
        local ok, err = self:drain()
        if not ok then logger.info("Arborr: sincronização adiada:", err) end
    end
end

function Arborr:syncNow()
    if self.doc_hash then self:collect() end
    NetworkMgr:runWhenOnline(function()
        busy("Arborr: sincronizando…", function()
            local ok, err = self:drain()
            if ok then
                notify("Arborr: tudo sincronizado.", 3)
            else
                notify("Arborr: " .. tostring(err) .. "\nFica na fila e vai na próxima.")
            end
        end)
    end)
end

function Arborr:onArborrSync()
    self:syncNow()
    return true
end

-- ---------------------------------------------------------------------------
-- Eventos
-- ---------------------------------------------------------------------------

function Arborr:onReaderReady()
    self.doc_hash = self:docHash()
    self.last_activity = os.time()
    local file = self.ui.document and self.ui.document.file
    if self.doc_hash and file and self.files[self.doc_hash] ~= file then
        self.files[self.doc_hash] = file
        self:save()
    end
    -- Atualiza o vínculo do livro (para o menu e o fim do livro) se já houver rede.
    UIManager:scheduleIn(3, function()
        if self.doc_hash and self.api:isPaired() and NetworkMgr:isOnline() then
            self:collect()
            self:backgroundSync()
        end
        self:backgroundUpdateCheck()
    end)
end

function Arborr:onPageUpdate()
    if self.doc_hash then self:tick() end
end

function Arborr:onAnnotationsModified()
    if not self.doc_hash then return end
    -- Junta rajadas (destacar várias frases seguidas) num envio só. A tarefa nasce ANTES do
    -- `unschedule`: `unschedule(nil)` é assert no KOReader em modo debug (achado no simulador).
    self.annotationsTask = self.annotationsTask or function()
        self:collect()
        self:backgroundSync()
    end
    UIManager:unschedule(self.annotationsTask)
    UIManager:scheduleIn(15, self.annotationsTask)
end

function Arborr:onSuspend()
    if self.doc_hash then
        self:collect()
        self:backgroundSync()
    end
    -- Aparelho dormindo não está lendo.
    self.last_activity = nil
end

function Arborr:onResume()
    if self.doc_hash then self.last_activity = os.time() end
end

function Arborr:onCloseDocument()
    if self.annotationsTask then UIManager:unschedule(self.annotationsTask) end
    if self.doc_hash then
        self:collect()
        self:backgroundSync()
    end
    self.doc_hash = nil
end

function Arborr:onNetworkConnected()
    UIManager:scheduleIn(2, function()
        self:backgroundSync()
        self:backgroundUpdateCheck()
    end)
end

function Arborr:onEndOfBook()
    local b = self.doc_hash and self.books[self.doc_hash]
    local link = b and not self.api:isnull(b.link) and b.link
    if not link or not link.canComplete then return end
    -- Depois do diálogo de fim de livro do próprio KOReader, por cima dele.
    UIManager:scheduleIn(1, function()
        UIManager:show(ConfirmBox:new{
            text = T("Fim do livro.\n\nMarcar “%1” como concluído no tópico “%2” (%3)?",
                link.resourceTitle, link.nodeLabel, link.roadmapTitle),
            ok_text = "Concluir",
            ok_callback = function() self:completeTopic(b) end,
        })
    end)
end

function Arborr:onFlushSettings()
    self:save()
end

function Arborr:onCloseWidget()
    if self.pollTask then UIManager:unschedule(self.pollTask) end
    if self.annotationsTask then UIManager:unschedule(self.annotationsTask) end
end

-- ---------------------------------------------------------------------------
-- Pareamento (RFC 8628)
-- ---------------------------------------------------------------------------

function Arborr:stopPairing()
    if self.pollTask then UIManager:unschedule(self.pollTask) end
    self.pollTask = nil
    if self.pairDialog then UIManager:close(self.pairDialog) end
    self.pairDialog = nil
end

function Arborr:pair()
    NetworkMgr:runWhenOnline(function()
        local name = (T("%1 (KOReader)", Device.model or "Aparelho")):sub(1, 60)
        local res, err
        busy("Arborr: pedindo código…", function() res, err = self.api:startPairing(name) end)
        if not res then return notify("Arborr: " .. tostring(err)) end

        local interval = tonumber(res.interval) or 5
        local deadline = os.time() + (tonumber(res.expires_in) or 600)
        local where = res.verification_uri:gsub("^https?://", "")
        self.pairDialog = ButtonDialog:new{
            title = T("No celular, já logado no Arborr, abra\n%1\ne digite o código:\n\n%2\n\nVale 10 minutos.",
                where, res.user_code),
            title_align = "center",
            buttons = {{
                {
                    text = "Mostrar QR",
                    callback = function()
                        -- Sem width/height o QRMessage desenha no tamanho nativo (alguns pixels):
                        -- ilegível para a câmera. 80% do lado menor da tela.
                        local side = math.floor(math.min(Device.screen:getWidth(), Device.screen:getHeight()) * 0.8)
                        UIManager:show(QRMessage:new{
                            text = res.verification_uri_complete,
                            title = res.user_code,
                            width = side,
                            height = side,
                        })
                    end,
                },
                { text = "Cancelar", callback = function() self:stopPairing() end },
            }},
        }
        UIManager:show(self.pairDialog)

        self.pollTask = function()
            if os.time() > deadline then
                self:stopPairing()
                return notify("Arborr: o código venceu. Pareie de novo.")
            end
            local status = self.api:pollPairing(res.device_code)
            if status == "ok" then
                self:stopPairing()
                notify("Arborr: aparelho conectado.", 3)
                if self.doc_hash then self:collect() end
                self:backgroundSync()
            elseif status == "access_denied" then
                self:stopPairing()
                notify("Arborr: o pedido foi recusado no celular.")
            elseif status == "expired_token" then
                self:stopPairing()
                notify("Arborr: o código venceu. Pareie de novo.")
            else
                -- RFC 8628 §3.5: `slow_down` soma 5 s ao intervalo, para sempre.
                if status == "slow_down" then interval = interval + 5 end
                UIManager:scheduleIn(interval, self.pollTask)
            end
        end
        UIManager:scheduleIn(interval, self.pollTask)
    end)
end

function Arborr:unpair()
    UIManager:show(ConfirmBox:new{
        text = "Desconectar este aparelho do Arborr?\n\n"
            .. "Destaques e leitura ainda não enviados continuam guardados e vão quando você parear de novo. "
            .. "As trilhas guardadas e as ações na fila são apagadas.",
        ok_text = "Desconectar",
        ok_callback = function()
            self.api:forget()
            self:clearBrowser()
            notify("Arborr: aparelho desconectado. Para revogar de vez, remova-o em arborr.com.br/kindle.")
        end,
    })
end

-- ---------------------------------------------------------------------------
-- Tópico do livro
-- ---------------------------------------------------------------------------

function Arborr:completeTopic(b)
    local link = b.link
    NetworkMgr:runWhenOnline(function()
        busy("Arborr: concluindo…", function()
            local data, err = self.api:checkResource(link.roadmapId, link.resourceId)
            if not data then return notify("Arborr: " .. tostring(err)) end
            link.resourceChecked = true
            link.canComplete = false
            link.nodeStatus = data.status or link.nodeStatus
            self:save()
            if data.status == "done" then
                notify(T("Tópico “%1” concluído no Arborr.", link.nodeLabel))
            else
                notify(T("Livro marcado. O tópico “%1” ainda tem outros itens.", link.nodeLabel))
            end
        end)
    end)
end

local STATUS = { not_started = "não iniciado", in_progress = "em andamento", done = "concluído" }

function Arborr:showTopic()
    if not self.api:isPaired() then return self:pair() end
    self:collect()
    NetworkMgr:runWhenOnline(function()
        local _, err
        busy("Arborr: buscando o tópico…", function() _, err = self:drain() end)
        local b = self.books[self.doc_hash]
        if not b then
            return notify("Arborr: o livro ainda não chegou ao Arborr. " .. tostring(err or ""))
        end
        if not self.api:isnull(b.link) then
            return self:showLinked(b)
        end
        local list, serr
        busy("Arborr: procurando nas suas trilhas…", function() list, serr = self.api:suggestions(b.id) end)
        if not list then return notify("Arborr: " .. tostring(serr)) end
        self:showSuggestions(b, list)
    end)
end

function Arborr:showLinked(b)
    local l = b.link
    local percent = self.api:isnull(b.percent) and 0 or math.floor((b.percent or 0) * 100 + 0.5)
    local minutes = math.floor((b.readingSeconds or 0) / 60 + 0.5)
    local estimate = self.api:isnull(l.estimateMinutes) and "" or T(" (estimativa: %1 min)", l.estimateMinutes)
    local buttons = {}
    if l.canComplete then
        buttons[#buttons + 1] = { { text = "Concluir tópico", callback = function()
            UIManager:close(self.topicDialog)
            self:completeTopic(b)
        end } }
    end
    buttons[#buttons + 1] = { { text = "Fechar", callback = function() UIManager:close(self.topicDialog) end } }
    self.topicDialog = ButtonDialog:new{
        title = T("%1\n\nTrilha: %2\nTópico: %3 (%4)\nLido: %5%\nLeitura: %6 min%7",
            l.resourceTitle, l.roadmapTitle, l.nodeLabel, STATUS[l.nodeStatus] or l.nodeStatus,
            percent, minutes, estimate),
        buttons = buttons,
    }
    UIManager:show(self.topicDialog)
end

function Arborr:showSuggestions(b, list)
    local buttons = {}
    for _, s in ipairs(list) do
        buttons[#buttons + 1] = { {
            text = T("%1 — %2", s.nodeLabel, s.roadmapTitle),
            callback = function()
                UIManager:close(self.topicDialog)
                local view, err
                busy("Arborr: vinculando…", function() view, err = self.api:linkBook(b.id, s.roadmapId, s.resourceId) end)
                if not view then return notify("Arborr: " .. tostring(err)) end
                self.books[self.doc_hash] = self.api:plain(view)
                self:save()
                self:showLinked(self.books[self.doc_hash])
            end,
        } }
    end
    buttons[#buttons + 1] = { { text = "Fechar", callback = function() UIManager:close(self.topicDialog) end } }
    self.topicDialog = ButtonDialog:new{
        title = #list > 0 and "Este livro ainda não está em nenhum tópico. É um destes?"
            or ("Nenhum tópico com um livro parecido nas suas trilhas.\n\n"
                .. "Adicione o livro como recurso do tópico no Arborr, ou vincule em arborr.com.br/kindle."),
        buttons = buttons,
    }
    UIManager:show(self.topicDialog)
end

-- ---------------------------------------------------------------------------
-- Navegador: dados (cache em disco, fila de ações, rede). A tela é o `arborr_browser.lua`.
-- ---------------------------------------------------------------------------

--- Trilha baixada há mais que isto é rebaixada ao abrir — só se o Wi-Fi já estiver ligado.
local GRAPH_STALE = 300

function Arborr:cacheDir()
    local dir = DataStorage:getSettingsDir() .. "/arborr"
    util.makePath(dir)
    return dir
end

local function safeId(id)
    -- Id vira nome de arquivo: só UUID (letras, números, hífen). Nada de `..` nem `/`.
    return (tostring(id):gsub("[^%w%-]", ""))
end

--- Outra conta (desconectar, trocar de servidor): trilhas em cache e ações na fila eram da conta
--- antiga — não podem aparecer nem ser enviadas para a nova.
function Arborr:clearBrowser()
    local dir = DataStorage:getSettingsDir() .. "/arborr"
    if util.pathExists(dir) then require("ffi/util").purgeDir(dir) end
    self._index, self._graph, self._graph_id, self._kg, self._kg_id = nil, nil, nil, nil, nil
    self.ops, self.recent, self.files = {}, nil, {}
    self.cfg.acted_at, self.cfg.view = nil, nil
    self:save()
end

function Arborr:index()
    if not self._index then
        self._index = Trail.read(self:cacheDir() .. "/index.json", self.api.json.decode)
    end
    return self._index
end

function Arborr:cachedGraph(rid)
    if not (self._graph and self._graph_id == rid) then
        self._graph_id = rid
        self._graph = Trail.read(self:cacheDir() .. "/trail-" .. safeId(rid) .. ".json", self.api.json.decode)
        -- Cache da 0.5 com o markdown de todos os tópicos: fica só a estrutura (libera espaço).
        if self._graph and Trail.stripContent(self._graph) then self:storeGraph(rid, self._graph) end
    end
    return self._graph
end

-- Markdown de cada tópico: um arquivo por tópico, baixado só quando a pessoa abre o tópico (ADR
-- 0009) — trilhas inteiras no e-reader encheriam o armazenamento. Apagável por tópico.

function Arborr:contentPath(rid, nid)
    return self:cacheDir() .. "/conteudo-" .. safeId(rid) .. "-" .. safeId(nid) .. ".md"
end

--- Markdown já baixado do tópico, ou `nil`.
function Arborr:cachedContent(rid, nid)
    local f = io.open(self:contentPath(rid, nid), "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

--- Online: baixa o markdown de um tópico. `ok, err`.
function Arborr:fetchContent(rid, nid)
    local data, err = self.api:topicContent(rid, nid)
    if not data then return false, err end
    local text = type(data.content) == "string" and data.content or ""
    Trail.write(self:contentPath(rid, nid), text, function(t) return t end)
    return true
end

--- Igual ao `ensureGraph`, para o markdown de um tópico: devolve o texto se dá para abrir AGORA
--- (do disco; rebaixa se velho e o Wi-Fi já está ligado). Sem o arquivo e sem rede, pede o Wi-Fi
--- (é ação da pessoa) e chama `retry` depois.
function Arborr:ensureContent(rid, nid, retry)
    local path = self:contentPath(rid, nid)
    local text = self:cachedContent(rid, nid)
    if text then
        local at = require("libs/libkoreader-lfs").attributes(path, "modification") or 0
        if NetworkMgr:isOnline() and os.time() - at > GRAPH_STALE then
            busy("Arborr: atualizando o tópico…", function() self:fetchContent(rid, nid) end)
            text = self:cachedContent(rid, nid) or text
        end
        return text
    end
    local function fetch()
        local ok, err
        busy("Arborr: baixando o tópico…", function() ok, err = self:fetchContent(rid, nid) end)
        if not ok then
            notify("Arborr: não deu para baixar o tópico (" .. tostring(err) .. "). Tente de novo com Wi-Fi.")
        end
        return ok
    end
    if NetworkMgr:isOnline() then
        return fetch() and self:cachedContent(rid, nid) or nil
    end
    NetworkMgr:runWhenOnline(function()
        if fetch() and retry then retry() end
    end)
end

--- Apagar do Kindle (só o arquivo local; no Arborr nada muda).
function Arborr:deleteContent(rid, nid)
    os.remove(self:contentPath(rid, nid))
end

function Arborr:deleteKg(fid)
    os.remove(self:cacheDir() .. "/kg-" .. safeId(fid) .. ".json")
    if self._kg_id == fid then self._kg, self._kg_id = nil, nil end
end

--- Lê uma trilha do disco SEM trocar a trilha em memória (a busca passa por todas, uma por vez).
--- Pode ser um cache da 0.5 com o markdown dentro: a busca usa só o que veio de `cachedContent`.
function Arborr:readTrail(rid)
    return Trail.read(self:cacheDir() .. "/trail-" .. safeId(rid) .. ".json", self.api.json.decode)
end

--- Como a lista da trilha aparece (filtro e ordem), lembrado entre aberturas — vale para todas.
function Arborr:trailView()
    local v = type(self.cfg.view) == "table" and self.cfg.view or {}
    return { filter = v.filter or "all", order = v.order or "board" }
end

function Arborr:setTrailView(key, value)
    local v = self:trailView()
    v[key] = value
    self.cfg.view = v
    self:save()
end

function Arborr:storeGraph(rid, g)
    self._graph_id, self._graph = rid, g
    Trail.write(self:cacheDir() .. "/trail-" .. safeId(rid) .. ".json", g, self.api.json.encode)
end

-- Grafo de conhecimento da pasta: um por vez em memória, compactado no disco (`kg-<pasta>.json`).
-- Pasta sem grafo (404) também vai para o cache, como `{ none = true }`: sem rede, a tela ainda
-- sabe dizer "gere no Arborr web" — e falha de rede nunca vira "sem grafo".

local NO_KG = "Esta pasta ainda não tem grafo de conhecimento. Gere no Arborr web, na página da pasta."

function Arborr:cachedKg(fid)
    if not (self._kg and self._kg_id == fid) then
        self._kg_id = fid
        self._kg = Trail.read(self:cacheDir() .. "/kg-" .. safeId(fid) .. ".json", self.api.json.decode)
    end
    return self._kg
end

--- Online: baixa e compacta o grafo da pasta. `ok, err`.
function Arborr:fetchKg(fid)
    local view, err, code = self.api:knowledgeGraph(fid)
    local kg
    if code == 404 then
        kg = { none = true }
    elseif not view then
        return false, err
    else
        kg = Trail.kgCompact(view)
    end
    kg._fetched_at = os.time()
    self._kg_id, self._kg = fid, kg
    Trail.write(self:cacheDir() .. "/kg-" .. safeId(fid) .. ".json", kg, self.api.json.encode)
    return true
end

--- O estado dos conceitos é derivado no servidor (nunca recalculado aqui): ação num tópico feita
--- depois do download, ou ainda na fila, deixa o grafo em cache possivelmente velho.
function Arborr:kgOutdated(kg)
    return #self.ops > 0 or (tonumber(kg._fetched_at) or 0) < (tonumber(self.cfg.acted_at) or 0)
end

--- Igual ao `ensureGraph`, para o grafo da pasta. Devolve se dá para abrir AGORA.
function Arborr:ensureKg(fid, retry)
    local kg = self:cachedKg(fid)
    if kg then
        local old = os.time() - (tonumber(kg._fetched_at) or 0) > GRAPH_STALE
        if NetworkMgr:isOnline() and (old or self:kgOutdated(kg)) then
            busy("Arborr: atualizando o grafo…", function()
                self:drainOps()
                self:fetchKg(fid)
            end)
            kg = self:cachedKg(fid)
        end
        if kg.none then
            notify(NO_KG)
            return false
        end
        return true
    end
    local function fetch()
        local ok, err
        busy("Arborr: baixando o grafo…", function() ok, err = self:fetchKg(fid) end)
        if not ok then
            notify("Arborr: não deu para baixar o grafo (" .. tostring(err) .. "). Tente de novo com Wi-Fi.")
            return false
        end
        if self._kg.none then
            notify(NO_KG)
            return false
        end
        return true
    end
    if NetworkMgr:isOnline() then return fetch() end
    NetworkMgr:runWhenOnline(function()
        if fetch() and retry then retry() end
    end)
    return false
end

--- Online: baixa pastas, trilhas e "estudar agora". `ok, err`.
function Arborr:fetchIndex()
    local folders, err = self.api:folders()
    if not folders then return false, err end
    local roadmaps, rerr = self.api:roadmaps()
    if not roadmaps then return false, rerr end
    -- A recomendação depende do grafo de conhecimento de cada pasta: sem ela, a tela segue.
    local next_up = self.api:nextUp()
    -- Sequência de dias (ADR 0008): servidor antigo responde 403 e a linha só não aparece.
    local completions = self.api:completions(60)
    local old = self:index() or {}
    self._index = { folders = folders, roadmaps = roadmaps, next_up = next_up or old.next_up or {},
        completions = completions or old.completions, fetched_at = os.time() }
    Trail.write(self:cacheDir() .. "/index.json", self._index, self.api.json.encode)
    return true
end

--- Online: baixa uma trilha e reaplica o que ainda está na fila (o servidor não viu).
function Arborr:fetchGraph(rid)
    local g, err = self.api:graph(rid)
    if not g then return false, err end
    g._fetched_at = os.time()
    Trail.replay(g, self.ops, rid)
    self:storeGraph(rid, g)
    return true
end

--- Garante a trilha no cache. Com cache: abre na hora (rebaixa se velha e o Wi-Fi já está
--- ligado). Sem cache: baixa — e se não houver rede, pede o Wi-Fi (é ação da pessoa) e chama
--- `retry` depois. Devolve se dá para abrir AGORA.
function Arborr:ensureGraph(rid, retry)
    local g = self:cachedGraph(rid)
    if g then
        if NetworkMgr:isOnline() and os.time() - (tonumber(g._fetched_at) or 0) > GRAPH_STALE then
            busy("Arborr: atualizando a trilha…", function()
                self:drainOps()
                self:fetchGraph(rid)
            end)
        end
        return true
    end
    local function fetch()
        local ok, err
        busy("Arborr: baixando a trilha…", function() ok, err = self:fetchGraph(rid) end)
        if not ok then notify("Arborr: " .. tostring(err)) end
        return ok
    end
    if NetworkMgr:isOnline() then return fetch() end
    NetworkMgr:runWhenOnline(function()
        if fetch() and retry then retry() end
    end)
    return false
end

function Arborr:refreshTrailNow(rid, done)
    NetworkMgr:runWhenOnline(function()
        local ok, err
        busy("Arborr: atualizando a trilha…", function()
            self:drainOps()
            ok, err = self:fetchGraph(rid)
        end)
        if not ok then return notify("Arborr: " .. tostring(err)) end
        if done then done() end
    end)
end

--- "Atualizar do Arborr": manda a fila, rebaixa o índice e a trilha aberta por último.
function Arborr:refreshAll(done)
    NetworkMgr:runWhenOnline(function()
        local ok, err
        busy("Arborr: atualizando…", function()
            self:drainOps()
            ok, err = self:fetchIndex()
            if ok and self._graph_id then self:fetchGraph(self._graph_id) end
        end)
        if not ok then return notify("Arborr: " .. tostring(err)) end
        if done then done() end
    end)
end

--- Livro deste aparelho vinculado ao tópico (recurso "livro" ligado pelo plugin ou pelo web).
--- `{ title, path? }` — `path` nil = o livro nunca foi aberto aqui desde a 0.5.
function Arborr:bookOfTopic(rid, nid)
    for hash, b in pairs(self.books) do
        local link = type(b) == "table" and b.link
        if type(link) == "table" and link.roadmapId == rid and link.nodeId == nid then
            return { title = b.title or "Livro", path = self.files[hash] }
        end
    end
end

--- Abre o livro no leitor (troca de documento se já houver um aberto).
function Arborr:openBook(book)
    if not book.path then
        return notify(T("“%1”: abra o livro uma vez pela biblioteca para o Arborr lembrar onde ele está.",
            book.title))
    end
    if not util.fileExists(book.path) then
        return notify(T("“%1” não está mais neste aparelho:\n%2\n\nCopie o arquivo de novo e abra pela biblioteca.",
            book.title, book.path))
    end
    if self.browser then UIManager:close(self.browser) end
    -- `openFile` (KOReader ≥ 2024) troca de documento no leitor ou abre da biblioteca.
    local ok, fmu = pcall(require, "apps/filemanager/filemanagerutil")
    if ok and fmu.openFile then return fmu.openFile(self.ui, book.path) end
    require("apps/reader/readerui"):showReader(book.path)
end

function Arborr:freshness()
    local idx = self:index()
    if not idx then return "" end
    local when = Trail.ago(os.time() - (tonumber(idx.fetched_at) or 0))
    local text = NetworkMgr:isOnline() and T("Atualizado %1", when) or T("Sem Wi-Fi · atualizado %1", when)
    local n = #self.ops
    if n > 0 then text = text .. T(" · %1 na fila", n) end
    return text
end

function Arborr:remember(rid, nid)
    self.recent = { rid = rid, nid = nid }
    self:save()
end

--- Último tópico aberto, se ainda existe na trilha baixada ("Continuar" no Início).
function Arborr:recentTopic()
    local r = self.recent
    if not (r and r.rid) then return nil end
    local g = self:cachedGraph(r.rid)
    local n = g and Trail.node(g, r.nid)
    if not n then return nil end
    return { rid = r.rid, nid = r.nid, label = n.label }
end

--- Ação da pessoa (status, checklist, excluir tópico): valida com as regras do servidor, aplica
--- na hora no cache, enfileira e — se o Wi-Fi já estiver ligado — manda. Sem rede, fica na fila
--- e vai na próxima sincronização (nunca liga o Wi-Fi sozinho).
function Arborr:act(op)
    local g = self:cachedGraph(op.rid)
    if not g then return false end
    local ok, why
    if op.kind == "status" then
        ok, why = Trail.canSetStatus(g, op.nid, op.status)
    elseif op.kind == "check" then
        ok, why = Trail.canCheck(g, op.id, op.checked)
    elseif op.kind == "notes" then
        ok, why = Trail.canNotes(g, op.nid, op.notes)
    else
        ok, why = Trail.node(g, op.nid) ~= nil, "o tópico não existe mais"
    end
    if not ok then
        notify("Arborr: " .. why .. ".")
        return false
    end
    Trail.apply(g, op)
    self:storeGraph(op.rid, g)
    Trail.opPut(self.ops, op)
    -- ponytail: marca global — qualquer ação deixa TODO grafo de pasta "possivelmente velho". Basta:
    -- rebaixar um grafo custa uma requisição, e saber a pasta de cada trilha não vale o código.
    if op.kind ~= "notes" then self.cfg.acted_at = os.time() end
    self:save()
    if NetworkMgr:isOnline() then
        local rejected
        busy("Arborr: salvando…", function()
            rejected = select(3, self:drainOps())
        end)
        if rejected and #rejected > 0 then notify("Arborr: " .. table.concat(rejected, "\n")) end
    end
    return true
end

local function sendOp(api, op)
    if op.kind == "status" then return api:setStatus(op.rid, op.nid, op.status) end
    if op.kind == "check" then return api:checkResource(op.rid, op.id, op.checked) end
    if op.kind == "notes" then return api:setNotes(op.rid, op.nid, op.notes) end
    return api:deleteNode(op.rid, op.nid)
end

--- Manda a fila de ações NA ORDEM. 4xx = o servidor recusou (trava/ordem mudou no web, tópico
--- sumiu): sai da fila e a trilha é rebaixada para a tela voltar à verdade. Rede/5xx/401/429:
--- para e tenta depois. `ok, err, rejected`.
function Arborr:drainOps()
    if not self.api:isPaired() then return false, "Pareie o aparelho primeiro." end
    local rejected, stale = {}, {}
    while self.ops[1] do
        local op = self.ops[1]
        local data, err, code = sendOp(self.api, op)
        if data or (code == 404 and op.kind == "delete") then
            Trail.opDone(self.ops, op)
        elseif code and code >= 400 and code < 500 and code ~= 401 and code ~= 429 then
            logger.warn("Arborr: ação recusada:", op.kind, code, err)
            Trail.opDone(self.ops, op)
            -- Nota recusada sai da fila: o texto vai na mensagem para a pessoa não perdê-lo.
            rejected[#rejected + 1] = op.kind == "notes"
                and T("%1. A nota não foi salva:\n%2", tostring(err), op.notes:sub(1, 500))
                or tostring(err)
            stale[op.rid] = true
        else
            self:save()
            return false, err, rejected
        end
    end
    self:save()
    for rid in pairs(stale) do self:fetchGraph(rid) end
    return true, nil, rejected
end

function Arborr:openBrowser(levels, level)
    if not self.api:isPaired() then return self:pair() end
    local function show()
        if self.browser then UIManager:close(self.browser) end
        self.browser = Browser:new{
            plugin = self,
            levels = levels,
            level = level,
            -- Girar a tela: o Menu fecha e chama isto; reabre no mesmo nível.
            _manager = self,
            _recreate_func = function()
                local b = self.browser
                self:openBrowser(b and b.levels, b and b.level)
            end,
        }
        UIManager:show(self.browser)
    end
    if self:index() then
        if NetworkMgr:isOnline() and not levels then
            busy("Arborr: atualizando…", function()
                self:drainOps()
                self:fetchIndex()
            end)
        end
        return show()
    end
    NetworkMgr:runWhenOnline(function()
        local ok, err
        busy("Arborr: buscando suas trilhas…", function() ok, err = self:fetchIndex() end)
        if not ok then return notify("Arborr: " .. tostring(err)) end
        show()
    end)
end

function Arborr:onArborrOpen()
    self:openBrowser()
    return true
end

local function slug(s)
    s = (s or "trilha"):lower():gsub("[^%w]+", "-"):gsub("^-+", ""):gsub("-+$", "")
    return s ~= "" and s:sub(1, 60) or "trilha"
end

function Arborr:downloadTrail(r)
    local home = G_reader_settings:readSetting("home_dir") or Device.home_dir or DataStorage:getDataDir()
    local dir = home .. "/Arborr"
    util.makePath(dir)
    local path = dir .. "/" .. slug(r.title) .. ".epub"
    local part = path .. ".part"
    busy(T("Arborr: baixando “%1”…", r.title), function()
        -- Baixa em `.part` e só renomeia no fim: queda de rede no meio não deixa um EPUB quebrado
        -- com o nome certo na biblioteca.
        local data, err = self.api:downloadEpub(r.id, part)
        if not data then
            os.remove(part)
            return notify("Arborr: " .. tostring(err))
        end
        os.remove(path)
        os.rename(part, path)
        notify(T("Salvo em %1", path))
    end)
end

function Arborr:editServer()
    local dialog
    dialog = InputDialog:new{
        title = "Servidor do Arborr",
        input = self.api:baseUrl(),
        description = "Só mude para testar com um Arborr local.",
        buttons = {{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            {
                text = "Salvar",
                is_enter_default = true,
                callback = function()
                    local url = dialog:getInputText():gsub("%s+", "")
                    self.cfg.base_url = url ~= "" and url or nil
                    -- Outro servidor = outra conta: o token daqui não vale lá.
                    self.api:forget()
                    self:clearBrowser()
                    UIManager:close(dialog)
                end,
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- ---------------------------------------------------------------------------
-- Atualização do plugin (sem cabo)
-- ---------------------------------------------------------------------------

--- Consulta a última release. `latest` fica em `cfg.update` (persistido) quando é mais nova.
function Arborr:checkUpdate()
    local rel, err = self.api:getUrl(Update.LATEST_URL)
    self.cfg.update = self.cfg.update or {}
    self.cfg.update.checked_at = os.time()
    if not rel then
        self:save()
        return nil, err
    end
    local found = Update.fromRelease(self.api:plain(rel))
    self.cfg.update.latest = (found and Update.newer(found.version, Api.VERSION)) and found or nil
    self:save()
    return self.cfg.update.latest
end

--- Uma vez por dia, só com rede já ligada. Avisa uma vez por versão nova.
function Arborr:backgroundUpdateCheck()
    local last = self.cfg.update and self.cfg.update.checked_at or 0
    if os.time() - last < Update.CHECK_EVERY or not NetworkMgr:isOnline() then return end
    local latest = self:checkUpdate()
    if latest and self.cfg.update.notified ~= latest.version then
        self.cfg.update.notified = latest.version
        self:save()
        notify(T("Arborr: versão %1 disponível.\nFerramentas › Arborr › Atualizar.", latest.version), 6)
    end
end

function Arborr:installUpdate(latest)
    NetworkMgr:runWhenOnline(function()
        local zip = DataStorage:getDataDir() .. "/cache/arborr-update.zip"
        util.makePath(DataStorage:getDataDir() .. "/cache")
        local count, err
        busy(T("Arborr: baixando a versão %1…", latest.version), function()
            local ok, derr = self.api:getUrl(latest.url, zip)
            if not ok then
                err = derr
                return
            end
            count, err = Update.install(zip, self.path, {
                open = function(path)
                    local reader = require("ffi/archiver").Reader:new()
                    if reader:open(path) then return reader end
                    return nil, reader.err
                end,
                makePath = util.makePath,
                purgeDir = function(dir)
                    if util.pathExists(dir) then require("ffi/util").purgeDir(dir) end
                end,
            })
        end)
        os.remove(zip)
        if not count then return notify("Arborr: a atualização falhou, nada mudou.\n" .. tostring(err)) end
        self.cfg.update.latest = nil
        self:save()
        UIManager:askForRestart(T("Arborr atualizado para a versão %1. Reinicie o KOReader para usar a versão nova.",
            latest.version))
    end)
end

--- Menu: com versão nova conhecida, confirma e instala; sem, procura agora.
function Arborr:updateMenuAction()
    local latest = self.cfg.update and self.cfg.update.latest
    if latest then
        local notes = latest.notes ~= "" and ("\n\n" .. latest.notes:sub(1, 600)) or ""
        return UIManager:show(ConfirmBox:new{
            text = T("Atualizar o Arborr da versão %1 para a %2?%3", Api.VERSION, latest.version, notes),
            ok_text = "Atualizar",
            ok_callback = function() self:installUpdate(latest) end,
        })
    end
    NetworkMgr:runWhenOnline(function()
        local found, err
        busy("Arborr: procurando atualização…", function() found, err = self:checkUpdate() end)
        if found then return self:updateMenuAction() end
        notify(err and ("Arborr: " .. tostring(err))
            or T("Arborr: você já tem a versão mais nova (%1).", Api.VERSION), 4)
    end)
end

-- ---------------------------------------------------------------------------
-- Menu
-- ---------------------------------------------------------------------------

function Arborr:addToMainMenu(menu_items)
    menu_items.arborr = {
        text = "Arborr",
        sorting_hint = "tools",
        sub_item_table_func = function()
            local paired = self.api:isPaired()
            local items = {
                {
                    text = "Abrir trilhas",
                    enabled_func = function() return self.api:isPaired() end,
                    keep_menu_open = false,
                    callback = function() self:openBrowser() end,
                },
                {
                    text = paired and "Aparelho conectado — desconectar" or "Parear com o Arborr",
                    keep_menu_open = false,
                    callback = function()
                        if self.api:isPaired() then self:unpair() else self:pair() end
                    end,
                },
            }
            if self.ui.document then
                items[#items + 1] = {
                    text = "Tópico deste livro",
                    enabled_func = function() return self.api:isPaired() end,
                    callback = function() self:showTopic() end,
                }
            end
            items[#items + 1] = {
                text_func = function()
                    local n = Queue.pending(self.queue) + #self.ops
                    return n > 0 and T("Sincronizar agora (%1 na fila)", n) or "Sincronizar agora"
                end,
                enabled_func = function() return self.api:isPaired() end,
                callback = function() self:syncNow() end,
            }
            items[#items + 1] = {
                text_func = function()
                    local latest = self.cfg.update and self.cfg.update.latest
                    return latest and T("Atualizar Arborr (%1 → %2)", Api.VERSION, latest.version)
                        or T("Procurar atualização (versão %1)", Api.VERSION)
                end,
                keep_menu_open = false,
                callback = function() self:updateMenuAction() end,
            }
            items[#items + 1] = {
                text = "Servidor",
                separator = true,
                callback = function() self:editServer() end,
            }
            return items
        end,
    }
end

return Arborr
