-- Testes sem KOReader e sem rede: `luajit spec/run.lua` (ou `make test`).
-- Cobrem o que tem regra — a fila offline e o cliente HTTP (troca de token, 401, pareamento).
-- A interface (main.lua) depende de widgets do KOReader: só a sintaxe é checada aqui; o resto é
-- o roteiro manual do README (emulador).

package.path = "arborr.koplugin/?.lua;" .. package.path
local Queue = require("arborr_queue")
local Api = require("arborr_api")
local Update = require("arborr_update")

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

test("main.lua e _meta.lua compilam (LuaJIT / Lua 5.1)", function()
    assert(loadfile("arborr.koplugin/main.lua"))
    assert(loadfile("arborr.koplugin/_meta.lua"))
    assert(loadfile("arborr.koplugin/arborr_update.lua"))
end)

print(string.format("\n%d ok, %d falha(s)", passed, failed))
os.exit(failed == 0 and 0 or 1)
