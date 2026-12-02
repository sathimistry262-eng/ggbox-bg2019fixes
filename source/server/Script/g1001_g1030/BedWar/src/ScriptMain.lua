--GameMain
package.path = package.path .. ';..\\?.lua';

require "Match"
require "base.BaseMain"
require "config.GameConfig"
require "listener.GameListener"
require "listener.PlayerListener"
require "listener.BlockListener"
require "listener.LogicListener"

require "task.WaitingPlayerTask"
require "task.GamePrepareTask"
require "task.GameTimeTask"
require "task.GameOverTask"
require "listener.CustomListener"

ScriptMain = {}

function ScriptMain.init()
    HostApi.log("ScriptMain.init")
    GameListener:init()
    PlayerListener:init()
    BlockListener:init()
    LogicListener:init()
    CustomListener:init()
    BaseMain:setGameType(GameMatch.gameType)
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
