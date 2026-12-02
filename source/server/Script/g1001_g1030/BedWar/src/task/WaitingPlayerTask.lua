-- WaitPlayerTask.lua
require "base.util.class"
require "base.util.MsgSender"
require "base.task.ITask"

local CWaitPlayerTask = class("WaitingPlayerTask", ITask)

-- Chat / bottom-tip countdown used while a single player is waiting alone.
-- Uses the same (English) "waiting" message as the normal countdown.
local function sendSoloHint(seconds)
    if seconds >= 60 and seconds % 60 == 0 then
        MsgSender.sendMsg(IMessages:msgWaitPlayerEnough(seconds / 60, IMessages.UNIT_MINUTE, false))
    elseif seconds >= 60 and seconds % 30 == 0 then
        MsgSender.sendMsg(IMessages:msgWaitPlayerEnough(seconds / 60, IMessages.UNIT_MINUTE, true))
    elseif seconds == 30 or seconds == 20 then
        MsgSender.sendMsg(IMessages:msgWaitPlayerEnough(seconds, IMessages.UNIT_SECOND, false))
    elseif seconds <= 10 and seconds > 0 then
        MsgSender.sendBottomTips(3, IMessages:msgWaitPlayerEnough(seconds, IMessages.UNIT_SECOND, false))
        if seconds <= 3 then
            HostApi.sendPlaySound(0, 12);
        else
            HostApi.sendPlaySound(0, 11);
        end
    end
end

function CWaitPlayerTask:onTick(ticks)

    if PlayerManager:isPlayerFull() then
        self:stop()
        return
    end

    -- Only one player on the server: separate countdown (GameConfig.soloStartTime, 180 s by default).
    -- After it ends the game starts with just this player.
    if PlayerManager:getPlayerCount() == 1 then
        local soloTime = GameConfig.soloStartTime or 180
        self.soloTicks = (self.soloTicks or 0) + 1

        if self.soloTicks == 1 then
            -- show the full time right away
            sendSoloHint(soloTime)
        end

        if self.soloTicks >= soloTime then
            GameMatch.soloMode = true
            self:stop()
            return
        end

        local soloSeconds = soloTime - self.soloTicks
        if soloSeconds == 12 then
            HostApi.sendStartGame(PlayerManager:getPlayerCount())
        end
        sendSoloHint(soloSeconds)
        return
    end

    -- 0 or 2+ players: the solo countdown starts from the beginning next time
    self.soloTicks = 0

    if (ticks >= GameConfig.waitingPlayerTime) then
        self:stop()
        return
    end

    local seconds = GameConfig.waitingPlayerTime - ticks;
    
    if seconds == 12 then
        HostApi.sendStartGame(PlayerManager:getPlayerCount())
    end

    if seconds >= 60 and seconds % 60 == 0 then
        MsgSender.sendMsg(IMessages:msgWaitPlayerEnough(seconds / 60, IMessages.UNIT_MINUTE, false))

    elseif seconds >= 60 and seconds % 30 == 0 then
        if seconds % 60 == 0 then
            MsgSender.sendMsg(IMessages:msgWaitPlayerEnough(seconds / 60, IMessages.UNIT_MINUTE, false))
        else
            MsgSender.sendMsg(IMessages:msgWaitPlayerEnough(seconds / 60, IMessages.UNIT_MINUTE, true))
        end
    elseif seconds <= 10 and seconds > 0 then
        MsgSender.sendBottomTips(3, IMessages:msgWaitPlayerEnough(seconds, IMessages.UNIT_SECOND, false))
        if seconds <= 3 then
            HostApi.sendPlaySound(0, 12);
        else
            HostApi.sendPlaySound(0, 11);
        end
    end

end

function CWaitPlayerTask:onCreate()
    GameMatch.curStatus = self.status
    self.soloTicks = 0
end

function CWaitPlayerTask:stop()
    SecTimer.stopTimer(self.timer)
    HostApi.sendStartGame(PlayerManager:getPlayerCount())
    HostApi.sendGameStatus(0, 1)
    GameMatch:prepareMatch()
end

WaitingPlayerTask = CWaitPlayerTask.new(1)

return WaitingPlayerTask

-- endregion
