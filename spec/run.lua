-- Testes sem KOReader e sem rede: `luajit spec/run.lua` (ou `make test`).
-- Cobrem o que tem regra — a fila offline, o cliente HTTP (troca de token, 401, pareamento) e as
-- regras da trilha do navegador (trava, checklist, fila de ações, cache).
-- A interface (main.lua) depende de widgets do KOReader: só a sintaxe é checada aqui; o resto é
-- o roteiro manual do README (emulador).

package.path = "arborr.koplugin/?.lua;" .. package.path
local Queue = require("arborr_queue")
local Api = require("arborr_api")
local Update = require("arborr_update")
local Trail = require("arborr_trail")

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("ok   " .. name)
    else
        failed = failed + 1
        print("FAIL " .. name .. "\n     " .. tostring(err))
    end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "valor") .. ": esperado " .. tostring(b) .. ", veio " .. tostring(a), 2) end
end
local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
local function hl(text, pos, note) return { text = text, pos = pos, note = note } end

-- ---------------------------------------------------------------------------
-- Fila
-- ---------------------------------------------------------------------------

test("put coalesce: destaque por chave, maior total do dia, último progresso", function()
    local s = { items = {} }
    Queue.put(s, { docHash = "a", title = "T", highlights = { hl("x", "p1"), hl("y", "p2") },
        days = { ["2026-11-28"] = 600 }, progress = { percent = 0.1 } })
    Queue.put(s, { docHash = "a", highlights = { hl("x", "p1", "nota") },
        days = { ["2026-11-28"] = 300 }, progress = { percent = 0.2 } })
    local e = s.items.a
    eq(count(e.highlights), 2, "destaques")
    eq(e.highlights[Queue.key(hl("x", "p1"))].note, "nota", "nota nova")
    eq(e.days["2026-11-28"], 600, "total do dia não regride")
    eq(e.progress.percent, 0.2, "progresso")
    eq(e.title, "T", "título mantido")
end)

test("ack tira só o que foi mandado; o que mudou depois da fotografia fica", function()
    local s = { items = {} }
    Queue.put(s, { docHash = "a", title = "T", highlights = { hl("x", "p1") },
        days = { ["2026-11-28"] = 60 }, progress = { percent = 0.3 } })
    local payload, sent = Queue.batch(s)
    eq(#payload.items, 1, "itens")
    eq(payload.items[1].source, "koreader", "origem")
    -- Durante a requisição: a nota foi editada e o dia andou.
    Queue.put(s, { docHash = "a", highlights = { hl("x", "p1", "editada") }, days = { ["2026-11-28"] = 120 } })
    Queue.ack(s, sent)
    local e = s.items.a
    eq(e ~= nil, true, "entrada continua")
    eq(e.highlights[Queue.key(hl("x", "p1"))].note, "editada", "edição preservada")
    eq(e.days["2026-11-28"], 120, "dia novo preservado")
    eq(e.progress, nil, "progresso enviado saiu")

    local _, sent2 = Queue.batch(s)
    Queue.ack(s, sent2)
    eq(s.items.a, nil, "fila vazia")
end)

test("lote respeita 500 destaques por livro e 50 livros", function()
    local s = { items = {} }
    local many = {}
    for i = 1, 520 do many[i] = hl("t" .. i, "p" .. i) end
    Queue.put(s, { docHash = "big", title = "B", highlights = many })
    for i = 1, 55 do Queue.put(s, { docHash = string.format("h%02d", i), title = "L", progress = { percent = 0 } }) end

    local payload, sent = Queue.batch(s)
    eq(#payload.items, Queue.MAX_ITEMS, "livros por lote")
    local big
    for _, it in ipairs(payload.items) do if it.docHash == "big" then big = it end end
    eq(#big.highlights, Queue.MAX_HIGHLIGHTS, "destaques por livro")
    Queue.ack(s, sent)
    eq(count(s.items.big.highlights), 20, "o resto fica para o próximo lote")
end)

test("livro sem destaque não manda lista vazia (o JSON viraria objeto)", function()
    local s = { items = {} }
    Queue.put(s, { docHash = "a", title = "T", progress = { percent = 0.5 } })
    local payload = Queue.batch(s)
    eq(payload.items[1].highlights, nil, "highlights omitido")
    eq(payload.items[1].readingByDay, nil, "readingByDay omitido")
end)

test("apagado no aparelho: removed acha as chaves que sumiram; parseKey volta pos e texto", function()
    eq(#Queue.removed(nil, { ["p1|x"] = true }), 0, "primeira vez não apaga nada")
    local gone = Queue.removed({ ["/b/p[1]|A"] = true, ["p2|B"] = true, ["|C"] = true }, { ["p2|B"] = true })
    eq(#gone, 2, "dois sumiram")
    eq(gone[1].pos, "/b/p[1]", "pos")
    eq(gone[1].text, "A", "texto")
    eq(gone[2].pos, nil, "pos vazia vira nil")
    eq(gone[2].text, "C", "texto sem pos")
end)

test("fila de apagados: não manda o que nunca subiu; desfazer cancela; ack por identidade", function()
    local s = { items = {} }
    Queue.put(s, { docHash = "a", title = "T", highlights = { hl("x", "p1") } })
    -- apagado antes de subir: sai dos novos e vai como apagado (o servidor ignora se não achar)
    Queue.put(s, { docHash = "a", deleted = { { pos = "p1", text = "x" } } })
    eq(count(s.items.a.highlights), 0, "não sobe")
    eq(count(s.items.a.deleted), 1, "vai como apagado")
    -- desfazer: recriado, sai dos apagados
    Queue.put(s, { docHash = "a", highlights = { hl("x", "p1") } })
    eq(count(s.items.a.deleted), 0, "desfeito")
    Queue.put(s, { docHash = "a", deleted = { { pos = "p9", text = "y" } } })
    local payload, sent = Queue.batch(s)
    eq(#payload.items[1].deleted, 1, "lista de apagados no payload")
    eq(payload.items[1].deleted[1].text, "y", "o apagado")
    Queue.ack(s, sent)
    eq(s.items.a, nil, "tudo confirmado")
    eq(Queue.pending({ items = {} }), 0, "vazio")
end)

test("drop descarta o lote recusado; pending conta livros + destaques", function()
    local s = { items = {} }
    Queue.put(s, { docHash = "a", title = "T", highlights = { hl("x", "p1"), hl("y", "p2") } })
    eq(Queue.pending(s), 3, "pendentes")
    local _, sent = Queue.batch(s)
    Queue.drop(s, sent)
    eq(Queue.pending(s), 0, "vazio")
end)

-- ---------------------------------------------------------------------------
-- Cliente HTTP (rede e JSON falsos)
-- ---------------------------------------------------------------------------

local NULL = setmetatable({}, { __tostring = function() return "null" end })

--- JSON falso: `encode` guarda a tabela e devolve um id; a "resposta" é a tabela de volta.
local function fakeJson()
    local reg, n = {}, 0
    return {
        null = NULL,
        encode = function(t) n = n + 1; reg["#" .. n] = t; return "#" .. n end,
        decode = function(s) return reg[s] end,
        put = function(t) n = n + 1; reg["#" .. n] = t; return "#" .. n end,
        get = function(s) return reg[s] end,
    }
end

--- Servidor falso: `routes["POST /api/x"] = function(req, body) return code, tabela end`.
local function fakeServer(routes, json)
    local calls = {}
    return calls, function(req)
        local path = req.url:gsub("^https?://[^/]+", "")
        calls[#calls + 1] = req.method .. " " .. path
        local route = routes[req.method .. " " .. path]
        if not route then return nil, "connection refused" end
        local code, resp = route(req, req.body and json.get(req.body))
        return code, resp and json.put(resp) or ""
    end
end

local function client(routes, cfg)
    local json = fakeJson()
    local calls, request = fakeServer(routes, json)
    local saved = 0
    local api = Api.new{ cfg = cfg or {}, save = function() saved = saved + 1 end, request = request,
        json = json, now = function() return 1000 end }
    return api, calls, function() return saved end
end

test("chamada sem access token troca o device_token antes; 401 troca de novo UMA vez", function()
    local sessions = 0
    local api, calls = client({
        ["POST /api/devices/session"] = function(_, body)
            eq(body.device_token, "dt", "manda o device_token")
            sessions = sessions + 1
            return 200, { accessToken = "jwt" .. sessions, expiresIn = 900 }
        end,
        ["POST /api/books/sync"] = function(req)
            if req.headers.Authorization == "Bearer jwt1" then return 401, { error = "expirado" } end
            return 200, { books = {} }
        end,
    }, { device_token = "dt" })
    local data, err = api:syncBooks({ items = {} })
    eq(err, nil, "sem erro")
    eq(type(data), "table", "resposta")
    eq(sessions, 2, "duas trocas")
    eq(#calls, 4, "session, sync(401), session, sync")
    eq(api.cfg.access_exp, 1000 + 900 - 60, "folga de 60 s no vencimento")
end)

test("troca recusada (aparelho revogado) apaga o token e não insiste", function()
    local api = client({
        ["POST /api/devices/session"] = function() return 401, { code = "DEVICE_REVOKED" } end,
    }, { device_token = "dt", device_id = "d1" })
    local data, err, code = api:folders()
    eq(data, nil, "sem dado")
    eq(code, 401, "401")
    eq(api.cfg.device_token, nil, "token apagado")
    eq(api:isPaired(), false, "despareado")
    assert(err:find("pareie de novo"), "mensagem")
end)

test("erro do Arborr chega com a mensagem do servidor; sem rede vira 'sem conexão'", function()
    local api = client({
        ["POST /api/devices/session"] = function() return 200, { accessToken = "jwt", expiresIn = 900 } end,
        ["POST /api/roadmaps/r1/resources/x/check"] = function(_, body)
            eq(body.checked, true, "checked")
            return 400, { error = "conclua os itens anteriores primeiro" }
        end,
    }, { device_token = "dt" })
    local _, err, code = api:checkResource("r1", "x")
    eq(code, 400, "status")
    eq(err, "conclua os itens anteriores primeiro", "mensagem do servidor")
    local _, net = api:nextUp()
    assert(net:find("sem conexão"), "rede")
end)

test("pareamento: pendente, devagar, ok (salva o token)", function()
    local polls = 0
    local api, _, saved = client({
        ["POST /api/devices/code"] = function(_, body)
            eq(body.name, "Kindle", "nome")
            return 200, { device_code = "dc", user_code = "BCDF-GHJK", interval = 5, expires_in = 600,
                verification_uri = "https://arborr.com.br/dispositivo",
                verification_uri_complete = "https://arborr.com.br/dispositivo?code=BCDF-GHJK" }
        end,
        ["POST /api/devices/token"] = function()
            polls = polls + 1
            if polls == 1 then return 400, { error = "authorization_pending" } end
            if polls == 2 then return 400, { error = "slow_down" } end
            return 200, { device_token = "novo", device_id = "d9" }
        end,
    })
    local res = api:startPairing("Kindle")
    eq(res.user_code, "BCDF-GHJK", "código")
    eq(api:pollPairing("dc"), "authorization_pending", "1ª")
    eq(api:pollPairing("dc"), "slow_down", "2ª")
    eq(api:pollPairing("dc"), "ok", "3ª")
    eq(api.cfg.device_token, "novo", "token salvo")
    eq(api.cfg.device_id, "d9", "id salvo")
    eq(saved() > 0, true, "persistiu")
end)

test("isnull reconhece o null do JSON; baseUrl tira a barra do fim", function()
    local api = client({}, { base_url = "http://localhost:3001/" })
    eq(api:isnull(NULL), true, "null")
    eq(api:isnull(nil), true, "nil")
    eq(api:isnull(0), false, "zero")
    eq(api:baseUrl(), "http://localhost:3001", "barra")
    api.cfg.base_url = nil
    eq(api:baseUrl(), Api.DEFAULT_BASE_URL, "padrão")
end)

test("plain tira o null do JSON em qualquer nível (senão o LuaSettings grava Lua inválido)", function()
    local api = client({})
    local v = api:plain({ link = NULL, percent = 0.5, nested = { a = NULL, b = { NULL, 2 } } })
    eq(v.link, nil, "link")
    eq(v.percent, 0.5, "número")
    eq(v.nested.a, nil, "aninhado")
    eq(v.nested.b[2], 2, "lista")
    eq(api:plain(NULL), nil, "raiz")
end)

-- ---------------------------------------------------------------------------
-- Atualização sem cabo
-- ---------------------------------------------------------------------------

test("newer compara semver com ou sem v; versão ilegível nunca é nova", function()
    eq(Update.newer("v0.1.2", "0.1.1"), true, "patch")
    eq(Update.newer("0.2.0", "0.1.9"), true, "minor")
    eq(Update.newer("0.1.10", "0.1.9"), true, "número, não texto")
    eq(Update.newer("0.1.1", "0.1.1"), false, "igual")
    eq(Update.newer("0.1.0", "0.1.1"), false, "mais velha")
    eq(Update.newer("lixo", "0.1.1"), false, "ilegível")
end)

test("fromRelease acha o zip do plugin; ignora rascunho, pré-release e release sem zip", function()
    local rel = { tag_name = "v0.1.2", body = "notas", assets = {
        { name = "outra-coisa.zip", browser_download_url = "x" },
        { name = "arborr.koplugin-0.1.2.zip", browser_download_url = "https://github.com/z.zip" } } }
    local u = Update.fromRelease(rel)
    eq(u.version, "0.1.2", "versão sem v")
    eq(u.url, "https://github.com/z.zip", "url do zip")
    eq(Update.fromRelease({ tag_name = "v1.0.0", prerelease = true, assets = rel.assets }), nil, "pré")
    eq(Update.fromRelease({ tag_name = "v1.0.0", assets = {} }), nil, "sem zip")
end)

--- "Zip" falso: entradas + conteúdo; extrai escrevendo arquivos de verdade num diretório temporário.
local function fakeZip(files)
    return {
        iterate = function()
            local i, list = 0, {}
            for path in pairs(files) do list[#list + 1] = path end
            table.sort(list)
            return function()
                i = i + 1
                return list[i] and { path = list[i], mode = "file" } or nil
            end
        end,
        extractToPath = function(_, path, dest)
            local f = io.open(dest, "w")
            if not f then return false end
            f:write(files[path]); f:close()
            return true
        end,
        close = function() end,
    }
end
local fs = {
    makePath = function(d) os.execute("mkdir -p '" .. d .. "'") end,
    purgeDir = function(d) os.execute("rm -rf '" .. d .. "'") end,
}
local function readFile(p) local f = io.open(p); if not f then return nil end local t = f:read("*a"); f:close(); return t end

test("install troca a pasta do plugin; zip quebrado ou malicioso não mexe na atual", function()
    local dir = os.tmpname(); os.remove(dir); fs.makePath(dir)
    local plugin = dir .. "/arborr.koplugin"
    fs.makePath(plugin)
    local f = io.open(plugin .. "/main.lua", "w"); f:write("velho"); f:close()

    local deps = { makePath = fs.makePath, purgeDir = fs.purgeDir }
    deps.open = function() return fakeZip({ ["arborr.koplugin/main.lua"] = "novo",
        ["arborr.koplugin/_meta.lua"] = "meta", ["arborr.koplugin/arborr_api.lua"] = "api", ["README.md"] = "fora" }) end
    eq(Update.install("z", plugin, deps), 3, "3 arquivos do plugin")
    eq(readFile(plugin .. "/main.lua"), "novo", "versão nova no lugar")
    eq(readFile(plugin .. ".old/main.lua"), nil, "backup apagado")

    deps.open = function() return fakeZip({ ["arborr.koplugin/main.lua"] = "sem meta" }) end
    local n, err = Update.install("z", plugin, deps)
    eq(n, nil, "recusa zip sem _meta.lua"); assert(err:find("_meta"), "motivo")
    eq(readFile(plugin .. "/main.lua"), "novo", "atual intacta")

    deps.open = function() return fakeZip({ ["arborr.koplugin/../../fora.lua"] = "x",
        ["arborr.koplugin/_meta.lua"] = "m", ["arborr.koplugin/main.lua"] = "m" }) end
    n = Update.install("z", plugin, deps)
    eq(n, nil, "recusa caminho com ..")
    eq(readFile(dir .. "/fora.lua"), nil, "nada escrito fora")
    eq(readFile(plugin .. "/main.lua"), "novo", "atual intacta")
    fs.purgeDir(dir)
end)

-- ---------------------------------------------------------------------------
-- Trilha no aparelho (regras do graph-utils.ts do backend, fila de ações, cache)
-- ---------------------------------------------------------------------------

--- A → B (prereq), B → C (suggested); grupo G com D dentro; D tem checklist r1, r2.
local function sampleGraph()
    return {
        nodes = {
            { id = "A", label = "A", type = "topic", status = "not_started", orderIndex = 0 },
            { id = "B", label = "B", type = "topic", status = "not_started", orderIndex = 1 },
            { id = "C", label = "C", type = "topic", status = "not_started", orderIndex = 2 },
            { id = "G", label = "G", type = "group", status = "not_started", orderIndex = 3 },
            { id = "D", label = "D", type = "topic", status = "not_started", orderIndex = 0, parentGroupId = "G" },
        },
        edges = {
            { id = "e1", sourceId = "A", targetId = "B", kind = "prereq" },
            { id = "e2", sourceId = "B", targetId = "C", kind = "suggested" },
        },
        resources = {
            { id = "r2", nodeId = "D", title = "Dois", checked = false, orderIndex = 1 },
            { id = "r1", nodeId = "D", title = "Um", checked = false, orderIndex = 0 },
        },
    }
end

test("trava: só prereq trava; blocking dá os pendentes; próximo pula travado e entra no grupo", function()
    local g = sampleGraph()
    local locked = Trail.locked(g)
    eq(locked.B, true, "B travado por A")
    eq(locked.C, nil, "suggested não trava")
    eq(Trail.blocking(g, "B")[1], "A", "conclua antes")
    eq(Trail.nextTopic(g).id, "A", "próximo")
    g.nodes[1].status = "done"
    eq(Trail.locked(g).B, nil, "A concluído destrava B")
    eq(Trail.nextTopic(g).id, "B", "próximo depois de A")
    for _, n in ipairs(g.nodes) do if n.id ~= "D" then n.status = "done" end end
    eq(Trail.nextTopic(g).id, "D", "entra no grupo")
    local done, total = Trail.progress(g)
    eq(done, 3, "grupo não conta"); eq(total, 4, "total só tópicos")
    eq(#Trail.children(g, nil), 4, "raiz"); eq(Trail.children(g, "G")[1].id, "D", "filho do grupo")
end)

test("status manual: recusa com checklist e travado; voltar a não iniciado sempre pode", function()
    local g = sampleGraph()
    local ok, why = Trail.canSetStatus(g, "D", "done")
    eq(ok, false, "D tem checklist"); assert(why:find("checklist"), why)
    ok, why = Trail.canSetStatus(g, "B", "in_progress")
    eq(ok, false, "B travado"); eq(why, "nó bloqueado por pré-requisitos", "mensagem do servidor")
    eq(Trail.canSetStatus(g, "B", "not_started"), true, "voltar")
    eq(Trail.canSetStatus(g, "A", "done"), true, "A livre")
    eq((Trail.canSetStatus(g, "X", "done")), false, "sumiu")
end)

test("checklist: ordem obrigatória e status derivado ao aplicar", function()
    local g = sampleGraph()
    local ok, why = Trail.canCheck(g, "r2", true)
    eq(ok, false, "fora de ordem"); eq(why, "conclua os itens anteriores primeiro", "mensagem")
    eq(Trail.canCheck(g, "r1", true), true, "primeiro")
    Trail.apply(g, { kind = "check", rid = "R", nid = "D", id = "r1", checked = true })
    eq(Trail.node(g, "D").status, "in_progress", "1 de 2")
    eq(Trail.canCheck(g, "r1", false), true, "desmarcar o último")
    Trail.apply(g, { kind = "check", rid = "R", nid = "D", id = "r2", checked = true })
    eq(Trail.node(g, "D").status, "done", "2 de 2")
    ok, why = Trail.canCheck(g, "r1", false)
    eq(ok, false, "não é o último"); eq(why, "desmarque o último item primeiro", "mensagem")
end)

test("excluir tópico: cascata de arestas e recursos; filhos do grupo sobem", function()
    local g = sampleGraph()
    Trail.apply(g, { kind = "delete", rid = "R", nid = "A" })
    eq(Trail.node(g, "A"), nil, "nó")
    eq(#g.edges, 1, "aresta de A some")
    eq(Trail.locked(g).B, nil, "B destrava")
    Trail.apply(g, { kind = "delete", rid = "R", nid = "G" })
    eq(Trail.node(g, "D").parentGroupId, nil, "D sobe para a raiz")
    Trail.apply(g, { kind = "delete", rid = "R", nid = "D" })
    eq(#g.resources, 0, "checklist de D some")
end)

test("fila de ações: ordem mantida, status último vence, excluir absorve o tópico, ack por identidade", function()
    local ops = {}
    local c1 = { kind = "check", rid = "R", nid = "D", id = "r1", checked = true }
    local c2 = { kind = "check", rid = "R", nid = "D", id = "r2", checked = true }
    Trail.opPut(ops, c1)
    Trail.opPut(ops, { kind = "status", rid = "R", nid = "A", status = "in_progress" })
    Trail.opPut(ops, c2)
    Trail.opPut(ops, { kind = "status", rid = "R", nid = "A", status = "done" })
    eq(#ops, 3, "status coalescido")
    eq(ops[1], c1, "ordem"); eq(ops[2].status, "done", "último vence no lugar"); eq(ops[3], c2, "ordem")
    Trail.opPut(ops, { kind = "delete", rid = "R", nid = "D" })
    eq(#ops, 2, "checks de D saem"); eq(ops[2].kind, "delete", "delete no fim")
    local same = { kind = "status", rid = "R", nid = "A", status = "done" }
    Trail.opDone(ops, same)
    eq(#ops, 2, "igual mas outra tabela fica")
    Trail.opDone(ops, ops[1])
    eq(#ops, 1, "a mandada sai")
end)

test("replay: trilha rebaixada recebe o que ainda está na fila", function()
    local g = sampleGraph()
    local ops = { { kind = "status", rid = "R", nid = "A", status = "done" },
        { kind = "status", rid = "OUTRA", nid = "B", status = "done" } }
    Trail.replay(g, ops, "R")
    eq(Trail.node(g, "A").status, "done", "aplicada")
    eq(Trail.node(g, "B").status, "not_started", "de outra trilha não")
end)

test("cache: escreve e lê de volta; arquivo ausente ou corrompido = nil", function()
    local json = fakeJson()
    local path = os.tmpname()
    assert(Trail.write(path, { a = 1 }, json.encode), "write")
    eq(Trail.read(path, json.decode).a, 1, "volta")
    eq(Trail.read(path .. "-nao-existe", json.decode), nil, "ausente")
    local f = io.open(path, "w"); f:write("lixo"); f:close()
    eq(Trail.read(path, function() error("json inválido") end), nil, "corrompido")
    os.remove(path)
    eq(Trail.ago(30), "agora", "agora"); eq(Trail.ago(600), "há 10 min", "min")
    eq(Trail.ago(7200), "há 2 h", "h"); eq(Trail.ago(172800), "há 2 dias", "dias")
end)

test("rotas do navegador: status, excluir, desmarcar e grafo", function()
    local bodies = {}
    local api, calls = client({
        ["POST /api/devices/session"] = function() return 200, { accessToken = "jwt", expiresIn = 900 } end,
        ["POST /api/roadmaps/R/nodes/N/status"] = function(_, b) bodies.status = b; return 200, { id = "N" } end,
        ["DELETE /api/roadmaps/R/nodes/N"] = function(_, b) bodies.delete = b; return 200, { ok = true } end,
        ["POST /api/roadmaps/R/resources/X/check"] = function(_, b) bodies.check = b; return 200, { ok = true } end,
        ["GET /api/roadmaps/R/graph?content=0"] = function() return 200, { nodes = {} } end,
        ["GET /api/roadmaps/R/nodes/N/content"] = function() return 200, { content = "# Oi" } end,
    }, { device_token = "dt" })
    assert(api:setStatus("R", "N", "done")); eq(bodies.status.status, "done", "status")
    assert(api:deleteNode("R", "N")); eq(bodies.delete, nil, "DELETE sem corpo")
    assert(api:checkResource("R", "X", false)); eq(bodies.check.checked, false, "desmarca")
    assert(api:checkResource("R", "X")); eq(bodies.check.checked, true, "padrão marca")
    assert(api:graph("R")); eq(calls[#calls], "GET /api/roadmaps/R/graph?content=0", "estrutura sem markdown")
    eq(api:topicContent("R", "N").content, "# Oi", "markdown de um tópico, sob demanda")
end)

test("rotas da 0.5: notas, grafo da pasta e conclusões (ADR 0008)", function()
    local bodies = {}
    local api, calls = client({
        ["POST /api/devices/session"] = function() return 200, { accessToken = "jwt", expiresIn = 900 } end,
        ["PATCH /api/roadmaps/R/nodes/N/notes"] = function(_, b) bodies.notes = b; return 200, { id = "N" } end,
        ["GET /api/folders/F/knowledge-graph"] = function() return 200, { nodes = {} } end,
        ["GET /api/roadmaps/completions?days=30"] = function() return 200, {} end,
        ["GET /api/folders/SEM/knowledge-graph"] = function() return 404, { error = "not found" } end,
    }, { device_token = "dt" })
    assert(api:setNotes("R", "N", "")); eq(bodies.notes.notes, "", "nota vazia apaga")
    assert(api:knowledgeGraph("F")); eq(calls[#calls], "GET /api/folders/F/knowledge-graph", "grafo")
    assert(api:completions(30)); eq(calls[#calls], "GET /api/roadmaps/completions?days=30", "conclusões")
    local data, _, code = api:knowledgeGraph("SEM")
    eq(data, nil, "pasta sem grafo"); eq(code, 404, "404 chega para virar 'sem grafo'")
end)

test("notas: fila coalesce por tópico, excluir absorve, apply e replay gravam; limite de tamanho", function()
    local g, ops = sampleGraph(), {}
    Trail.opPut(ops, { kind = "notes", rid = "R", nid = "A", notes = "um" })
    Trail.opPut(ops, { kind = "status", rid = "R", nid = "A", status = "done" })
    Trail.opPut(ops, { kind = "notes", rid = "R", nid = "A", notes = "dois" })
    eq(#ops, 2, "nota do mesmo tópico no lugar"); eq(ops[1].notes, "dois", "última nota vence")
    Trail.replay(g, ops, "R")
    eq(Trail.node(g, "A").notes, "dois", "replay grava a nota")
    Trail.opPut(ops, { kind = "delete", rid = "R", nid = "A" })
    eq(#ops, 1, "excluir absorve nota e status"); eq(ops[1].kind, "delete", "só o delete")
    eq(Trail.canNotes(g, "A", "ok"), true, "nota válida")
    eq(select(2, Trail.canNotes(g, "A", string.rep("x", Trail.MAX_NOTES + 1))),
        "a nota passou do limite de 100 mil caracteres", "teto")
    eq(select(2, Trail.canNotes(g, "Z", "x")), "o tópico não existe mais", "tópico sumiu")
end)

test("cache da 0.5 com markdown: vira só estrutura (hasContent) e avisa para regravar", function()
    local g = { nodes = { { id = "A", content = "# Texto" }, { id = "B", content = "  " }, { id = "G" } } }
    eq(Trail.stripContent(g), true, "mudou")
    eq(g.nodes[1].content, nil, "markdown sai"); eq(g.nodes[1].hasContent, true, "tinha conteúdo")
    eq(g.nodes[2].hasContent, false, "só espaço = sem conteúdo"); eq(g.nodes[3].hasContent, nil, "nó sem campo fica")
    eq(Trail.stripContent(g), false, "já limpo: não regrava")
end)

test("ordem de estudo: topológica por prereq, desempate pelo quadro, ciclo no fim", function()
    local g = {
        nodes = {
            { id = "C", type = "topic", orderIndex = 0, posY = 0 },
            { id = "A", type = "topic", orderIndex = 1, posY = 0 },
            { id = "B", type = "topic", orderIndex = 1, posY = 5 },
            { id = "G", type = "group", orderIndex = 0 },
            { id = "X", type = "topic", orderIndex = 0 },
            { id = "Y", type = "topic", orderIndex = 0 },
        },
        edges = {
            { sourceId = "A", targetId = "C", kind = "prereq" },
            { sourceId = "B", targetId = "C", kind = "suggested" },
            { sourceId = "X", targetId = "Y", kind = "prereq" },
            { sourceId = "Y", targetId = "X", kind = "prereq" },
        },
    }
    local ids = {}
    for _, n in ipairs(Trail.chapterOrder(g)) do ids[#ids + 1] = n.id end
    -- C espera A; liberado, C ganha de B no quadro (orderIndex 0) — igual ao chapterOrder do EPUB.
    eq(table.concat(ids, ","), "A,C,B,X,Y", "prereq ordena; suggested não; grupo fora; ciclo no fim")
end)

test("trilha: tempo restante, minutos por extenso, filtros e leitura em árvore", function()
    local g = sampleGraph()
    eq(Trail.remaining(g), nil, "sem estimativa nenhuma = nil")
    g.nodes[1].estimateMinutes, g.nodes[2].estimateMinutes = 30, 60
    g.nodes[1].status = "done"
    eq(Trail.remaining(g), 60, "só os não concluídos")
    eq(Trail.minutes(45) .. "|" .. Trail.minutes(120) .. "|" .. Trail.minutes(90), "45 min|2 h|1 h 30 min", "minutos")
    local locked = Trail.locked(sampleGraph())
    local b = Trail.node(sampleGraph(), "B")
    eq(Trail.keep(b, "pending", locked), true, "B pendente")
    eq(Trail.keep(b, "focus", locked), false, "modo foco esconde travado")
    eq(Trail.keep(b, "done", locked), false, "não concluído")
    local ids = {}
    for _, n in ipairs(Trail.readingOrder(sampleGraph())) do ids[#ids + 1] = n.id end
    eq(table.concat(ids, ","), "A,B,C,D", "grupo aberto no lugar")
end)

test("busca: título antes de conteúdo, sem diferença de maiúscula", function()
    local g = sampleGraph()
    g.nodes[1].label = "Harmonia básica"
    local baixado = { C = "fala de Harmonia" } -- só o conteúdo dos tópicos já abertos
    local hits = Trail.search(g, "harmonia", string.lower, function(n) return baixado[n.id] end)
    eq(#hits, 2, "dois tópicos"); eq(hits[1].where, "título", "A pelo título"); eq(hits[2].where, "conteúdo", "C pelo conteúdo")
    eq(#Trail.search(g, "harmonia", string.lower, function() end), 1, "sem conteúdo baixado, só o título")
end)

test("sequência: dias seguidos até hoje (UTC), 0 sem conclusão hoje; semana conta tópico uma vez", function()
    local now = os.time{ year = 2026, month = 12, day = 2, hour = 12, isdst = false }
    local function day(off) return os.date("!%Y-%m-%dT10:00:00.000Z", now - off * 86400) end
    local ev = {
        { roadmapId = "R", nodeId = "A", completedAt = day(0) },
        { roadmapId = "R", nodeId = "A", completedAt = day(0) },
        { roadmapId = "R", nodeId = "B", completedAt = day(1) },
        { roadmapId = "S", nodeId = "C", completedAt = day(3) },
        { roadmapId = "S", nodeId = "D", completedAt = day(9) },
    }
    eq(Trail.streak(ev, now), 2, "hoje e ontem; buraco no dia 2")
    eq(Trail.streak({ ev[3] }, now), 0, "sem conclusão hoje = 0")
    eq(Trail.week(ev, now), 3, "A uma vez, B, C; D ficou fora dos 7 dias")
    eq(Trail.isoTime(os.date("!%Y-%m-%dT%H:%M:%S.000Z", now)), now, "ISO UTC volta ao mesmo instante")
end)

local function sampleKg()
    return {
        generatedAt = "2026-12-01T10:00:00.000Z",
        quality = { score = 80 },
        nodes = {
            { id = "k1", label = "Escalas", status = "done", locked = false, x = 10, refs = { { roadmapId = "R", nodeId = "A" } },
                resolvedRefs = { { roadmapId = "R", nodeId = "A", roadmapTitle = "Teoria", nodeLabel = "A", extra = 1 } } },
            { id = "k2", label = "Acordes", status = "not_started", locked = false, note = "revisar",
                resolvedRefs = { { roadmapId = "R", nodeId = "B", roadmapTitle = "Teoria", nodeLabel = "B" },
                    { roadmapId = "S", nodeId = "X", roadmapTitle = "Violão", nodeLabel = "X" } } },
            { id = "k3", label = "Harmonia", status = "not_started", locked = true, resolvedRefs = {} },
            { id = "k4", label = "Oculto", status = "not_started", locked = false, hidden = true,
                resolvedRefs = { { roadmapId = "S", nodeId = "Y", roadmapTitle = "Violão", nodeLabel = "Y" } } },
        },
        edges = {
            { sourceId = "k1", targetId = "k2", kind = "prereq", reason = "base", explanation = "longa", confidence = 0.9 },
            { sourceId = "k2", targetId = "k3", kind = "prereq", reason = "depois" },
            { sourceId = "k2", targetId = "k1", kind = "related", reason = "repete k1" },
            { sourceId = "k4", targetId = "k2", kind = "related" },
        },
        nextSteps = { mode = "degree", items = {
            { nodeId = "k2", label = "Acordes", reason = "Libera 1 conceito", unlocks = { "k3" }, degree = 3 },
            { nodeId = "a" }, { nodeId = "b" }, { nodeId = "c" }, { nodeId = "d" }, { nodeId = "e" },
        } },
        bridges = { { conceptId = "k2", reach = 2 } },
    }
end

test("grafo da pasta: compacta (só o que o aparelho mostra), estados, graus e ocultos", function()
    local kg = Trail.kgCompact(sampleKg())
    eq(kg.quality, nil, "qualidade fora"); eq(kg.nodes[1].x, nil, "posição fora")
    eq(kg.edges[1].confidence, nil, "confiança fora"); eq(kg.edges[1].explanation, "longa", "explicação fica")
    eq(kg.nodes[1].refs[1].extra, nil, "ref só com os 4 campos"); eq(kg.nodes[2].note, "revisar", "nota fica")
    eq(kg.nodes[4].hidden, true, "oculto sobrevive (conta no grau)")
    eq(#kg.next.items, 5, "MAX_NEXT_STEPS"); eq(kg.next.mode, "degree", "modo"); eq(kg.next.items[1].unlocks, 1, "libera conta")
    eq(kg.bridges[1].conceptId, "k2", "ponte")
    eq(Trail.kgDegree(kg).k2, 4, "grau conta aresta de oculto, como o degreeMap")
    local by = Trail.kgByState(kg)
    eq(#by.available .. #by.locked .. #by.done .. by.hidden, "1111", "um por estado + 1 oculto")
    eq(Trail.kgState(kg.nodes[3]), "locked", "travado")
end)

test("grafo da pasta: vizinhos sem oculto nem repetição; conceitos do tópico; conecta com", function()
    local kg = Trail.kgCompact(sampleKg())
    local nb = Trail.kgNeighbors(kg, "k2")
    eq(nb.needs[1].node.id, "k1", "depende de k1"); eq(nb.needs[1].edge.reason, "base", "com o motivo")
    eq(nb.unlocks[1].node.id, "k3", "libera k3")
    eq(#nb.related, 0, "related a k1 não repete; k4 oculto some")
    eq(#Trail.kgConceptsOfTopic(kg, "S", "Y"), 0, "conceito oculto não ancora")
    eq(Trail.kgConceptsOfTopic(kg, "R", "A")[1].id, "k1", "A → Escalas")
    local links = Trail.kgConnects(kg, "R", "A")
    eq(#links, 1, "outra trilha só"); eq(links[1].ref.nodeId, "X", "Violão › X"); eq(links[1].concept.id, "k2", "via Acordes")
end)

test("main.lua e _meta.lua compilam (LuaJIT / Lua 5.1)", function()
    assert(loadfile("arborr.koplugin/main.lua"))
    assert(loadfile("arborr.koplugin/_meta.lua"))
    assert(loadfile("arborr.koplugin/arborr_update.lua"))
    assert(loadfile("arborr.koplugin/arborr_browser.lua"))
end)

print(string.format("\n%d ok, %d falha(s)", passed, failed))
os.exit(failed == 0 and 0 or 1)
