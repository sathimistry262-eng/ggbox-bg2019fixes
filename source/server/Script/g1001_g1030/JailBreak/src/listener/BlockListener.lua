--region *.lua
--Date
--此文件由[BabeLua]插件自动生成

require "config.BlockConfig"
require "Match"

BlockListener = {}

function BlockListener:init()
    BlockBreakEvent.registerCallBack(self.onBlockBreak)
    PlayerPlaceBlockEvent.registerCallBack(self.onBlockPlace)
    BlockTNTExplodeEvent.registerCallBack(self.onBlockTNTExplode)
end

function BlockListener.onBlockBreak(rakssid, blockId, vec3)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end
    local canBreak = BlockConfig:canBreakBlock(blockId, player:getHeldItemId())
    if canBreak and blockId == BlockID.SAND then
        player:onBreakSand()
    end
    return canBreak
end

function BlockListener.onBlockPlace(rakssid, blockId, blockMeta, vec3)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end
    return BlockConfig:canPlaceBlock(blockId)
end

function BlockListener.onBlockTNTExplode(entityId, pos, attr)
    attr.isBreakBlock = false
    return false
end


-- ===== Build mode: allow breaking and placing blocks =====
-- Set ALLOW_BUILD = false to restore the original rules of this game.
if ALLOW_BUILD == nil then ALLOW_BUILD = true end
do
    local function allowBuild(orig)
        return function(...)
            local ok, res = pcall(orig, ...)
            if ALLOW_BUILD ~= false then return true end
            if ok then return res end
            return false
        end
    end
    BlockListener.onBlockBreak = allowBuild(BlockListener.onBlockBreak)
    BlockListener.onBlockPlace = allowBuild(BlockListener.onBlockPlace)
end

return BlockListener
--endregion
