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
--- `navegador` = só parear e passear pelo navegador (pastas → tópico), sem a fase do livro.
local ONLY = os.getenv("ARBORR_TOUR_ONLY")
--- Sufixo dos prints de outro tamanho de tela (`-basic`, `-pw12`): conferir responsividade.
local TAG = os.getenv("ARBORR_TOUR_TAG") or ""
local BOOK = os.getenv("ARBORR_TOUR_BOOK") or "/books/dom-casmurro.epub"

local Tour = WidgetContainer:extend{ name = "arborrtour", is_doc_only = false }

local function shot(name)
    UIManager:forceRePaint()
    Screen:shot(OUT .. "/" .. name .. TAG .. ".png")
    logger.info("TOUR print", name)
end

local function top()
    local stack = UIManager._window_stack
    return stack[#stack] and stack[#stack].widget
end

--- Diálogo de texto aberto (o teclado virtual fica POR CIMA dele na pilha).
local function inputDialog()
    local stack = UIManager._window_stack
    for i = #stack, 1, -1 do
        if stack[i].widget.getInputText then return stack[i].widget end
    end
end

--- Fecha o diálogo do topo — nunca a biblioteca/leitor (um aviso com tempo pode já ter sumido).
local function closeTop()
    local w = top()
    if w and not w.menu and not w.file_chooser and not w.document then UIManager:close(w) end
end

--- Item de lista (Menu) cujo texto casa com `pattern`.
local function pick(menu, pattern)
    for _, item in ipairs(menu and menu.item_table or {}) do
        if item.text and item.text:find(pattern) then return item end
    end
    logger.err("TOUR item não achado", pattern)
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
        if ok and res == "parar" then return end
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
            if ONLY == "navegador" then
                run(self:browserSteps())
                return "parar"
            end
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
            arborr:openBrowser()
        end },
        { 2, function() shot("30-inicio") end },
        { 1, function()
            local b = arborr.browser
            b:onMenuSelect(pick(b, "^Sem pasta") or pick(b, "^Literatura"))
        end },
        { 2, function()
            local b = arborr.browser
            b:onMenuHold(pick(b, "^Literatura"))
        end },
        { 1.5, function() shot("44-segurar-trilha") end },
        { 0.5, function()
            local dialog = top()
            UIManager:close(dialog)
            dialog.buttons[2][1].callback()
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

--- Navegador: Início → pasta → trilha → grupo → tópico (markdown) → modo escuro → checklist → status →
--- excluir → ver/ordem de estudo → notas → grafo da pasta → conceito → conexões → busca → baixar tudo
--- → sem Wi-Fi (grafo desatualizado). Roda na biblioteca, logo depois de parear (`ARBORR_TOUR_ONLY=navegador`).
function Tour:browserSteps()
    local arborr = self.ui.arborr
    local NetworkMgr = require("ui/network/manager")
    local function b() return arborr.browser end
    local function choose(pattern) b():onMenuSelect(pick(b(), pattern)) end
    --- Primeiro item da lista que tem o campo (`concept`, `edge`, `topic`).
    local function with(field)
        for _, item in ipairs(b().item_table) do
            if item[field] then return item end
        end
        logger.err("TOUR item com campo não achado", field)
    end
    local function home() while #b().levels > 0 do b():onReturn() end end
    --- Primeiro item cuja coluna da direita casa com `pattern` (ex.: uma ponte entre trilhas).
    local function withRight(pattern)
        for _, item in ipairs(b().item_table) do
            if item.mandatory and item.mandatory:find(pattern) then return item end
        end
        logger.err("TOUR item não achado (direita)", pattern)
    end
    local function pressButton(widget, pattern)
        for _, row in ipairs(widget.buttons or widget.buttons_table or {}) do
            for _, btn in ipairs(row) do
                if btn.text and btn.text:find(pattern) then return btn.callback() end
            end
        end
        logger.err("TOUR botão não achado", pattern)
    end
    local steps = {
        { 1, function() arborr:openBrowser() end },
        { 3, function() shot("30-inicio") end },
        { 1, function() choose("^Música") end },
        { 2, function() shot("31-pasta") end },
        { 1, function() b():onMenuHold(pick(b(), "^Fundamentos de Teoria")) end },
        { 1.5, function() shot("44-segurar-trilha") end },
        { 1, function() closeTop() end },
        { 1, function() choose("^Fundamentos de Teoria") end },
        { 3, function() shot("32-trilha") end },
        { 1, function() choose("^Ritmo") end },
        { 2, function() shot("33-grupo") end },
        { 1, function() b():onReturn() end },
        { 1, function() choose("^Escalas") end },
        { 3, function() shot("34-topico") end },
        -- Modo escuro: ícone ◐ do título da lista e botão no leitor do tópico.
        { 1, function() closeTop() end },
        { 1, function() b():onLeftButtonTap() end },
        { 2, function() shot("45-modo-escuro") end },
        { 1, function() choose("^Escalas") end },
        { 3, function() shot("46-topico-escuro") end },
        { 1, function() pressButton(top(), "^Modo claro") end },
        { 1, function() pressButton(top(), "^Checklist") end },
        { 2, function() shot("35-checklist") end },
        { 1, function()
            local menu = top()
            menu:onMenuSelect(menu.item_table[1])
        end },
        { 3, function() shot("36-checklist-marcado") end },
        { 1, function() closeTop() end },
        { 1, function() closeTop() end },
        { 1, function() choose("^Formação") end },
        { 3, function() pressButton(top(), "^Status") end },
        { 2, function() shot("37-status") end },
        { 1, function() pressButton(top(), "Em andamento") end },
        { 3, function() closeTop() end },
        { 1, function() shot("38-trilha-atualizada") end },
        { 1, function() b():onMenuHold(pick(b(), "^Rascunho")) end },
        { 2, function() shot("39-segurar-topico") end },
        { 1, function() pressButton(top(), "^Excluir") end },
        { 2, function() shot("40-excluir-confirmar") end },
        { 1, function()
            local box = top()
            UIManager:close(box)
            box.ok_callback()
        end },
        { 3, function() shot("41-excluido") end },
        -- Ver: filtro e ordem de estudo (a mesma do EPUB).
        { 1, function() choose("^Ver:") end },
        { 2, function() shot("54-trilha-ver") end },
        { 1, function() pressButton(top(), "Ordem de estudo") end },
        { 3, function() shot("55-trilha-estudo") end },
        { 1, function()
            arborr:setTrailView("order", "board")
            b():refresh()
        end },
        -- Notas do tópico: editor em tela cheia; salvar vai pela fila.
        { 1, function() choose("^Escalas") end },
        { 3, function() pressButton(top(), "^Notas") end },
        { 2, function() inputDialog():setInputText("Revisar os modos gregos antes da aula de quinta.") end },
        { 2, function() shot("52-notas-editar") end },
        { 1, function()
            local d = inputDialog()
            d.save_callback(d:getInputText())
            UIManager:close(d)
            d.close_callback()
        end },
        { 3, function()
            local v = top()
            pcall(function() (v.scroll_widget or v.scroll_text_w):scrollToRatio(1) end)
            UIManager:setDirty(v, "ui")
        end },
        { 2, function() shot("53-topico-notas") end },
        -- Grafo de conhecimento da pasta (a de 2 trilhas: tem pontes e "Conecta com"): índice →
        -- conceito-ponte → por quê → tópico → conexões.
        { 1, function()
            closeTop()
            home()
            choose("^Tecnologia")
        end },
        { 2, function() shot("47-pasta-grafo") end },
        { 1, function() choose("^Grafo de conhecimento") end },
        { 4, function() shot("48-grafo-indice") end },
        { 1, function() b():onMenuSelect(withRight("liga %d trilhas")) end },
        { 3, function() shot("49-conceito") end },
        { 1, function() b():onMenuHold(with("edge")) end },
        { 2, function() shot("50-conceito-porque") end },
        { 1, function() closeTop() end },
        { 1, function() b():onMenuSelect(with("topic")) end },
        { 4, function() pressButton(top(), "^Conexões") end },
        { 3, function() shot("51-topico-conexoes") end },
        -- Busca sem rede nas trilhas baixadas.
        { 1, function()
            home()
            choose("^Buscar")
        end },
        { 2, function() inputDialog():setInputText("escala") end },
        { 2, function() shot("56-busca") end },
        { 1, function() pressButton(inputDialog(), "^Buscar") end },
        { 3, function() shot("57-busca-resultados") end },
        { 1, function() home() end },
        { 2, function() shot("59-inicio-sequencia") end },
        { 1, function()
            choose("^Música")
            choose("^Fundamentos de Teoria")
        end },
        { 1, function()
            -- Sem Wi-Fi: a ação fica na fila, a tela muda na hora e o Início avisa.
            arborr._real_online = NetworkMgr.isOnline
            NetworkMgr.isOnline = function() return false end
            choose("^Formação")
        end },
        { 3, function() pressButton(top(), "^Status") end },
        { 2, function() pressButton(top(), "Concluído") end },
        { 2, function()
            closeTop()
            while #b().levels > 0 do b():onReturn() end
        end },
        { 2, function() shot("42-sem-wifi-fila") end },
        { 1, function()
            choose("^Tecnologia")
            choose("^Grafo de conhecimento")
        end },
        { 3, function() shot("60-grafo-desatualizado") end },
        { 1, function()
            home()
            NetworkMgr.isOnline = arborr._real_online
            arborr:syncNow()
        end },
        -- Apagar do Kindle (só a cópia local): o conteúdo de um tópico já lido e o grafo de uma pasta.
        { 4, function()
            if b() and top() ~= b() then closeTop() end -- o aviso da sincronização pode já ter sumido
            home()
            choose("^Música")
            choose("^Fundamentos de Teoria")
        end },
        { 2, function() b():onMenuHold(pick(b(), "^Escalas")) end },
        { 2, function() shot("63-segurar-topico-apagar") end },
        { 1, function() pressButton(top(), "^Apagar do Kindle") end },
        { 2, function() shot("64-apagar-conteudo") end },
        { 1, function()
            local box = top()
            UIManager:close(box)
            box.ok_callback()
        end },
        { 3, function()
            home()
            choose("^Tecnologia")
            b():onMenuHold(pick(b(), "^Grafo de conhecimento"))
        end },
        { 1, function() pressButton(top(), "^Apagar do Kindle") end },
        { 2, function() shot("65-apagar-grafo") end },
        { 1, function()
            local box = top()
            UIManager:close(box)
            box.ok_callback()
            home()
        end },
        -- "Continuar lendo": tópico com livro vinculado (o vínculo de verdade está nos prints 10–11,
        -- no roteiro do leitor) reabre o livro no leitor. Por último: o leitor toma a tela.
        { 4, function()
            if b() and top() ~= b() then closeTop() end -- o aviso da sincronização pode já ter sumido
            if not b() then arborr:openBrowser() end
            local r = arborr.recent
            arborr.books["tour-livro"] = { title = "Dom Casmurro", link = { roadmapId = r.rid, nodeId = r.nid } }
            arborr.files["tour-livro"] = BOOK
            b():openTopic(r.rid, r.nid)
        end },
        { 3, function() shot("61-continuar-lendo") end },
        { 1, function() pressButton(top(), "^Continuar lendo") end },
        { 6, function() shot("62-livro-pelo-topico") end },
        { 1, function()
            writeFile(OUT .. "/done", "ok")
            UIManager:quit()
        end },
    }
    if TAG ~= "" then
        -- Outro tamanho de tela: Início, trilha, tópico, grafo e conceito (responsividade), sem mexer
        -- em dados.
        steps = {
            steps[1], steps[2], steps[3], steps[8], steps[9], steps[13], steps[14],
            steps[15], steps[16], steps[17], steps[18], steps[19], steps[20],
            -- 0.5: índice do grafo (em modo escuro) e página do conceito, sem mexer em dados.
            { 1, function()
                closeTop()
                home()
                choose("^Tecnologia")
            end },
            { 1, function() choose("^Grafo de conhecimento") end },
            { 3, function() b():onLeftButtonTap() end },
            { 2, function() shot("48-grafo-indice") end },
            { 1, function() b():onLeftButtonTap() end },
            { 1, function() b():onMenuSelect(withRight("liga %d trilhas")) end },
            { 3, function() shot("49-conceito") end },
            { 1, function()
                closeTop()
                UIManager:close(b())
                writeFile(OUT .. "/done", "ok")
                UIManager:quit()
            end },
        }
    end
    return steps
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
