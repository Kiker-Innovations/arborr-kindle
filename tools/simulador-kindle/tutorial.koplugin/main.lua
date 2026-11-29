--[[--
Roteiro dos prints do tutorial (README). NÃO é distribuído: só roda no simulador
(`tools/simulador-kindle/rodar.sh`) com `ARBORR_TOUR=1`.

Executa no KOReader de verdade os mesmos passos que a pessoa faz no Kindle — abrir o menu, parear,
abrir o livro, grifar, sincronizar, ver o tópico — e salva cada tela com `Screen:shot`, o print do
próprio KOReader (o mesmo de "tirar print" no aparelho).
]]

if not os.getenv("ARBORR_TOUR") then
    return { disabled = true }
end

local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Screen = require("device").screen
local logger = require("logger")

local OUT = os.getenv("ARBORR_TOUR_OUT") or "/out"
local BOOK = os.getenv("ARBORR_TOUR_BOOK") or "/books/dom-casmurro.epub"

local Tour = WidgetContainer:extend{ name = "arborrtour", is_doc_only = false }

local function shot(name)
    UIManager:forceRePaint()
    Screen:shot(OUT .. "/" .. name .. ".png")
    logger.info("TOUR print", name)
end

local function top()
    local stack = UIManager._window_stack
    return stack[#stack] and stack[#stack].widget
end

--- Fecha o diálogo do topo — nunca a biblioteca/leitor (um aviso com tempo pode já ter sumido).
local function closeTop()
    local w = top()
    if w and not w.menu and not w.file_chooser and not w.document then UIManager:close(w) end
end

local function writeFile(path, text)
    local f = io.open(path, "w")
    if f then f:write(text); f:close() end
end

--- Passos `{ atraso, função }`. Uma função que devolve `"esperar"` é repetida a cada segundo
--- (até 120 vezes) — é como o roteiro espera o celular aprovar o pareamento.
local function run(steps, i, tries, delay)
    i, tries = i or 1, tries or 0
    local step = steps[i]
    if not step then return end
    UIManager:scheduleIn(delay or step[1], function()
        local ok, res = pcall(step[2])
        if not ok then logger.err("TOUR passo", i, res) end
        if ok and res == "esperar" and tries < 120 then
            return run(steps, i, tries + 1, 1)
        end
        run(steps, i + 1)
    end)
end

function Tour:init()
    if self.ui.document or _G.ARBORR_TOUR_STARTED then return end
    _G.ARBORR_TOUR_STARTED = true
    run(self:librarySteps())
end

function Tour:onReaderReady()
    if _G.ARBORR_TOUR_TRAIL then
        _G.ARBORR_TOUR_TRAIL = nil
        return run(self:trailSteps())
    end
    if _G.ARBORR_TOUR_READER then return end
    _G.ARBORR_TOUR_READER = true
    run(self:readerSteps())
end

--- Abre o menu do leitor na aba Ferramentas e entra no item `text` (submenu).
function Tour:openToolsItem(text)
    self.ui.menu:onShowMenu(4)
    local tm = self.ui.menu.menu_container[1]
    for i, item in ipairs(tm.item_table) do
        if item.text == text or (item.text_func and item.text_func() == text) then
            tm:updateItems(math.ceil(i / tm.perpage))
            tm:onMenuSelect(item)
            return true
        end
    end
    logger.err("TOUR item não achado", text)
end

function Tour:librarySteps()
    local arborr = self.ui.arborr
    local tm
    return {
        { 4, function()
            -- Aviso de primeira execução ("banco de dados de informações do livro") sai antes.
            if top() ~= self.ui then closeTop() end
        end },
        { 1, function() shot("01-biblioteca") end },
        { 1, function() self.ui.menu:onShowMenu(3) end },
        { 1.5, function()
            tm = self.ui.menu.menu_container[1]
            for i, item in ipairs(tm.item_table) do
                if item.text == "Arborr" then
                    tm:updateItems(math.ceil(i / tm.perpage))
                    tm.arborr_item = item
                end
            end
            shot("02-menu-ferramentas")
        end },
        { 1, function() tm:onMenuSelect(tm.arborr_item) end },
        { 1.5, function() shot("03-menu-arborr") end },
        { 1, function()
            self.ui.menu:onCloseFileManagerMenu()
            -- O código vai para um arquivo: é por ele que o "celular" do simulador aprova.
            local start = arborr.api.startPairing
            arborr.api.startPairing = function(api, name)
                local res, err = start(api, name)
                if res then writeFile(OUT .. "/code.txt", res.user_code) end
                return res, err
            end
            arborr:pair()
        end },
        { 3, function() shot("04-parear-codigo") end },
        { 1, function() arborr.pairDialog.buttons[1][1].callback() end },
        { 2, function() shot("05-parear-qr") end },
        { 1, function() closeTop() end },
        { 1, function()
            if not arborr.api:isPaired() then return "esperar" end
            shot("06-pareado")
        end },
        { 4, function()
            closeTop()
            -- Consulta de verdade a última release no GitHub (o simulador tem internet).
            arborr:updateMenuAction()
        end },
        { 3, function() shot("17-atualizacao") end },
        { 1, function()
            closeTop()
            require("apps/reader/readerui"):showReader(BOOK)
        end },
    }
end

function Tour:readerSteps()
    local arborr = self.ui.arborr
    return {
        { 3, function() shot("07-livro-aberto") end },
        { 1, function()
            -- Grifo como o do dedo: seleção por posição na tela + nota, salva pelo próprio KOReader.
            local h = self.ui.highlight
            local sel = self.ui.document:getTextFromPositions({ x = 110, y = 520 }, { x = 960, y = 640 })
            if sel then
                sel.note = "Bento escreve para recuperar a juventude: anotar no tópico do narrador."
                sel.datetime = os.date("%Y-%m-%d %H:%M:%S")
                h.selected_text = sel
                h:saveHighlight()
                h:clear()
                UIManager:setDirty(self.ui, "full")
            else
                logger.err("TOUR sem seleção")
            end
        end },
        { 2, function() shot("08-destaque") end },
        { 1, function() arborr:syncNow() end },
        { 0.5, function() shot("09-sincronizado") end },
        { 3, function() closeTop(); arborr:showTopic() end },
        { 2, function() shot("10-topico-sugestao") end },
        { 1, function() arborr.topicDialog.buttons[1][1].callback() end },
        { 2, function() shot("11-topico-vinculado") end },
        { 1, function() closeTop() end },
        -- Fim do livro: o KOReader mostra o diálogo dele, o plugin pergunta por cima se conclui o tópico.
        { 1, function() self.ui:handleEvent(Event:new("EndOfBook")) end },
        { 2.5, function() shot("21-fim-do-livro") end },
        { 0.5, function()
            local box = top()
            if box and box.ok_callback then
                UIManager:close(box)
                box.ok_callback()
            end
        end },
        { 1, function() shot("22-topico-concluido") end },
        { 3, function()
            while top() and top() ~= self.ui do UIManager:close(top()) end
            arborr:showNextUp()
        end },
        { 2, function() shot("12-estudar-agora") end },
        { 1, function() closeTop(); arborr:showTrails() end },
        { 2, function() shot("13-baixar-trilha") end },
        { 1, function()
            local menu = top()
            for _, item in ipairs(menu.item_table) do
                if item.text:find("^Literatura") then
                    UIManager:close(menu)
                    item.callback()
                    break
                end
            end
        end },
        { 0.5, function() shot("18-trilha-baixada") end },
        { 3, function()
            closeTop()
            _G.ARBORR_TOUR_TRAIL = true
            local home = G_reader_settings:readSetting("home_dir")
            require("apps/reader/readerui"):showReader(home .. "/Arborr/literatura-brasileira-o-realismo.epub")
        end },
    }
end

--- O EPUB da trilha aberto no Kindle: os markdowns dos tópicos, um por capítulo.
function Tour:trailSteps()
    local _ = require("gettext")
    return {
        { 3, function() self.ui:handleEvent(Event:new("GotoPage", 3)) end },
        { 2, function() shot("19-trilha-epub") end },
        { 1, function() self.ui:handleEvent(Event:new("ShowToc")) end },
        { 2, function() shot("20-sumario") end },
        { 1, function() closeTop() end },
        { 1, function() self:openToolsItem(_("Progress sync")) end },
        { 2, function() shot("23-progress-sync") end },
        { 1, function()
            self.ui.menu:onCloseReaderMenu()
            writeFile(OUT .. "/done", "ok")
            UIManager:quit()
        end },
    }
end

return Tour
