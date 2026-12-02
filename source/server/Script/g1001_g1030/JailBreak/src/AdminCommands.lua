--- AdminCommands.lua
--- Chat commands shared by all games:
---   /fly                 toggle flight
---   /speed <number>      set speed addition (0 = normal)
---   /kick <id or name>   send a player out of the game
---   /lab [on|off]        lab mode: flight
---   /dev [on|off]        dev mode: fast flight
---   /startgm             start the game now (do not wait for more players)
---   /cut                 replace a 60x60x60 area around you with air (id 0)
---
--- Everything is wrapped in pcall, so a missing engine function never breaks the game.

AdminCommands = AdminCommands or {}

-- Empty list = every player may use the commands.
-- Put user ids here to restrict the commands, e.g. { 123456, 789012 }
AdminCommands.ADMIN_USER_IDS = AdminCommands.ADMIN_USER_IDS or {}

AdminCommands.DEV_SPEED = 1          -- speed addition used by /dev (try other values with /speed)
AdminCommands.CUT_SIZE = 60          -- /cut area edge length
AdminCommands.CUT_STEP_MS = 50       -- delay between /cut layers (keeps the server from freezing)

AdminCommands.state = AdminCommands.state or {}

local function callMethod(obj, name, ...)
    if obj == nil then
        return false
    end
    local okIdx, f = pcall(function() return obj[name] end)
    if not okIdx or type(f) ~= "function" then
        return false
    end
    local ok = pcall(f, obj, ...)
    return ok
end

local function log(text)
    if HostApi ~= nil and HostApi.log ~= nil then
        pcall(HostApi.log, "[AdminCommands] " .. tostring(text))
    end
end

function AdminCommands:tell(player, text)
    local sent = false
    if player ~= nil and player.rakssid ~= nil and MsgSender ~= nil and MsgSender.sendTopTipsToTarget ~= nil then
        sent = pcall(MsgSender.sendTopTipsToTarget, player.rakssid, 5, text)
    end
    if not sent then
        log(text)
    end
end

function AdminCommands:getState(player)
    local key = player.userId or player.rakssid
    self.state[key] = self.state[key] or {}
    return self.state[key]
end

function AdminCommands:isAdmin(player)
    if next(self.ADMIN_USER_IDS) == nil then
        return true
    end
    for _, id in pairs(self.ADMIN_USER_IDS) do
        if tostring(id) == tostring(player.userId) then
            return true
        end
    end
    return false
end

function AdminCommands:findPlayer(token)
    if token == nil or PlayerManager == nil then
        return nil
    end
    local ok, players = pcall(function() return PlayerManager:getPlayers() end)
    if not ok or players == nil then
        return nil
    end
    local want = string.lower(token)
    local partial = nil
    for _, p in pairs(players) do
        if tostring(p.userId) == token then
            return p
        end
        local name = p.name ~= nil and string.lower(tostring(p.name)) or nil
        if name ~= nil then
            if name == want then
                return p
            end
            if partial == nil and string.find(name, want, 1, true) ~= nil then
                partial = p
            end
        end
    end
    return partial
end

function AdminCommands:setFly(player, on)
    local done = callMethod(player, "setAllowFlying", on)
    if not done then
        done = callMethod(player.entityPlayerMP, "setAllowFlying", on)
    end
    callMethod(player, "setFlying", on)
    return done
end

function AdminCommands:refreshFly(player)
    local st = self:getState(player)
    local want = (st.fly or st.lab or st.dev) and true or false
    return self:setFly(player, want)
end

function AdminCommands:applySpeed(player)
    local st = self:getState(player)
    local speed = st.speed
    if speed == nil then
        speed = st.dev and self.DEV_SPEED or 0
    end
    return callMethod(player, "setSpeedAddition", speed)
end

local function parseSwitch(arg, current)
    if arg == nil then
        return not current
    end
    arg = string.lower(arg)
    if arg == "on" then
        return true
    elseif arg == "off" then
        return false
    end
    return nil
end

local function onOff(v)
    return v and "ON" or "OFF"
end

local commands = {}

commands.fly = function(self, player, args)
    local st = self:getState(player)
    local v = parseSwitch(args[1], st.fly)
    if v == nil then
        self:tell(player, "Usage: /fly [on|off]")
        return
    end
    local old = st.fly
    st.fly = v
    if self:refreshFly(player) then
        self:tell(player, "Fly: " .. onOff(v))
    else
        st.fly = old
        self:tell(player, "Fly is not supported in this game")
    end
end

commands.speed = function(self, player, args)
    local n = tonumber(args[1])
    if n == nil then
        self:tell(player, "Usage: /speed <number>  (0 = normal)")
        return
    end
    local st = self:getState(player)
    local old = st.speed
    st.speed = n
    if self:applySpeed(player) then
        self:tell(player, "Speed: " .. tostring(n))
    else
        st.speed = old
        self:tell(player, "Speed is not supported in this game")
    end
end

commands.kick = function(self, player, args)
    if args[1] == nil then
        self:tell(player, "Usage: /kick <id or name>")
        return
    end
    local target = self:findPlayer(args[1])
    if target == nil then
        self:tell(player, "Player not found: " .. tostring(args[1]))
        return
    end
    if target == player then
        self:tell(player, "You can't kick yourself")
        return
    end
    local ok = pcall(function()
        HostApi.sendGameover(target.rakssid, IMessages:msgGameOver(), GameOverCode.GameOver)
    end)
    if ok then
        self:tell(player, "Kicked: " .. tostring(target.name or target.userId))
    else
        self:tell(player, "Kick is not supported in this game")
    end
end

commands.lab = function(self, player, args)
    local st = self:getState(player)
    local v = parseSwitch(args[1], st.lab)
    if v == nil then
        self:tell(player, "Usage: /lab on|off")
        return
    end
    st.lab = v
    self:refreshFly(player)
    self:tell(player, "Lab: " .. onOff(v))
end

commands.dev = function(self, player, args)
    local st = self:getState(player)
    local v = parseSwitch(args[1], st.dev)
    if v == nil then
        self:tell(player, "Usage: /dev on|off")
        return
    end
    st.dev = v
    st.speed = nil
    self:refreshFly(player)
    self:applySpeed(player)
    self:tell(player, "Dev (fast fly): " .. onOff(v))
end

commands.startgm = function(self, player, args)
    local count = 1
    pcall(function() count = math.max(1, PlayerManager:getPlayerCount()) end)
    if GameConfig == nil then
        self:tell(player, "Start is not supported in this game")
        return
    end
    -- Games begin when enough players have joined; lower the requirement to the current number.
    GameConfig.startPlayers = count
    if GameConfig.minPlayers ~= nil then
        GameConfig.minPlayers = count
    end
    self:tell(player, "Players needed to start: " .. tostring(count))
end

commands.cut = function(self, player, args)
    if LuaTimer == nil or EngineWorld == nil or VectorUtil == nil then
        self:tell(player, "Cut is not supported in this game")
        return
    end
    local okPos, pos = pcall(function() return player:getPosition() end)
    if not okPos or pos == nil then
        self:tell(player, "Cut: can't read your position")
        return
    end
    local size = self.CUT_SIZE
    local half = math.floor(size / 2)
    local x0 = math.floor(pos.x) - half
    local z0 = math.floor(pos.z) - half
    local y0 = math.max(0, math.floor(pos.y) - half)
    local y1 = math.min(255, math.floor(pos.y) - half + size - 1)
    local y = y0
    local tool = self
    local function step()
        if y > y1 then
            tool:tell(player, "Cut done")
            return
        end
        for x = x0, x0 + size - 1 do
            for z = z0, z0 + size - 1 do
                pcall(function()
                    EngineWorld:setBlockToAir(VectorUtil.newVector3i(x, y, z))
                end)
            end
        end
        y = y + 1
        LuaTimer:schedule(step, tool.CUT_STEP_MS)
    end
    self:tell(player, "Cut started: " .. size .. "x" .. size .. "x" .. size)
    step()
end

commands.bot = function(self, player, args)
    self:tell(player, "Bots are not supported: the game API has no way to create fake players")
end

--- Returns true if the text was a known command (so it should not be shown in chat).
function AdminCommands:handleChat(player, text)
    if type(text) == "number" then
        text = tostring(text)
    end
    if player == nil or type(text) ~= "string" then
        return false
    end
    local cmd, rest = string.match(text, "^%s*/(%S+)%s*(.*)$")
    if cmd == nil then
        return false
    end
    local fn = commands[string.lower(cmd)]
    if fn == nil then
        return false
    end
    log("command /" .. cmd .. " from user " .. tostring(player.userId))
    if not self:isAdmin(player) then
        self:tell(player, "You don't have permission")
        return true
    end
    local args = {}
    for word in string.gmatch(rest, "%S+") do
        args[#args + 1] = word
    end
    local ok, err = pcall(fn, self, player, args)
    if not ok then
        log("command /" .. cmd .. " failed: " .. tostring(err))
        self:tell(player, "Command failed: /" .. cmd)
    end
    return true
end

--- Reads the chat text out of the engine "Chat" data packet.
function AdminCommands:getChatText(data)
    if type(data) == "string" then
        return data
    end
    if DataBuilder == nil then
        return nil
    end
    local ok, builder = pcall(function() return DataBuilder.new():fromData(data) end)
    if not ok or builder == nil then
        return nil
    end
    for _, getter in ipairs({ "getParam", "getStringParam", "getNumberParam" }) do
        local okv, v = pcall(function() return builder[getter](builder, "text") end)
        if okv and type(v) == "string" then
            return v
        end
    end
    return nil
end

function AdminCommands:onChat(userId, data)
    if PlayerManager == nil then
        return
    end
    local player = PlayerManager:getPlayerByUserId(userId)
    if player == nil then
        return
    end
    self:handleChat(player, self:getChatText(data))
end

function AdminCommands:init()
    if self.inited then
        return
    end
    self.inited = true
    log("ready")
    for _, m in ipairs({ "base.util.MsgSender", "base.messages.IMessages", "base.code.GameOverCode", "base.util.VectorUtil" }) do
        pcall(require, m)
    end
    -- Games that have their own chat handler (BedWars) call handleChat directly.
    -- For the others, listen to the engine "Chat" packet if the engine provides it.
    pcall(function()
        if PlayerSendChatEvent ~= nil then
            return
        end
        if CommonDataEvents == nil or IScriptEvent == nil then
            return
        end
        local evt = IScriptEvent.new()
        CommonDataEvents:registerEvent("Chat", evt)
        evt:registerCallBack(function(userId, data)
            AdminCommands:onChat(userId, data)
        end)
    end)
end

return AdminCommands
