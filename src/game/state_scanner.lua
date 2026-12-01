--- Real-time battlefield state scanner, spatial query helper, and diff event dispatcher.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Env = Import("core/env")
local Constants = Import("game/constants")

local StateScanner = {}
StateScanner.__index = StateScanner

--------------------------------------------------------------------------------
-- Number & Fraction Text Parsers (K/M/B/T, Currency, Commas, Wave Formats)
--------------------------------------------------------------------------------

local SUFFIX_MULTIPLIERS = {
    k = 1e3,
    m = 1e6,
    b = 1e9,
    t = 1e12,
}

--- Parses formatted numbers such as "$1,250", "$1.5M", "$3.25B", "205K", "Wave 15/30".
--- Returns nil safely on invalid input.
--- @param raw any
--- @return number|nil
function StateScanner.parseNumberText(raw)
    if type(raw) == "number" then
        if raw ~= raw or raw == math.huge or raw == -math.huge then
            return nil
        end
        return raw
    end
    if type(raw) ~= "string" then
        return nil
    end

    local cleaned = raw:match("^%s*(.-)%s*$")
    if cleaned == "" then
        return nil
    end

    cleaned = cleaned:gsub(",", "")
    cleaned = cleaned:gsub("[$]", "")

    local sign, numPart, suffix = cleaned:match("([+-]?)(%d+%.?%d*)([KkMmBbTt]?)")
    if not numPart then
        sign, numPart, suffix = cleaned:match("([+-]?)(%.%d+)([KkMmBbTt]?)")
    end
    if not numPart then
        return nil
    end

    local base = tonumber((sign or "") .. numPart)
    if not base then
        return nil
    end

    if suffix and suffix ~= "" then
        local mult = SUFFIX_MULTIPLIERS[string.lower(suffix)]
        if mult then
            base = base * mult
        end
    end

    return base
end

--- Parses fraction strings like "Wave 15/30" or "100 / 250" into (current, max).
--- @param raw any
--- @return number|nil, number|nil
function StateScanner.parseFractionText(raw)
    if type(raw) ~= "string" then
        return StateScanner.parseNumberText(raw), nil
    end
    local left, right = raw:match("([^/]+)/(.+)")
    if left and right then
        return StateScanner.parseNumberText(left), StateScanner.parseNumberText(right)
    end
    return StateScanner.parseNumberText(raw), nil
end

--------------------------------------------------------------------------------
-- Vector & Instance Extraction Helpers
--------------------------------------------------------------------------------

local function extractVec3(val)
    if val == nil then
        return nil
    end
    local t = type(val)
    if t == "table" or t == "userdata" then
        local ok, x, y, z = pcall(function()
            local vx = val.X ~= nil and val.X or val.x
            local vy = val.Y ~= nil and val.Y or val.y
            local vz = val.Z ~= nil and val.Z or val.z
            return vx, vy, vz
        end)
        if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
            return { x = x, y = y, z = z }
        end
    end
    return nil
end

local function safeGetChildren(inst)
    if inst == nil then
        return {}
    end
    local ok, children = pcall(function()
        return inst:GetChildren()
    end)
    if ok and type(children) == "table" then
        return children
    end
    return {}
end

local function safeFindFirstChild(inst, name, recursive)
    if inst == nil or type(name) ~= "string" then
        return nil
    end
    local ok, child = pcall(function()
        if recursive then
            return inst:FindFirstChild(name, true)
        end
        return inst:FindFirstChild(name)
    end)
    if ok then
        return child
    end
    return nil
end

local function safeGetAttribute(inst, attrName)
    if inst == nil then
        return nil
    end
    local ok, val = pcall(function()
        if type(inst.GetAttribute) == "function" then
            return inst:GetAttribute(attrName)
        end
        return nil
    end)
    if ok then
        return val
    end
    return nil
end

local function safeGetProperty(inst, propName)
    if inst == nil then
        return nil
    end
    local ok, val = pcall(function()
        return inst[propName]
    end)
    if ok then
        return val
    end
    return nil
end

local function readField(inst, candidateNames, defaultVal)
    if inst == nil then
        return defaultVal
    end
    local statsFolder = safeFindFirstChild(inst, "Stats") or safeFindFirstChild(inst, "Config")
    for i = 1, #candidateNames do
        local name = candidateNames[i]
        local attr = safeGetAttribute(inst, name)
        if attr ~= nil then
            return attr
        end
        local child = safeFindFirstChild(inst, name)
        if child ~= nil then
            local v = safeGetProperty(child, "Value")
            if v ~= nil then
                return v
            end
            local txt = safeGetProperty(child, "Text")
            if txt ~= nil then
                return txt
            end
        end
        if statsFolder ~= nil then
            local sub = safeFindFirstChild(statsFolder, name)
            if sub ~= nil then
                local v = safeGetProperty(sub, "Value")
                if v ~= nil then
                    return v
                end
            end
        end
    end
    return defaultVal
end

local function getInstancePosition(inst)
    if inst == nil then
        return { x = 0, y = 0, z = 0 }
    end
    local hrp = safeFindFirstChild(inst, "HumanoidRootPart")
    if hrp then
        local p = extractVec3(safeGetProperty(hrp, "Position"))
        if p then
            return p
        end
    end
    local primary = safeGetProperty(inst, "PrimaryPart")
    if primary then
        local p = extractVec3(safeGetProperty(primary, "Position"))
        if p then
            return p
        end
    end
    local okPivot, pivot = pcall(function()
        if type(inst.GetPivot) == "function" then
            return inst:GetPivot()
        end
        return nil
    end)
    if okPivot and pivot then
        local p = extractVec3(safeGetProperty(pivot, "Position"))
        if p then
            return p
        end
    end
    local directPos = extractVec3(safeGetProperty(inst, "Position"))
    if directPos then
        return directPos
    end
    local cf = safeGetProperty(inst, "CFrame")
    if cf then
        local p = extractVec3(safeGetProperty(cf, "Position"))
        if p then
            return p
        end
    end
    return { x = 0, y = 0, z = 0 }
end

local function getInstanceId(inst, fallbackPrefix, idx)
    local attrId = safeGetAttribute(inst, "Id") or safeGetAttribute(inst, "UnitId") or safeGetAttribute(inst, "EnemyId")
    if attrId ~= nil then
        return tostring(attrId)
    end
    local idChild = safeFindFirstChild(inst, "Id") or safeFindFirstChild(inst, "UID")
    if idChild then
        local v = safeGetProperty(idChild, "Value")
        if v ~= nil then
            return tostring(v)
        end
    end
    local name = tostring(safeGetProperty(inst, "Name") or fallbackPrefix)
    return name .. "#" .. tostring(idx)
end

local function findFirstContainer(parent, candidates)
    if parent == nil then
        return nil
    end
    for i = 1, #candidates do
        local c = safeFindFirstChild(parent, candidates[i])
        if c ~= nil then
            return c
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- StateScanner Constructor
--------------------------------------------------------------------------------

--- Creates a new StateScanner instance.
--- @param deps table|nil { env, logger, eventBus, config, constants, clock }
--- @return table
function StateScanner.new(deps)
    deps = deps or {}
    local self = setmetatable({
        _env = deps.env or Env,
        _logger = deps.logger,
        _eventBus = deps.eventBus,
        _config = deps.config,
        _constants = deps.constants or Constants,
        _clock = deps.clock or os.clock,
        _lastSnapshot = nil,
        _lastWave = nil,
        _waveStartTime = nil,
        _knownBosses = {},
        _lastControlledId = nil,
        _knownStunned = {},
        _lastMatchResult = "ongoing",
    }, StateScanner)
    return self
end

--- Extracts the current map anchor (origin Position & optional CFrame).
--- @return table { position = { x, y, z }, cframe = any|nil }
function StateScanner:getMapAnchor()
    local workspace = self._env.GetService("Workspace")
    if not workspace then
        return { position = { x = 0, y = 0, z = 0 }, cframe = nil }
    end
    local mapContainer = findFirstContainer(workspace, self._constants.Paths.MapContainers)
    if mapContainer then
        local anchorPart = safeFindFirstChild(mapContainer, "MapAnchor")
            or safeFindFirstChild(mapContainer, "Origin")
            or safeFindFirstChild(mapContainer, "Spawn")
            or safeGetProperty(mapContainer, "PrimaryPart")
            or mapContainer
        local pos = getInstancePosition(anchorPart)
        local cf = safeGetProperty(anchorPart, "CFrame")
        return { position = pos, cframe = cf }
    end
    return { position = { x = 0, y = 0, z = 0 }, cframe = nil }
end

local function getLocalPlayerInfo(env)
    local players = env.GetService("Players")
    if not players then
        return nil, nil, nil
    end
    local lp = safeGetProperty(players, "LocalPlayer")
    if not lp then
        return nil, nil, nil
    end
    local name = safeGetProperty(lp, "Name")
    local userId = safeGetProperty(lp, "UserId")
    return lp, name, userId
end

local function readHudValue(localPlayer, hudNames, labelNames)
    if not localPlayer then
        return nil
    end
    local playerGui = safeFindFirstChild(localPlayer, "PlayerGui") or safeGetProperty(localPlayer, "PlayerGui")
    if not playerGui then
        return nil
    end
    for i = 1, #hudNames do
        local gui = safeFindFirstChild(playerGui, hudNames[i])
        if gui then
            for j = 1, #labelNames do
                local lbl = safeFindFirstChild(gui, labelNames[j], true)
                if lbl then
                    local txt = safeGetProperty(lbl, "Text")
                    if txt ~= nil and txt ~= "" then
                        return txt
                    end
                    local val = safeGetProperty(lbl, "Value")
                    if val ~= nil then
                        return val
                    end
                end
            end
        end
    end
    return nil
end

local function extractAbilities(inst, catalogUnit)
    local abilities = {}
    local seen = {}

    local abFolder = safeFindFirstChild(inst, "Abilities") or safeFindFirstChild(inst, "Skills")
    if abFolder then
        local children = safeGetChildren(abFolder)
        for i = 1, #children do
            local child = children[i]
            local abName = tostring(safeGetProperty(child, "Name") or ("Ability" .. tostring(i)))
            local cd = tonumber(readField(child, { "Cooldown", "MaxCooldown" }, 0)) or 0
            local rem = tonumber(readField(child, { "Remaining", "CooldownRemaining", "Timer" }, 0)) or 0
            local readyAttr = readField(child, { "Ready", "IsReady" }, nil)
            local ready = readyAttr ~= nil and (readyAttr == true) or (rem <= 0)
            abilities[#abilities + 1] = {
                name = abName,
                slot = tonumber(readField(child, { "Slot" }, i)) or i,
                cooldown = cd,
                remaining = rem,
                ready = ready,
                range = tonumber(readField(child, { "Range" }, 0)) or 0,
            }
            seen[abName] = true
        end
    end

    if catalogUnit and type(catalogUnit.skills) == "table" then
        for skillName, meta in pairs(catalogUnit.skills) do
            if not seen[skillName] then
                abilities[#abilities + 1] = {
                    name = skillName,
                    slot = meta.slot or 1,
                    cooldown = meta.cooldown or 0,
                    remaining = 0,
                    ready = true,
                    range = meta.range or 0,
                    coneAngleDeg = meta.coneAngleDeg or 360,
                }
            end
        end
        table.sort(abilities, function(a, b)
            return (a.slot or 99) < (b.slot or 99)
        end)
    end

    return abilities
end

--------------------------------------------------------------------------------
-- Full Battlefield Scan & Diff Event Dispatch
--------------------------------------------------------------------------------

--- Scans the current battlefield state, updates cached snapshot, and dispatches diff events.
--- @return table snapshot
function StateScanner:scan()
    local now = self._clock()
    local workspace = self._env.GetService("Workspace")
    local replicatedStorage = self._env.GetService("ReplicatedStorage")
    local localPlayer, localName, localUserId = getLocalPlayerInfo(self._env)
    local hudNames = self._constants.Paths.HudGuiNames
    local mapAnchor = self:getMapAnchor()
    local anchorY = mapAnchor.position.y or 0

    local bossHpThreshold = self._constants.BossConfig.defaultBossHpThreshold
    if self._config then
        local cfgThresh = self._config:get("scanner.bossHpThreshold")
        if type(cfgThresh) == "number" and cfgThresh > 0 then
            bossHpThreshold = cfgThresh
        end
    end

    local matchInfo = safeFindFirstChild(replicatedStorage, "MatchInfo")
        or safeFindFirstChild(replicatedStorage, "GameState")
        or safeFindFirstChild(workspace, "MatchInfo")

    local rawWave = readField(matchInfo, { "Wave", "CurrentWave" }, nil)
        or readHudValue(localPlayer, hudNames, { "WaveLabel", "WaveText", "Wave" })
    local wave, maxWaveFromText = StateScanner.parseFractionText(rawWave)
    wave = wave or 0
    local maxWave = StateScanner.parseNumberText(readField(matchInfo, { "MaxWave", "TotalWaves" }, nil))
        or maxWaveFromText
        or 0

    local rawCash = readField(localPlayer, { "Cash", "Money" }, nil)
        or readField(matchInfo, { "Cash", "Money" }, nil)
        or readHudValue(localPlayer, hudNames, { "CashLabel", "MoneyLabel", "Cash" })
    local cash = StateScanner.parseNumberText(rawCash) or 0

    local rawCredits = readField(localPlayer, { "Credits", "Gems" }, nil)
        or readHudValue(localPlayer, hudNames, { "CreditsLabel", "Credits" })
    local credits = StateScanner.parseNumberText(rawCredits) or 0

    local rawBaseHp = readField(matchInfo, { "BaseHP", "BaseHealth", "Health" }, nil)
        or readHudValue(localPlayer, hudNames, { "BaseHealthLabel", "BaseHPLabel", "BaseHP" })
    local baseHp, maxBaseHpFromText = StateScanner.parseFractionText(rawBaseHp)
    baseHp = baseHp or 0
    local maxBaseHp = StateScanner.parseNumberText(readField(matchInfo, { "MaxBaseHP", "MaxBaseHealth" }, nil))
        or maxBaseHpFromText
        or baseHp

    local maxTowers = StateScanner.parseNumberText(readField(matchInfo, { "MaxTowers", "TowerLimit" }, nil)) or 20
    local gameSpeed = StateScanner.parseNumberText(readField(matchInfo, { "GameSpeed", "Speed" }, nil)) or 1
    local isPaused = readField(matchInfo, { "IsPaused", "Paused" }, false) == true

    local rawResult = readField(matchInfo, { "MatchResult", "Result", "Status" }, nil)
        or readHudValue(localPlayer, hudNames, { "ResultLabel", "MatchResult" })
    local matchResult = "ongoing"
    if type(rawResult) == "string" then
        local lr = string.lower(rawResult)
        if lr:find("victory", 1, true) or lr:find("win", 1, true) then
            matchResult = "victory"
        elseif lr:find("defeat", 1, true) or lr:find("lose", 1, true) or lr:find("game over", 1, true) then
            matchResult = "defeat"
        end
    end

    if self._lastWave == nil then
        self._waveStartTime = now
    elseif wave ~= self._lastWave then
        self._waveStartTime = now
    end
    local waveElapsed = now - (self._waveStartTime or now)
    if waveElapsed < 0 then
        waveElapsed = 0
    end

    -- Friendly Towers
    local towers = {}
    local towerContainer = findFirstContainer(workspace, self._constants.Paths.TowerContainers)
    if towerContainer then
        local children = safeGetChildren(towerContainer)
        for i = 1, #children do
            local inst = children[i]
            local tName = tostring(safeGetProperty(inst, "Name") or "UnknownTower")
            local catalogUnit = self._constants.matchUnit(tName)
            local ownerRaw = readField(inst, { "Owner", "OwnerName", "Player" }, nil)
            local ownerStr = nil
            if type(ownerRaw) == "table" or type(ownerRaw) == "userdata" then
                ownerStr = tostring(safeGetProperty(ownerRaw, "Name") or "")
            elseif ownerRaw ~= nil then
                ownerStr = tostring(ownerRaw)
            end

            local isOwned = false
            if ownerStr == nil or ownerStr == "" then
                isOwned = (localName == nil)
            elseif localName and ownerStr == localName then
                isOwned = true
            elseif localUserId and ownerStr == tostring(localUserId) then
                isOwned = true
            end

            local ctrlAttr = readField(inst, { "IsControllable", "Controllable" }, nil)
            local isControllable = false
            if ctrlAttr ~= nil then
                isControllable = (ctrlAttr == true)
            elseif catalogUnit then
                isControllable = (catalogUnit.isControllable == true)
            end

            local isControlled = readField(inst, { "IsControlled", "Controlled", "InControl" }, false) == true
            local isStunned = readField(inst, { "IsStunned", "Stunned", "Disabled" }, false) == true

            local rawPriority = readField(inst, { "TargetPriority", "TargetMode", "Targeting" }, "First")
            local targetPriority = self._constants.normalizeTargetPriority(tostring(rawPriority)) or "First"

            local entry = {
                id = getInstanceId(inst, "Tower", i),
                name = tName,
                owner = ownerStr,
                isOwnedByLocal = isOwned,
                position = getInstancePosition(inst),
                level = StateScanner.parseNumberText(readField(inst, { "Level", "UpgradeLevel" }, 1)) or 1,
                maxLevel = StateScanner.parseNumberText(readField(inst, { "MaxLevel" }, 5)) or 5,
                upgradeCost = StateScanner.parseNumberText(readField(inst, { "UpgradeCost", "NextCost" }, 0)) or 0,
                sellValue = StateScanner.parseNumberText(readField(inst, { "SellValue", "SellPrice" }, 0)) or 0,
                targetPriority = targetPriority,
                isControllable = isControllable,
                isControlled = isControlled,
                isStunned = isStunned,
                chainGroup = readField(inst, { "ChainGroup" }, catalogUnit and catalogUnit.chainGroup or nil),
                role = readField(inst, { "Role" }, catalogUnit and catalogUnit.role or "dps"),
                abilities = extractAbilities(inst, catalogUnit),
                instance = inst,
            }
            towers[#towers + 1] = entry
        end
    end

    -- Enemies & Active Bosses
    local enemies = {}
    local activeBosses = {}
    local enemyContainer = findFirstContainer(workspace, self._constants.Paths.EnemyContainers)
    if enemyContainer then
        local children = safeGetChildren(enemyContainer)
        for i = 1, #children do
            local inst = children[i]
            local eName = tostring(safeGetProperty(inst, "Name") or "UnknownEnemy")
            local pos = getInstancePosition(inst)

            local humanoid = safeFindFirstChild(inst, "Humanoid")
            local hp = StateScanner.parseNumberText(readField(inst, { "HP", "Health" }, nil))
                or (humanoid and StateScanner.parseNumberText(safeGetProperty(humanoid, "Health")))
                or 0
            local maxHp = StateScanner.parseNumberText(readField(inst, { "MaxHP", "MaxHealth" }, nil))
                or (humanoid and StateScanner.parseNumberText(safeGetProperty(humanoid, "MaxHealth")))
                or hp
            local shield = StateScanner.parseNumberText(readField(inst, { "Shield", "Armor" }, 0)) or 0
            local speed = StateScanner.parseNumberText(readField(inst, { "Speed", "WalkSpeed" }, nil))
                or (humanoid and StateScanner.parseNumberText(safeGetProperty(humanoid, "WalkSpeed")))
                or 0
            local pathProgress = StateScanner.parseNumberText(readField(inst, { "PathProgress", "Progress", "Waypoint" }, 0)) or 0
            local distToBase = StateScanner.parseNumberText(readField(inst, { "DistanceToBase", "DistToBase" }, 0)) or 0

            local bossMeta = self._constants.matchBoss(eName)
            local bossAttr = readField(inst, { "IsBoss", "Boss" }, nil)
            local isBoss = false
            if bossAttr ~= nil then
                isBoss = (bossAttr == true)
            elseif bossMeta ~= nil then
                isBoss = true
            elseif maxHp >= bossHpThreshold then
                isBoss = true
            elseif self._constants.hasBossKeyword(eName) then
                isBoss = true
            end

            local flyAttr = readField(inst, { "IsFlying", "Flying" }, nil)
            local isFlying = false
            if flyAttr ~= nil then
                isFlying = (flyAttr == true)
            elseif bossMeta and bossMeta.isFlying then
                isFlying = true
            elseif (pos.y - anchorY) >= self._constants.BossConfig.flyingAltitudeThreshold then
                isFlying = true
            end

            local enemyEntry = {
                id = getInstanceId(inst, "Enemy", i),
                name = eName,
                position = pos,
                hp = hp,
                maxHp = maxHp,
                shield = shield,
                isBoss = isBoss,
                isFlying = isFlying,
                speed = speed,
                pathProgress = pathProgress,
                distanceToBase = distToBase,
                instance = inst,
            }
            enemies[#enemies + 1] = enemyEntry
            if isBoss and hp > 0 then
                activeBosses[#activeBosses + 1] = enemyEntry
            end
        end
    end

    local inMatch = (wave > 0) or (towerContainer ~= nil) or (enemyContainer ~= nil) or (matchInfo ~= nil)

    local snapshot = {
        timestamp = now,
        inMatch = inMatch,
        wave = wave,
        maxWave = maxWave,
        waveElapsed = waveElapsed,
        cash = cash,
        credits = credits,
        baseHp = baseHp,
        maxBaseHp = maxBaseHp,
        towerCount = #towers,
        maxTowers = maxTowers,
        gameSpeed = gameSpeed,
        isPaused = isPaused,
        matchResult = matchResult,
        towers = towers,
        enemies = enemies,
        activeBosses = activeBosses,
    }

    self._lastSnapshot = snapshot
    self:_dispatchDiffEvents(snapshot)
    return snapshot
end

function StateScanner:_dispatchDiffEvents(snapshot)
    local bus = self._eventBus

    if self._lastWave ~= nil and snapshot.wave ~= self._lastWave then
        local oldWave = self._lastWave
        self._lastWave = snapshot.wave
        if bus then
            bus:emit("game:wave_changed", {
                oldWave = oldWave,
                newWave = snapshot.wave,
                timestamp = snapshot.timestamp,
            })
        end
    elseif self._lastWave == nil then
        self._lastWave = snapshot.wave
    end

    local currentBossMap = {}
    for i = 1, #snapshot.activeBosses do
        local boss = snapshot.activeBosses[i]
        currentBossMap[boss.id] = boss
        if not self._knownBosses[boss.id] then
            self._knownBosses[boss.id] = boss.name
            if bus then
                bus:emit("game:boss_spawned", {
                    boss = boss,
                    wave = snapshot.wave,
                })
            end
        end
    end
    for bossId, bossName in pairs(self._knownBosses) do
        if not currentBossMap[bossId] then
            self._knownBosses[bossId] = nil
            if bus then
                bus:emit("game:boss_defeated", {
                    bossId = bossId,
                    name = bossName,
                    wave = snapshot.wave,
                })
            end
        end
    end

    local currentControlled = nil
    local currentStunned = {}
    for i = 1, #snapshot.towers do
        local t = snapshot.towers[i]
        if t.isControlled and currentControlled == nil then
            currentControlled = t
        end
        if t.isStunned then
            currentStunned[t.id] = true
            if not self._knownStunned[t.id] then
                if bus then
                    bus:emit("game:tower_stunned", { tower = t })
                end
            end
        end
    end
    self._knownStunned = currentStunned

    local currentCtrlId = currentControlled and currentControlled.id or nil
    if currentCtrlId ~= self._lastControlledId then
        local prevId = self._lastControlledId
        self._lastControlledId = currentCtrlId
        if bus then
            bus:emit("game:control_changed", {
                previousId = prevId,
                currentTower = currentControlled,
            })
        end
    end

    if snapshot.matchResult ~= "ongoing" and self._lastMatchResult == "ongoing" then
        self._lastMatchResult = snapshot.matchResult
        if bus then
            bus:emit("game:match_ended", {
                result = snapshot.matchResult,
                wave = snapshot.wave,
            })
        end
    elseif snapshot.matchResult == "ongoing" then
        self._lastMatchResult = "ongoing"
    end
end

--- Returns the latest cached snapshot (running an initial scan if needed).
--- @return table
function StateScanner:getSnapshot()
    if not self._lastSnapshot then
        return self:scan()
    end
    return self._lastSnapshot
end

--------------------------------------------------------------------------------
-- Tactical & Spatial Query APIs
--------------------------------------------------------------------------------

function StateScanner:getMyTowers(filterFn)
    local snap = self:getSnapshot()
    local result = {}
    for i = 1, #snap.towers do
        local t = snap.towers[i]
        if t.isOwnedByLocal then
            if filterFn == nil or filterFn(t) then
                result[#result + 1] = t
            end
        end
    end
    return result
end

function StateScanner:getControllableTowers()
    return self:getMyTowers(function(t)
        return t.isControllable == true
    end)
end

function StateScanner:getControlledTower()
    local snap = self:getSnapshot()
    for i = 1, #snap.towers do
        local t = snap.towers[i]
        if t.isControlled then
            return t
        end
    end
    return nil
end

--- Finds living enemies within spherical range and optional forward attack cone.
--- @param originPos table|userdata { x, y, z } or Vector3
--- @param range number
--- @param forwardDir table|userdata|nil Optional forward vector
--- @param coneAngleDeg number|nil Full cone angle in degrees (e.g., 15 or 35)
--- @return table matchingEnemies
function StateScanner:getEnemiesInRange(originPos, range, forwardDir, coneAngleDeg)
    local origin = extractVec3(originPos)
    if not origin or type(range) ~= "number" or range < 0 then
        return {}
    end

    local useCone = false
    local fx, fy, fz = 0, 0, 0
    local cosHalfAngle = -1
    if forwardDir ~= nil and type(coneAngleDeg) == "number" and coneAngleDeg < 360 then
        local fv = extractVec3(forwardDir)
        if fv then
            local flen = math.sqrt(fv.x * fv.x + fv.y * fv.y + fv.z * fv.z)
            if flen > 1e-6 then
                fx = fv.x / flen
                fy = fv.y / flen
                fz = fv.z / flen
                cosHalfAngle = math.cos(math.rad(coneAngleDeg * 0.5))
                useCone = true
            end
        end
    end

    local snap = self:getSnapshot()
    local rangeSq = range * range
    local results = {}

    for i = 1, #snap.enemies do
        local enemy = snap.enemies[i]
        if enemy.hp == nil or enemy.hp > 0 then
            local ep = extractVec3(enemy.position)
            if ep then
                local dx = ep.x - origin.x
                local dy = ep.y - origin.y
                local dz = ep.z - origin.z
                local distSq = dx * dx + dy * dy + dz * dz
                if distSq <= rangeSq + 1e-6 then
                    local inCone = true
                    if useCone and distSq > 1e-9 then
                        local dist = math.sqrt(distSq)
                        local dot = (dx * fx + dy * fy + dz * fz) / dist
                        if dot < cosHalfAngle - 1e-6 then
                            inCone = false
                        end
                    end
                    if inCone then
                        results[#results + 1] = enemy
                    end
                end
            end
        end
    end

    return results
end

return StateScanner
