-- ==================== 配置区 ====================
local Config = {
    -- 功能开关（想关哪个直接改 false）
    EnableSprint = true,
    EnablePotion = true,
    EnableChest  = true, -- 如果主插件开埋藏宝藏本身不卡，改成 false 彻底不碰对象表最稳
    PrintZoneId  = true, -- 进到未收录的深宫层段时，自动在聊天框打印地图编号

    -- 地图限制
    StrictTerritoryCheck = true,
    AllowedTerritories = {
        [1283] = true, -- 朝圣交错路 21~30 层
    },

    -- 自动冲刺设置
    SprintCooldown = 1.2,
    SprintSkipStatusIds = {
        [50]   = true, -- 普通冲刺
        [4709] = true,
        [4385] = true,
        [3125] = true,
        [2997] = true,
        [2996] = true,
        [1548] = true,
    },

    -- 自动吃药设置
    PotionItemId       = 47701, -- 逸级恢复药基础编号
    HpThreshold        = 75,    -- 低于这个血量百分比自动喝药
    PotionCooldown     = 67.0,  -- 喝药后冷却间隔（秒）
    PotionFailRetry    = 2.0,   -- 调用喝药报错时的重试间隔（秒）

    -- 埋藏宝藏兜底设置
    ChestDataId         = 2007543, -- 已踩出的“埋藏的宝藏”编号
    ChestScanStartIndex = 200,     -- 跳过 0~199 的战斗单位槽位，只扫后面的事件物体区
    ChestScanInterval   = 1.5,     -- 平时每隔几秒扫一次对象表
    ChestStuckDelay     = 2.0,     -- 发现宝箱后等几秒再出手
    ChestMaxDistance    = 100.0,   -- 检测半径（米）
    ChestRetryCooldown  = 1.0,     -- 没开成时隔几秒再试

    -- 循环节奏与恢复缓冲
    TickInterval           = 0.5,  -- 主循环间隔（秒）
    UnblockSprintDelay     = 0.5,  -- 结束过图/读条/交互后缓冲多久再按冲刺
    ZoneChangePotionDelay  = 15.0, -- 刚进新地图/新层段后缓冲多久再吃药（防等级同步误吃）
    FloorChangePotionDelay = 3.0,  -- 同地图内踩传送切楼层后的吃药缓冲（秒）
}

-- ==================== 基础工具 ====================
local function log(msg)
    yield("/echo [深宫助手] " .. msg)
end

local fallbackClock = 0
local hasOsClock = pcall(function() return os and type(os.clock) == "function" and os.clock() end)

local function now()
    if hasOsClock then
        local ok, t = pcall(os.clock)
        if ok and type(t) == "number" then
            return t
        end
    end
    return fallbackClock
end

local function sleep(sec)
    fallbackClock = fallbackClock + sec
    yield("/wait " .. tostring(sec))
end

-- ==================== 状态与地图判断 ====================
local ZONE_BLOCK_IDS   = { 33, 35, 45, 51, 78 }
local ACTION_BLOCK_IDS = { 2, 4, 25, 27, 31, 32 }
local IN_DEEP_DUNGEON_ID = 79

local function _getZone() return Svc.ClientState.TerritoryType end
local function _isAvailable() return Player.Available == true end
local function _isInDD() return Svc.Condition[IN_DEEP_DUNGEON_ID] == true end

local function _checkZoneBlocked()
    for _, id in ipairs(ZONE_BLOCK_IDS) do
        if Svc.Condition[id] == true then return true end
    end
    return false
end

local function _checkActionBlocked()
    for _, id in ipairs(ACTION_BLOCK_IDS) do
        if Svc.Condition[id] == true then return true end
    end
    return false
end

local function getZone()
    local ok, z = pcall(_getZone)
    return (ok and type(z) == "number") and z or 0
end

local function isPlayerAvailable()
    local ok, v = pcall(_isAvailable)
    return ok and v == true
end

local function isInDeepDungeon()
    local ok, v = pcall(_isInDD)
    return ok and v == true
end

local function isInTargetDungeon()
    local zone = getZone()
    if zone == 0 or not isInDeepDungeon() then
        return false
    end
    if Config.StrictTerritoryCheck then
        return Config.AllowedTerritories[zone] == true
    end
    return true
end

local function isZoneBlocked()
    local ok, v = pcall(_checkZoneBlocked)
    return ok and v == true
end

local function isActionBlocked()
    local ok, v = pcall(_checkActionBlocked)
    return ok and v == true
end

-- ==================== 冲刺模块 ====================
local function _hasAnySkipStatus()
    local statusList = Player.Status
    if not statusList then return false end
    for i = 0, statusList.Count - 1 do
        local status = statusList:get_Item(i)
        if status and Config.SprintSkipStatusIds[status.StatusId] then
            return true
        end
    end
    return false
end

local function hasAnySkipStatus()
    local ok, v = pcall(_hasAnySkipStatus)
    return ok and v == true
end

-- ==================== 吃药模块 ====================
local function _getEntityHpPct() return Entity.Player.HealthPercent end
local function _getPlayerHpPair() return Player.CurrentHp, Player.MaxHp end

local function getHpInfo()
    local ok, pct = pcall(_getEntityHpPct)
    if ok and type(pct) == "number" then
        return pct, "Entity.Player"
    end

    local ok2, cur, max = pcall(_getPlayerHpPair)
    if ok2 and type(cur) == "number" and type(max) == "number" and max > 0 then
        return (cur / max) * 100, "Player"
    end

    return nil, "未读到"
end

local function findPotion()
    local ok, item = pcall(function()
        return Inventory.GetInventoryItem(Config.PotionItemId)
    end)

    if not ok or not item then
        return nil, "未找到"
    end

    local okHq, isHq = pcall(function()
        if item.IsHq ~= nil then return item.IsHq end
        if item.IsHighQuality ~= nil then return item.IsHighQuality end
        return nil
    end)

    if okHq and isHq == true then
        return item, "已找到(高品质)"
    elseif okHq and isHq == false then
        return item, "已找到(普通)"
    else
        return item, "已找到(编号" .. tostring(Config.PotionItemId) .. ")"
    end
end

-- ==================== 宝藏兜底模块 ====================
local function _getPlayerCoords()
    local p = Entity and Entity.Player and Entity.Player.Position
    if p then return p.X, p.Y, p.Z end
    return nil
end

local function getPlayerCoords()
    local ok, x, y, z = pcall(_getPlayerCoords)
    if ok and x then return x, y, z end
    return nil
end

local function distSqTo(x, y, z)
    local px, py, pz = getPlayerCoords()
    if not px then return 999999 end
    local dx, dy, dz = px - x, py - y, pz - z
    return dx * dx + dy * dy + dz * dz
end

local function findTargetChestPos(nearX, nearY, nearZ, maxDist)
    local refX, refY, refZ
    if nearX then
        refX, refY, refZ = nearX, nearY, nearZ
    else
        refX, refY, refZ = getPlayerCoords()
        if not refX then return nil end
    end

    local bestX, bestY, bestZ = nil, nil, nil
    local bestD2 = (maxDist or Config.ChestMaxDistance) ^ 2

    pcall(function()
        local len = Svc.Objects.Length
        if type(len) ~= "number" or len <= 0 then return end
        local startIdx = (len > Config.ChestScanStartIndex) and Config.ChestScanStartIndex or 0
        for i = startIdx, len - 1 do
            local o = Svc.Objects[i]
            if o and o.DataId == Config.ChestDataId and o.IsTargetable == true then
                local pos = o.Position
                if pos then
                    local dx, dy, dz = pos.X - refX, pos.Y - refY, pos.Z - refZ
                    local d2 = dx * dx + dy * dy + dz * dz
                    if d2 <= bestD2 then
                        bestX, bestY, bestZ, bestD2 = pos.X, pos.Y, pos.Z, d2
                    end
                end
            end
            o = nil
        end
    end)

    pcall(collectgarbage, "collect")
    return bestX, bestY, bestZ
end

local function targetChestNear(x, y, z, maxDist)
    local targeted = false
    local maxD2 = (maxDist or 4.0) ^ 2

    pcall(function()
        local len = Svc.Objects.Length
        if type(len) ~= "number" or len <= 0 then return end
        local startIdx = (len > Config.ChestScanStartIndex) and Config.ChestScanStartIndex or 0
        for i = startIdx, len - 1 do
            local o = Svc.Objects[i]
            if o and o.DataId == Config.ChestDataId and o.IsTargetable == true then
                local pos = o.Position
                if pos then
                    local dx, dy, dz = pos.X - x, pos.Y - y, pos.Z - z
                    if dx * dx + dy * dy + dz * dz <= maxD2 then
                        Svc.Targets.Target = o
                        targeted = true
                        o = nil
                        break
                    end
                end
            end
            o = nil
        end
    end)

    pcall(collectgarbage, "collect")
    return targeted
end

local function tpAndOpenChest(x, y, z)
    local zone = getZone()
    if zone == 0 or not isInTargetDungeon() or isZoneBlocked() or isActionBlocked() then
        return false
    end

    if distSqTo(x, y, z) > 9.0 then
        yield(string.format("/stp %.4f %.4f %.4f %d", x, y, z, zone))
        sleep(0.5)
    end

    if not isInTargetDungeon() or isZoneBlocked() or isActionBlocked() then
        return false
    end

    if distSqTo(x, y, z) <= 9.0 then
        if not targetChestNear(x, y, z, 4.0) then
            return true
        end
        sleep(0.25)
        if not pcall(function() Entity.Target:Interact() end) then
            yield("/interact")
        end
        sleep(0.8)
    end

    local stillX = findTargetChestPos(x, y, z, 4.0)
    return stillX == nil
end

-- ==================== 启动自检 ====================
local initPct, hpSrc = getHpInfo()
local _, itemSrc = findPotion()
log(string.format(
    "已启动 | 地图=%d(深宫:%s/允许:%s) | 血量=%.1f%%(%s) | 药品=%s | 宝藏兜底=%s",
    getZone(), tostring(isInDeepDungeon()), tostring(isInTargetDungeon()),
    initPct or -1, hpSrc, itemSrc, tostring(Config.EnableChest)
))

-- ==================== 主循环 ====================
local lastPrintedZone    = -1
local lastPotionZone     = getZone()
local pendingZoneChange  = false
local wasZoneBlocked     = false
local wasActionBlocked   = false
local zoneUnblockedAt    = now()
local actionUnblockedAt  = now()
local potionReadyAt      = now()
local lastSprintTime     = -999
local nextPotionTime     = 0
local lastChestScanTime  = -999
local lastChestRetryTime = -999
local chestTrackedKey    = nil
local chestFirstSeenTime = 0

while true do
    local currentZone = getZone()

    if Config.PrintZoneId and currentZone ~= 0 and currentZone ~= lastPrintedZone then
        lastPrintedZone = currentZone
        if isInDeepDungeon() and not Config.AllowedTerritories[currentZone] then
            log(string.format("发现未收录深宫地图，可加入白名单：[%d] = true,", currentZone))
        end
    end

    -- 检测到切换了不同地图编号，标记需要执行较长的进本吃药保护
    if currentZone ~= 0 and currentZone ~= lastPotionZone then
        lastPotionZone = currentZone
        pendingZoneChange = true
        local tChange = now()
        if tChange + Config.ZoneChangePotionDelay > potionReadyAt then
            potionReadyAt = tChange + Config.ZoneChangePotionDelay
        end
    end

    local zoneBlocked = (not isPlayerAvailable()) or (not isInTargetDungeon()) or isZoneBlocked()

    if zoneBlocked then
        wasZoneBlocked = true
        chestTrackedKey = nil
        chestFirstSeenTime = 0
        sleep(Config.TickInterval)
    else
        local t = now()
        if wasZoneBlocked then
            wasZoneBlocked = false
            zoneUnblockedAt = t
            local delay = pendingZoneChange and Config.ZoneChangePotionDelay or Config.FloorChangePotionDelay
            pendingZoneChange = false
            if t + delay > potionReadyAt then
                potionReadyAt = t + delay
            end
        end

        if isActionBlocked() then
            wasActionBlocked = true
            sleep(Config.TickInterval)
        else
            if wasActionBlocked then
                wasActionBlocked = false
                actionUnblockedAt = t
            end

            local acted = false

            -- 1. 自动吃药
            if Config.EnablePotion
                and t >= potionReadyAt
                and t >= nextPotionTime
            then
                local hpPercent = getHpInfo()
                if hpPercent and hpPercent > 0 and hpPercent < Config.HpThreshold then
                    local item = findPotion()
                    if item then
                        local ok = pcall(function() item:Use() end)
                        if ok then
                            nextPotionTime = now() + Config.PotionCooldown
                        else
                            log("找到药品但调用失败，稍后重试")
                            nextPotionTime = now() + Config.PotionFailRetry
                        end
                        acted = true
                    end
                end
            end

            -- 2. 埋藏宝藏防卡死兜底
            if Config.EnableChest and not acted then
                if chestTrackedKey ~= nil or (t - lastChestScanTime >= Config.ChestScanInterval) then
                    lastChestScanTime = t
                    local cx, cy, cz = findTargetChestPos()
                    if not cx then
                        chestTrackedKey = nil
                        chestFirstSeenTime = 0
                    else
                        local key = string.format("%.1f_%.1f_%.1f", cx, cy, cz)
                        if key ~= chestTrackedKey then
                            chestTrackedKey = key
                            chestFirstSeenTime = t
                        end

                        if (t - chestFirstSeenTime >= Config.ChestStuckDelay)
                            and (t - lastChestRetryTime >= Config.ChestRetryCooldown)
                        then
                            log(string.format("宝箱停留超过 %.1f 秒未开启，介入传送开箱...", Config.ChestStuckDelay))
                            local opened = tpAndOpenChest(cx, cy, cz)
                            if opened then
                                log("宝箱已处理，继续监控")
                                chestTrackedKey = nil
                                chestFirstSeenTime = 0
                            else
                                log("这次没开成，稍后重试")
                                lastChestRetryTime = now()
                            end
                            acted = true
                        end
                    end
                end
            end

            -- 3. 自动冲刺
            if Config.EnableSprint
                and not acted
                and (t - zoneUnblockedAt >= Config.UnblockSprintDelay)
                and (t - actionUnblockedAt >= Config.UnblockSprintDelay)
                and (t - lastSprintTime >= Config.SprintCooldown)
            then
                if not hasAnySkipStatus() then
                    yield("/ac 冲刺")
                    lastSprintTime = now()
                end
            end

            sleep(Config.TickInterval)
        end
    end
end