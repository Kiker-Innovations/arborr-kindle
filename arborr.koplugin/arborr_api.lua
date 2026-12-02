--[[--
Cliente HTTP do Arborr para o KOReader.

O contrato (rotas, campos, códigos de erro) é o do `arborr-backend` — `src/shared/kindle.ts`,
`src/routes/devices.ts`, `src/routes/books.ts`. Lua não importa Zod: quem muda um campo lá muda
aqui no mesmo dia.

Login do aparelho (RFC 8628): `device_token` longo e NÃO rotativo (Wi-Fi de e-reader cai no meio
da resposta; um token rotacionado perdido derrubaria o aparelho), trocado em `/api/devices/session`
por um JWT de 15 min. 401 numa chamada = troca de novo UMA vez; 401 na troca = aparelho revogado
no Arborr, o token é apagado.

`request` e `json` são injetáveis: o `spec/run.lua` testa este módulo sem rede e sem KOReader.
]]

local Api = {}
Api.__index = Api

Api.VERSION = "0.6.0"
Api.DEFAULT_BASE_URL = "https://api.arborr.com.br"

--- Timeouts (s, por bloco / total). Curtos: tudo aqui roda na thread da interface.
Api.TIMEOUT = { 10, 30 }
Api.POLL_TIMEOUT = { 5, 10 }
Api.FILE_TIMEOUT = { 15, 60 }

--- `request{ url, method, headers, body?, file? }` → `code, body_text, status_line` ou `nil, err`.
local function koreaderRequest(req)
    local http = require("socket.http")
    local ltn12 = require("ltn12")
    local socket = require("socket")
    local socketutil = require("socketutil")
    local chunks = {}
    local sink = ltn12.sink.table(chunks)
    if req.file then
        local handle, err = io.open(req.file, "wb")
        if not handle then return nil, err end
        sink = ltn12.sink.file(handle)
    end
    socketutil:set_timeout(req.timeout[1], req.timeout[2])
    local code, headers_or_err, status = socket.skip(1, http.request{
        url = req.url,
        method = req.method,
        headers = req.headers,
        source = req.body and ltn12.source.string(req.body) or nil,
        sink = sink,
    })
    socketutil:reset_timeout()
    if type(code) ~= "number" then
        return nil, tostring(headers_or_err or code or "sem rede")
    end
    return code, table.concat(chunks), status
end

local function koreaderJson()
    local rapidjson = require("rapidjson")
    return { encode = rapidjson.encode, decode = rapidjson.decode, null = rapidjson.null }
end

--- `cfg` é a tabela persistida pelo plugin (`base_url`, `device_token`, `device_id`,
--- `access_token`, `access_exp`); `save()` grava. `now` é injetável para o teste.
function Api.new(opts)
    local self = setmetatable({}, Api)
    self.cfg = opts.cfg
    self.save = opts.save or function() end
    self.request = opts.request or koreaderRequest
    self.json = opts.json or koreaderJson()
    self.now = opts.now or os.time
    self.user_agent = "arborr-kindle/" .. Api.VERSION .. " (KOReader)"
    return self
end

--- JSON `null` chega como `json.null`, não como `nil`.
function Api:isnull(v)
    return v == nil or v == self.json.null
end

--- Cópia sem `json.null`: o `LuaSettings` serializa o `null` do rapidjson como `["k"] = ,`
--- (Lua inválido) e o arquivo de configuração do plugin não abriria mais. Toda view do servidor
--- que vai para o disco passa por aqui.
function Api:plain(v)
    if v == self.json.null then return nil end
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = self:plain(x) end
    return out
end

function Api:baseUrl()
    return ((self.cfg.base_url ~= nil and self.cfg.base_url ~= "") and self.cfg.base_url
        or Api.DEFAULT_BASE_URL):gsub("/+$", "")
end

function Api:isPaired()
    return self.cfg.device_token ~= nil
end

--- Mensagem legível do corpo de erro do Arborr (`{ error, code }`) ou da rede.
function Api:errorOf(code, data, net_err)
    if net_err then return "sem conexão com o Arborr (" .. net_err .. ")" end
    if type(data) == "table" and type(data.error) == "string" then return data.error end
    return "o Arborr respondeu " .. tostring(code)
end

--- Uma chamada crua. Devolve `code, data` (JSON decodificado) ou `nil, nil, err`.
function Api:raw(method, path, body, opts)
    opts = opts or {}
    local headers = {
        ["Accept"] = "application/json",
        ["User-Agent"] = self.user_agent,
    }
    local payload
    if body ~= nil then
        payload = self.json.encode(body)
        headers["Content-Type"] = "application/json"
        headers["Content-Length"] = tostring(#payload)
    end
    if opts.token then headers["Authorization"] = "Bearer " .. opts.token end
    local code, text = self.request{
        url = self:baseUrl() .. path,
        method = method,
        headers = headers,
        body = payload,
        file = opts.file,
        timeout = opts.timeout or Api.TIMEOUT,
    }
    if not code then return nil, nil, text end
    local data
    if not opts.file and text and text ~= "" then
        local ok, decoded = pcall(self.json.decode, text)
        if ok then data = decoded end
    end
    return code, data
end

--- `device_token` → JWT. `false` = revogado (token apagado); `nil, err` = rede.
function Api:exchange()
    local code, data, err = self:raw("POST", "/api/devices/session",
        { device_token = self.cfg.device_token })
    if not code then return nil, err end
    if code == 200 and type(data) == "table" and data.accessToken then
        self.cfg.access_token = data.accessToken
        -- Folga de 60 s: o relógio do Kindle erra, e o token vencendo no meio custaria um 401.
        self.cfg.access_exp = self.now() + (tonumber(data.expiresIn) or 900) - 60
        self:save()
        return true
    end
    if code == 401 then
        self:forget()
        return false
    end
    return nil, self:errorOf(code, data)
end

--- Esquece o aparelho (revogado no Arborr ou "Desconectar" aqui). A fila fica.
function Api:forget()
    self.cfg.device_token = nil
    self.cfg.device_id = nil
    self.cfg.access_token = nil
    self.cfg.access_exp = nil
    self:save()
end

--- Chamada autenticada com uma troca de token se precisar. `data, nil, code` ou `nil, err, code`.
function Api:call(method, path, body, opts)
    if not self:isPaired() then return nil, "aparelho não pareado", nil end
    opts = opts or {}
    for attempt = 1, 2 do
        if not self.cfg.access_token or (self.cfg.access_exp or 0) <= self.now() then
            local ok, err = self:exchange()
            if ok == false then return nil, "aparelho desconectado no Arborr; pareie de novo", 401 end
            if not ok then return nil, err, nil end
        end
        local code, data, net_err = self:raw(method, path, body, {
            token = self.cfg.access_token,
            timeout = opts.timeout,
            file = opts.file,
        })
        if not code then return nil, self:errorOf(nil, nil, net_err), nil end
        if code == 401 and attempt == 1 then
            self.cfg.access_token = nil
        elseif code >= 200 and code < 300 then
            return data or {}, nil, code
        else
            return nil, self:errorOf(code, data), code
        end
    end
    return nil, "aparelho desconectado no Arborr; pareie de novo", 401
end

--- GET numa URL absoluta fora do Arborr (GitHub, para a atualização), sem token. Com `file`,
--- grava o corpo nele (segue os redirecionamentos do GitHub) e devolve `true`.
function Api:getUrl(url, file)
    local code, text = self.request{
        url = url,
        method = "GET",
        headers = { ["User-Agent"] = self.user_agent, ["Accept"] = "application/vnd.github+json" },
        file = file,
        timeout = file and Api.FILE_TIMEOUT or Api.TIMEOUT,
    }
    if not code then return nil, "sem conexão com o GitHub (" .. tostring(text) .. ")" end
    if code ~= 200 then return nil, "o GitHub respondeu " .. tostring(code) end
    if file then return true end
    local ok, data = pcall(self.json.decode, text or "")
    if ok and data then return data end
    return nil, "resposta inválida do GitHub"
end

-- ---------------------------------------------------------------------------
-- Pareamento (RFC 8628)
-- ---------------------------------------------------------------------------

function Api:startPairing(name)
    local code, data, err = self:raw("POST", "/api/devices/code", { name = name })
    if code == 200 and type(data) == "table" and data.device_code then return data end
    return nil, self:errorOf(code, data, err)
end

--- `"ok"` (token salvo) | `"authorization_pending"` | `"slow_down"` | `"access_denied"` |
--- `"expired_token"` | `"network"` (tenta de novo no próximo intervalo).
function Api:pollPairing(device_code)
    local code, data = self:raw("POST", "/api/devices/token", { device_code = device_code },
        { timeout = Api.POLL_TIMEOUT })
    if not code then return "network" end
    if code == 200 and type(data) == "table" and data.device_token then
        self.cfg.device_token = data.device_token
        self.cfg.device_id = data.device_id
        self.cfg.access_token = nil
        self:save()
        return "ok"
    end
    if code == 400 and type(data) == "table" and type(data.error) == "string" then
        return data.error
    end
    return "network"
end

-- ---------------------------------------------------------------------------
-- Rotas que o aparelho alcança (DEVICE_ROUTES no guard do backend)
-- ---------------------------------------------------------------------------

function Api:syncBooks(payload) return self:call("POST", "/api/books/sync", payload) end
function Api:suggestions(book_id) return self:call("GET", "/api/books/" .. book_id .. "/suggestions") end
function Api:linkBook(book_id, roadmap_id, resource_id)
    return self:call("PUT", "/api/books/" .. book_id .. "/link",
        { link = { roadmapId = roadmap_id, resourceId = resource_id } })
end
--- `checked` padrão `true` (fim do livro); o navegador também desmarca.
function Api:checkResource(roadmap_id, resource_id, checked)
    return self:call("POST", "/api/roadmaps/" .. roadmap_id .. "/resources/" .. resource_id .. "/check",
        { checked = checked ~= false })
end
--- Navegador (ADR 0007): status manual (tópico sem checklist) e excluir tópico.
function Api:setStatus(roadmap_id, node_id, status)
    return self:call("POST", "/api/roadmaps/" .. roadmap_id .. "/nodes/" .. node_id .. "/status",
        { status = status })
end
function Api:deleteNode(roadmap_id, node_id)
    return self:call("DELETE", "/api/roadmaps/" .. roadmap_id .. "/nodes/" .. node_id)
end
--- Estrutura da trilha SEM o markdown (`hasContent` diz se há): o conteúdo de cada tópico é baixado
--- só quando ele é aberto (`topicContent`, ADR 0009) — o armazenamento do e-reader agradece.
function Api:graph(roadmap_id) return self:call("GET", "/api/roadmaps/" .. roadmap_id .. "/graph?content=0") end
function Api:topicContent(roadmap_id, node_id)
    return self:call("GET", "/api/roadmaps/" .. roadmap_id .. "/nodes/" .. node_id .. "/content")
end
--- ADR 0008: notas do tópico (rota só de notas), grafo de conhecimento da pasta (com `nextSteps` e
--- `bridges` prontos) e as conclusões de todas as trilhas (sequência de dias).
function Api:setNotes(roadmap_id, node_id, notes)
    return self:call("PATCH", "/api/roadmaps/" .. roadmap_id .. "/nodes/" .. node_id .. "/notes", { notes = notes })
end
function Api:knowledgeGraph(folder_id) return self:call("GET", "/api/folders/" .. folder_id .. "/knowledge-graph") end
function Api:completions(days)
    return self:call("GET", "/api/roadmaps/completions?days=" .. math.floor(tonumber(days) or 60))
end
function Api:folders() return self:call("GET", "/api/folders") end
function Api:nextUp() return self:call("GET", "/api/folders/next-up") end
function Api:roadmaps() return self:call("GET", "/api/roadmaps") end
function Api:downloadEpub(roadmap_id, path)
    return self:call("GET", "/api/roadmaps/" .. roadmap_id .. "/epub", nil,
        { file = path, timeout = Api.FILE_TIMEOUT })
end

return Api
