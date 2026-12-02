--GameMain
package.path = package.path ..';..\\?.lua'

require "Match"
require "base.BaseMain"
require "task.GameTimeTask"
require "config.GameConfig"
require "listener.GameListener"
require "listener.PlayerListener"
require "listener.BlockListener"
require "listener.ChestListener"
require "listener.RankListener"
require "listener.LogicListener"

ScriptMain = {}

function ScriptMain.init()
    HostApi.log("ScriptMain.init")
    GameListener:init()
    PlayerListener:init()
    ChestListener:init()
    BlockListener:init()
    RankListener:init()
    LogicListener:init()
    BaseMain:setGameType(GameMatch.gameType)
    HostApi.setAttackCoefficientX(0.03)
end

ScriptMain:init()

-- Admin chat commands (/fly /speed /kick /lab /dev /startgm /cut)
local acOk, acErr = pcall(function()
    require "AdminCommands"
    AdminCommands:init()
end)
if not acOk and HostApi ~= nil then
    pcall(HostApi.log, "[AdminCommands] failed to load: " .. tostring(acErr))
end
