-- ==================== 配置区 ====================
local Config = {
    -- 功能开关（想关哪个直接改 false）
    EnableSprint = true,
    EnablePotion = true,
    EnableChest  = true,
    PrintZoneId  = true, -- 进到未收录的深宫层段时，自动在聊天框打印地图编号

    -- 地图限制
    -- true  = 只在下面 AllowedTerritories 列出的妖宫层段生效（最稳）
    -- false = 所有深层迷宫内都生效（野外、主城、门口和普通副本不生效）
    StrictTerritoryCheck = true,
    AllowedTerritories = {
        [1283] = true, -- 朝圣交错路 21~30 层
        -- 以后爬其他层段，把聊天框打印出来的编号按同样格式加进来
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
    PotionItemId   = 47701, -- 逸级恢复药基础编号
    HpThreshold    = 75,    -- 低于这个血量百分比自动喝药
    PotionCooldown = 67.0,   -- 喝药后冷却间隔（秒）

    -- 埋藏宝藏兜底设置
    ChestDataId        = 2007543, -- 已踩出的“埋藏的宝藏”编号
    ChestStuckDelay    = 2.0,     -- 发现宝箱后等几秒再出手（防跟主脚本抢操作，想秒飞改 0）
    ChestMaxDistance   = 100.0,   -- 检测半径（米）
    ChestRetryCooldown = 1.0,     -- 没开成时隔几秒再试

    -- 循环节奏与过图恢复缓冲
    TickInterval       = 0.5, -- 主循环间隔（秒）
    UnblockSprintDelay = 0.5, -- 结束黑屏/交互后缓冲多久再按冲刺
    UnblockPotionDelay = 15.0, -- 结束黑屏/交互后缓冲多久再判断吃药（防等级同步误吃）
}

-- ==================== 基础工具 ====================
local function log(msg)
    yield("/echo [深宫助手] " .. msg)
end

local function safe(fn, fallback)
    local ok, a, b = pcall(fn)
    if ok and a ~= nil then
        return a, b
    end
    return fallback, nil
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

-- ==================== 状态与地图判断（纯数字编号版） ====================
-- 2=倒地, 4=骑坐骑, 25=占用, 27=读条咏唱, 31=事件占用, 32=任务/开箱交互,
-- 33=传送动画, 35=过场事件, 45=黑屏过图, 51=切图过渡, 78=观看剧情
local BLOCK_IDS = { 2, 4, 25, 27, 31, 32, 33, 35, 45, 51, 78 }
local IN_DEEP_DUNGEON_ID = 79

local function getZone()
    return safe(function() return Svc.ClientState.TerritoryType end, 0)
end

local function isPlayerAvailable()
    return safe(function() return Player.Available == true end, false)
end

local function isInDeepDungeon()
    return safe(function() return Svc.Condition[IN_DEEP_DUNGEON_ID] == true end, false)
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

local function isInBlockedState()
    for _, id in ipairs(BLOCK_IDS) do
        if safe(function() return Svc.Condition[id] == true end, false) then
            return true
        end
    end
    return false
end

-- ==================== 冲刺模块 ====================
local function hasAnySkipStatus()
    return safe(function()
        local statusList = Player.Status
        if not statusList then return false end
        for i = 0, statusList.Count - 1 do
            local status = statusList:get_Item(i)
            if status and Config.SprintSkipStatusIds[status.StatusId] then
                return true
            end
        end
        return false
    end, false)
end

-- ==================== 吃药模块 ====================
local function getHpInfo()
    local cur, max = safe(function()
        local lp = Svc.Objects.LocalPlayer
        return lp.CurrentHp, lp.MaxHp
    end, nil)
    if cur and max and max > 0 then
        return (cur / max) * 100, "Svc.Objects.LocalPlayer"
    end

    local pct = safe(function() return Entity.Player.HealthPercent end, nil)
    if pct then
        return pct, "Entity.Player"
    end

    cur, max = safe(function()
        local lp = Svc.ClientState.LocalPlayer
        return lp.CurrentHp, lp.MaxHp
    end, nil)
    if cur and max and max > 0 then
        return (cur / max) * 100, "Svc.ClientState.LocalPlayer"
    end

    cur, max = safe(function() return Player.CurrentHp, Player.MaxHp end, nil)
    if cur and max and max > 0 then
        return (cur / max) * 100, "Player"
    end

    return nil, "未读到"
end

local function findPotion()
    local item = safe(function()
        return Inventory.GetInventoryItem(Config.PotionItemId)
    end, nil)

    if not item then
        return nil, "未找到"
    end

    -- 尝试读取物品对象本身的高品质标记，读不到就如实显示已找到
    local isHq = safe(function()
        if item.IsHq ~= nil then return item.IsHq end
        if item.IsHighQuality ~= nil then return item.IsHighQuality end
        return nil
    end, nil)

    if isHq == true then
        return item, "已找到(高品质)"
    elseif isHq == false then
        return item, "已找到(普通)"
    else
        return item, "已找到(编号" .. tostring(Config.PotionItemId) .. ")"
    end
end

-- ==================== 宝藏兜底模块 ====================
local function getPlayerPos()
    return safe(function()
        if Entity and Entity.Player and Entity.Player.Position then
            return Entity.Player.Position
        end
        if Svc.Objects and Svc.Objects.LocalPlayer and Svc.Objects.LocalPlayer.Position then
            return Svc.Objects.LocalPlayer.Position
        end
        return nil
    end, nil)
end

local function distSqTo(x, y, z)
    local p = getPlayerPos()
    if not p then return 999999 end
    local dx, dy, dz = p.X - x, p.Y - y, p.Z - z
    return dx * dx + dy * dy + dz * dz
end

local function findTargetChest(nearX, nearY, nearZ, maxDist)
    local refX, refY, refZ
    if nearX then
        refX, refY, refZ = nearX, nearY, nearZ
    else
        local p = getPlayerPos()
        if not p then return nil end
        refX, refY, refZ = p.X, p.Y, p.Z
    end

    local best, bestD2 = nil, (maxDist or Config.ChestMaxDistance) ^ 2
    pcall(function()
        local len = Svc.Objects.Length
        if type(len) ~= "number" then return end
        for i = 0, len - 1 do
            local o = Svc.Objects[i]
            if o and o.Position and o.DataId == Config.ChestDataId and o.IsTargetable == true then
                local pos = o.Position
                local dx, dy, dz = pos.X - refX, pos.Y - refY, pos.Z - refZ
                local d2 = dx * dx + dy * dy + dz * dz
                if d2 <= bestD2 then
                    best, bestD2 = o, d2
                end
            end
        end
    end)
    return best
end

local function tpAndOpenChest(x, y, z)
    local zone = getZone()
    if zone == 0 or not isInTargetDungeon() or isInBlockedState() then
        return false
    end

    if distSqTo(x, y, z) > 9.0 then
        yield(string.format("/stp %.4f %.4f %.4f %d", x, y, z, zone))
        sleep(0.5)
    end

    if not isInTargetDungeon() or isInBlockedState() then
        return false
    end

    if distSqTo(x, y, z) <= 9.0 then
        local freshChest = findTargetChest(x, y, z, 4.0)
        if not freshChest then
            return true
        end
        pcall(function() Svc.Targets.Target = freshChest end)
        sleep(0.25)
        if not pcall(function() Entity.Target:Interact() end) then
            yield("/interact")
        end
        sleep(0.8)
    end

    return findTargetChest(x, y, z, 4.0) == nil
end

-- ==================== 启动自检 ====================
local initPct, hpSrc = getHpInfo()
local _, itemSrc = findPotion()
log(string.format(
    "已启动 | 地图=%d(深宫:%s/允许:%s) | 血量=%.1f%%(%s) | 药品=%s",
    getZone(), tostring(isInDeepDungeon()), tostring(isInTargetDungeon()),
    initPct or -1, hpSrc, itemSrc
))

-- ==================== 主循环 ====================
local lastZone           = -1
local wasBlocked         = false
local unblockedAt        = now()
local lastSprintTime     = -999
local lastPotionTime     = -999
local lastChestRetryTime = -999
local chestTrackedKey    = nil
local chestFirstSeenTime = 0

while true do
    local currentZone = getZone()
    if Config.PrintZoneId and currentZone ~= 0 and currentZone ~= lastZone then
        lastZone = currentZone
        if isInDeepDungeon() and not Config.AllowedTerritories[currentZone] then
            log(string.format("发现未收录深宫地图，可加入白名单：[%d] = true,", currentZone))
        end
    end

    local blocked = (not isPlayerAvailable()) or (not isInTargetDungeon()) or isInBlockedState()

    if blocked then
        wasBlocked = true
        chestTrackedKey = nil
        chestFirstSeenTime = 0
        sleep(Config.TickInterval)
    else
        local t = now()
        if wasBlocked then
            wasBlocked = false
            unblockedAt = t
        end

        local acted = false

        -- 1. 自动吃药（最高优先级）
        if Config.EnablePotion
            and (t - unblockedAt >= Config.UnblockPotionDelay)
            and (t - lastPotionTime >= Config.PotionCooldown)
        then
            local hpPercent = getHpInfo()
            if hpPercent and hpPercent > 0 and hpPercent < Config.HpThreshold then
                local item = findPotion()
                if item then
                    local ok = pcall(function() item:Use() end)
                    if not ok then
                        log("找到药品但调用失败")
                    end
                    lastPotionTime = now()
                    acted = true
                end
            end
        end

        -- 2. 埋藏宝藏防卡死兜底
        if Config.EnableChest and not acted then
            local chest = findTargetChest()
            if not chest then
                chestTrackedKey = nil
                chestFirstSeenTime = 0
            else
                local pos = chest.Position
                local x, y, z = pos.X, pos.Y, pos.Z
                local key = string.format("%.1f_%.1f_%.1f", x, y, z)

                if key ~= chestTrackedKey then
                    chestTrackedKey = key
                    chestFirstSeenTime = t
                end

                if (t - chestFirstSeenTime >= Config.ChestStuckDelay)
                    and (t - lastChestRetryTime >= Config.ChestRetryCooldown)
                then
                    log(string.format("宝箱停留超过 %.1f 秒未开启，介入传送开箱...", Config.ChestStuckDelay))
                    local opened = tpAndOpenChest(x, y, z)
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

        -- 3. 自动冲刺
        if Config.EnableSprint
            and not acted
            and (t - unblockedAt >= Config.UnblockSprintDelay)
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