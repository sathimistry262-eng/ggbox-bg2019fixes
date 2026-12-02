---
--- AuditLog.lua - журнал действий игроков на игровом сервере.
---
--- Пишет JSON Lines в ../logs/audit/ГГГГ-ММ-ДД.jsonl (относительно папки source/server,
--- откуда запускается GameServer). Тот же файл, что использует API (audit.js).
---
--- Каждый вызов обёрнут в pcall: ошибка в журнале НЕ должна ронять игру.
---
AuditLog = AuditLog or {}
AuditLog.dir = "../logs/audit/"
AuditLog.sessions = {}
AuditLog.maxText = 300

-- ------------------------------------------------------------------ JSON

local ESC = { ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }

local function jstr(s)
    s = tostring(s)
    s = string.gsub(s, '[%c"\\]', function(c)
        return ESC[c] or string.format("\\u%04x", string.byte(c))
    end)
    return '"' .. s .. '"'
end

local function jenc(v, depth)
    local t = type(v)
    depth = depth or 0
    if t == "string" then
        return jstr(v)
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then
            return "null"
        end
        -- целые (userId, blockId) пишем без экспоненты
        if v == math.floor(v) and math.abs(v) < 9007199254740992 then
            return string.format("%.0f", v)
        end
        return tostring(v)
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "table" and depth < 3 then
        local parts = {}
        for k, val in pairs(v) do
            local tv = type(val)
            if type(k) == "string" and (tv == "string" or tv == "number" or tv == "boolean" or tv == "table") then
                parts[#parts + 1] = jstr(k) .. ":" .. jenc(val, depth + 1)
            end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end

-- ------------------------------------------------------------------ запись

function AuditLog.gameType()
    local g = nil
    pcall(function() g = BaseMain:getGameType() end)
    return g
end

function AuditLog.write(ev)
    local ok, err = pcall(function()
        ev.ts = os.date("!%Y-%m-%dT%H:%M:%SZ")
        ev.src = "game"
        if ev.game == nil then
            ev.game = AuditLog.gameType()
        end
        local line = jenc(ev, 0)
        local day = os.date("%Y-%m-%d")

        if AuditLog.fh == nil or AuditLog.fhDay ~= day then
            if AuditLog.fh ~= nil then
                pcall(function() AuditLog.fh:close() end)
                AuditLog.fh = nil
            end
            local path = AuditLog.dir .. day .. ".jsonl"
            AuditLog.fh = io.open(path, "a")
            if AuditLog.fh == nil and not AuditLog.mkTried then
                AuditLog.mkTried = true
                pcall(os.execute, "mkdir -p " .. AuditLog.dir)
                AuditLog.fh = io.open(path, "a")
            end
            AuditLog.fhDay = day
        end

        if AuditLog.fh ~= nil then
            AuditLog.fh:write(line, "\n")
            AuditLog.fh:flush() -- сразу на диск: если сервер убьют, записи останутся
        else
            -- файл недоступен: пишем в лог движка, audit-watch.js подберёт строку
            HostApi.log("[AUDIT] " .. line)
        end
    end)
    if not ok and not AuditLog.errReported then
        AuditLog.errReported = true
        pcall(function() HostApi.log("[AUDIT-ERROR] " .. tostring(err)) end)
    end
end

-- ------------------------------------------------------------------ помощники

local function playerByRakssid(rakssid)
    local p = nil
    pcall(function() p = PlayerManager:getPlayerByRakssid(rakssid) end)
    return p
end

local function playerByUserId(userId)
    local p = nil
    pcall(function() p = PlayerManager:getPlayerByUserId(userId) end)
    return p
end

local function fillPlayer(ev, p, rakssid)
    if p ~= nil then
        ev.userId = p.userId
        ev.name = p.name
    else
        ev.rakssid = rakssid
    end
end

function AuditLog.blockName(id)
    if AuditLog.blockNames == nil then
        AuditLog.blockNames = {}
        pcall(function()
            for k, v in pairs(BlockID) do
                if type(k) == "string" and type(v) == "number" and AuditLog.blockNames[v] == nil then
                    AuditLog.blockNames[v] = k
                end
            end
        end)
    end
    return AuditLog.blockNames[id]
end

-- ------------------------------------------------------------------ события

--- Сломал / поставил блок. action = "break" | "place"
function AuditLog.block(action, rakssid, blockId, pos, meta)
    local ev = { type = "block_" .. action }
    fillPlayer(ev, playerByRakssid(rakssid), rakssid)
    ev.blockId = blockId
    if type(blockId) == "number" then
        ev.block = AuditLog.blockName(blockId)
    end
    if meta ~= nil then
        ev.meta = meta
    end
    if pos ~= nil then
        pcall(function()
            ev.x = pos.x
            ev.y = pos.y
            ev.z = pos.z
        end)
    end
    AuditLog.write(ev)
end

--- Вход игрока на сервер (вызывается ПОСЛЕ штатной обработки; accepted=false -> не пустили)
function AuditLog.login(clientPeer)
    local ev = { type = "login" }
    local rakssid = nil
    pcall(function() ev.userId = clientPeer:getPlatformUserId() end)
    pcall(function() ev.name = clientPeer:getName() end)
    pcall(function() rakssid = clientPeer:getRakssid() end)
    ev.rakssid = rakssid
    ev.accepted = (rakssid ~= nil and playerByRakssid(rakssid) ~= nil)
    if ev.accepted and ev.userId ~= nil then
        AuditLog.sessions[tostring(ev.userId)] = os.time()
    end
    AuditLog.write(ev)
end

--- Выход игрока (вызывается ДО штатной обработки, пока игрок ещё в списке)
function AuditLog.logout(userId)
    local ev = { type = "logout", userId = userId }
    local p = playerByUserId(userId)
    ev.known = (p ~= nil)
    if p ~= nil then
        ev.name = p.name
    end
    local key = tostring(userId)
    if AuditLog.sessions[key] ~= nil then
        ev.sessionSec = os.time() - AuditLog.sessions[key]
        AuditLog.sessions[key] = nil
    end
    AuditLog.write(ev)
end

--- Сообщение в игровом чате (там, где скрипт игры его получает)
function AuditLog.chat(userId, text)
    local ev = { type = "chat", userId = userId }
    local p = playerByUserId(userId)
    if p ~= nil then
        ev.name = p.name
    end
    ev.text = string.sub(tostring(text), 1, AuditLog.maxText)
    AuditLog.write(ev)
end

--- Запуск игрового скрипта (видно рестарты сервера)
function AuditLog.serverStart()
    AuditLog.write({ type = "server_start" })
end

--- Свой тип события из любого места: AuditLog.custom("kill", player, { victim = "Bob" })
function AuditLog.custom(evType, player, data)
    local ev = { type = evType }
    if player ~= nil then
        ev.userId = player.userId
        ev.name = player.name
    end
    if type(data) == "table" then
        ev.detail = data
    end
    AuditLog.write(ev)
end

return AuditLog
