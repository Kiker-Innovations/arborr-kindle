--[[--
Atualização do plugin pelo próprio Kindle, sem cabo: procura a última GitHub Release deste repo,
baixa o `arborr.koplugin-X.Y.Z.zip` e troca a pasta do plugin.

A troca é atômica o bastante para um e-reader: extrai tudo numa pasta irmã (`.new`), confere que o
zip trouxe o plugin (`_meta.lua` e `main.lua`), renomeia a atual para `.old`, a nova para o lugar e
só então apaga a antiga. Falhou no meio, volta a `.old`. Os arquivos Lua já carregados seguem em
memória; a versão nova vale depois de reiniciar o KOReader.

Módulo sem KOReader: o leitor de zip e as funções de pasta são injetados (`deps`), e é assim que o
`spec/run.lua` testa.
]]

local Update = {}

Update.REPO = "Kiker-Innovations/arborr-kindle"
Update.LATEST_URL = "https://api.github.com/repos/" .. Update.REPO .. "/releases/latest"
--- Procura sozinha no máximo uma vez por dia (a API do GitHub limita 60 consultas/h por IP).
Update.CHECK_EVERY = 24 * 60 * 60

local function parts(v)
    local a, b, c = tostring(v or ""):match("^v?(%d+)%.(%d+)%.(%d+)")
    if not a then return nil end
    return { tonumber(a), tonumber(b), tonumber(c) }
end

--- `latest` é mais nova que `current`? Versão ilegível nunca é "mais nova".
function Update.newer(latest, current)
    local l, c = parts(latest), parts(current)
    if not l or not c then return false end
    for i = 1, 3 do
        if l[i] ~= c[i] then return l[i] > c[i] end
    end
    return false
end

--- Release do GitHub → `{ version, url, notes }`, ou `nil` se não serve (rascunho, pré-release, sem zip).
function Update.fromRelease(rel)
    if type(rel) ~= "table" or rel.draft == true or rel.prerelease == true then return nil end
    local version = tostring(rel.tag_name or ""):gsub("^v", "")
    if not parts(version) then return nil end
    for _, a in ipairs(type(rel.assets) == "table" and rel.assets or {}) do
        if type(a.name) == "string" and a.name:match("^arborr%.koplugin%-.+%.zip$")
            and type(a.browser_download_url) == "string" then
            return {
                version = version,
                url = a.browser_download_url,
                notes = type(rel.body) == "string" and rel.body or "",
            }
        end
    end
    return nil
end

--- Instala o zip em `plugin_dir`. `deps = { open(zip) -> reader|nil, err; makePath(dir); purgeDir(dir) }`;
--- o leitor expõe `iterate()` (entradas `{ path, mode }`), `extractToPath(path, dest)` e `close()`.
--- Devolve o número de arquivos instalados, ou `nil, erro` (com a pasta original intacta).
function Update.install(zip, plugin_dir, deps)
    local staging, backup = plugin_dir .. ".new", plugin_dir .. ".old"
    deps.purgeDir(staging)
    deps.purgeDir(backup)

    local reader, err = deps.open(zip)
    if not reader then return nil, "zip ilegível: " .. tostring(err) end
    -- Lista antes de extrair: extrair no meio do `iterate` mexe na posição do leitor.
    local files = {}
    for entry in reader:iterate() do
        local rel = entry.path:match("^arborr%.koplugin/(.+)$")
        if rel and entry.mode == "file" then files[#files + 1] = { path = entry.path, rel = rel } end
    end
    local function fail(msg)
        reader:close()
        deps.purgeDir(staging)
        return nil, msg
    end
    for _, f in ipairs(files) do
        -- Nada de `..` nem caminho absoluto: o zip vem da internet.
        if f.rel:find("%.%.") or f.rel:sub(1, 1) == "/" then return fail("caminho inválido no zip: " .. f.rel) end
        local dest = staging .. "/" .. f.rel
        deps.makePath(dest:match("^(.*)/[^/]+$"))
        if not reader:extractToPath(f.path, dest) then return fail("não deu para extrair " .. f.rel) end
    end
    reader:close()

    for _, required in ipairs({ "_meta.lua", "main.lua" }) do
        local fh = io.open(staging .. "/" .. required, "r")
        if not fh then
            deps.purgeDir(staging)
            return nil, "o zip não traz o plugin (" .. required .. ")"
        end
        fh:close()
    end

    local ok, rerr = os.rename(plugin_dir, backup)
    if not ok then
        deps.purgeDir(staging)
        return nil, "não deu para trocar a pasta: " .. tostring(rerr)
    end
    ok, rerr = os.rename(staging, plugin_dir)
    if not ok then
        os.rename(backup, plugin_dir)
        return nil, "não deu para trocar a pasta: " .. tostring(rerr)
    end
    deps.purgeDir(backup)
    return #files
end

return Update
