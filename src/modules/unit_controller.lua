--- Controllable unit auto-combat AI: lifecycle piloting, smart targeting,
--- leash positioning, narrow-cone aim gating, priority combos & seamless yield.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Constants = Import("game/constants")

local UnitController = {}
UnitController.__index = UnitController

--------------------------------------------------------------------------------
-- Vector & Geometry Helpers
--------------------------------------------------------------------------------

local function vec3(v)
    if type(v) == "table" or type(v) == "userdata" then
        local ok, x, y, z = pcall(function()
            return v.x or v.X or 0, v.y or v.Y or 0, v.z or v.Z or 0
        end)
        if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
            return { x = x, y = y, z = z }
        end
    end
    return { x = 0, y = 0, z = 0 }
end

local function subVec(a, b)
    return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

local function vecLen(v)
    return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

local function normalizeVec(v)
    local len = vecLen(v)
    if len <= 1e-9 then
        return { x = 0, y = 0, z = 0 }, 0
    end
    return { x = v.x / len, y = v.y / len, z = v.z / len }, len
end

local function distance3D(a, b)
    local va = vec3(a)
    local vb = vec3(b)
    return vecLen(subVec(va, vb))
end

local function angleBetweenDeg(u, v)
    local nu, lu = normalizeVec(vec3(u))
    local nv, lv = normalizeVec(vec3(v))
    if lu <= 1e-9 or lv <= 1e-9 then
        return 0
    end
    local dot = nu.x * nv.x + nu.y * nv.y + nu.z * nv.z
    if dot > 1 then
        dot = 1
    elseif dot < -1 then
        dot = -1
    end
    return math.deg(math.acos(dot))
end

local function readInstanceFacing(inst)
    if inst == nil then
        return nil
    end
    local okAttr, attr = pcall(function()
        if type(inst.GetAttribute) == "function" then
            return inst:GetAttribute("Facing") or inst:GetAttribute("LookVector")
        end
        return nil
    end)
    if okAttr and attr ~= nil then
        local nv, len = normalizeVec(vec3(attr))
        if len > 1e-6 then
            return nv
        end
    end
    local okCf, look = pcall(function()
        if inst.CFrame and inst.CFrame.LookVector then
            return inst.CFrame.LookVector
        end
        if inst.PrimaryPart and inst.PrimaryPart.CFrame and inst.PrimaryPart.CFrame.LookVector then
            return inst.PrimaryPart.CFrame.LookVector
        end
        return nil
    end)
    if okCf and look ~= nil then
        local nv, len = normalizeVec(vec3(look))
        if len > 1e-6 then
            return nv
        end
    end
    return nil
end

local function getLivingEnemies(snap)
    local out = {}
    if not snap or type(snap.enemies) ~= "table" then
        return out
    end
    for i = 1, #snap.enemies do
        local e = snap.enemies[i]
        if e and (e.hp == nil or e.hp > 0) then
            out[#out + 1] = e
        end
    end
    return out
end

local function getLivingBosses(snap)
    local out = {}
    if not snap then
        return out
    end
    if type(snap.activeBosses) == "table" and #snap.activeBosses > 0 then
        for i = 1, #snap.activeBosses do
            local b = snap.activeBosses[i]
            if b and (b.hp == nil or b.hp > 0) then
                out[#out + 1] = b
            end
        end
        return out
    end
    if type(snap.enemies) == "table" then
        for i = 1, #snap.enemies do
            local e = snap.enemies[i]
            if e and e.isBoss and (e.hp == nil or e.hp > 0) then
                out[#out + 1] = e
            end
        end
    end
    return out
end

local function buildSkillList(constants, tower)
    local catalogUnit = constants and constants.matchUnit and constants.matchUnit(tower.name) or nil
    local byLower = {}
    local list = {}

    if catalogUnit and type(catalogUnit.skills) == "table" then
        for skillName, meta in pairs(catalogUnit.skills) do
            local entry = {
                name = skillName,
                slot = meta.slot or 1,
                range = meta.range or 999,
                cooldown = meta.cooldown or 0,
                coneAngleDeg = meta.coneAngleDeg or 360,
                priority = meta.priority or (meta.cooldown or 0),
                isUltimate = meta.isUltimate == true,
                ready = true,
                remaining = 0,
            }
            byLower[string.lower(skillName)] = entry
            list[#list + 1] = entry
        end
    end

    if type(tower.abilities) == "table" then
        for i = 1, #tower.abilities do
            local ab = tower.abilities[i]
            local lower = string.lower(tostring(ab.name or ("skill_" .. tostring(i))))
            local existing = byLower[lower]
            if existing then
                if type(ab.slot) == "number" then
                    existing.slot = ab.slot
                end
                if type(ab.range) == "number" and ab.range > 0 then
                    existing.range = ab.range
                end
                if type(ab.cooldown) == "number" and ab.cooldown > 0 then
                    existing.cooldown = ab.cooldown
                end
                if type(ab.coneAngleDeg) == "number" and ab.coneAngleDeg > 0 then
                    existing.coneAngleDeg = ab.coneAngleDeg
                end
                if type(ab.priority) == "number" then
                    existing.priority = ab.priority
                end
                if ab.isUltimate ~= nil then
                    existing.isUltimate = (ab.isUltimate == true)
                end
                existing.ready = (ab.ready ~= false)
                existing.remaining = tonumber(ab.remaining) or 0
            else
                local entry = {
                    name = tostring(ab.name or ("Skill" .. tostring(i))),
                    slot = tonumber(ab.slot) or i,
                    range = (type(ab.range) == "number" and ab.range > 0) and ab.range or 999,
                    cooldown = tonumber(ab.cooldown) or 0,
                    coneAngleDeg = (type(ab.coneAngleDeg) == "number" and ab.coneAngleDeg > 0) and ab.coneAngleDeg or 360,
                    priority = tonumber(ab.priority) or tonumber(ab.cooldown) or 0,
                    isUltimate = ab.isUltimate == true,
                    ready = (ab.ready ~= false),
                    remaining = tonumber(ab.remaining) or 0,
                }
                byLower[lower] = entry
                list[#list + 1] = entry
            end
        end
    end

    table.sort(list, function(a, b)
        if a.priority ~= b.priority then
            return a.priority > b.priority
        end
        if a.cooldown ~= b.cooldown then
            return a.cooldown > b.cooldown
        end
        return (a.slot or 99) < (b.slot or 99)
    end)

    return list
end

--------------------------------------------------------------------------------
-- Constructor & Configuration Helpers
--------------------------------------------------------------------------------

--- Creates a new UnitController instance.
--- @param deps table|nil { env, logger, eventBus, config, constants, scanner, bridge, clock }
--- @return table
function UnitController.new(deps)
    deps = deps or {}
    local self = setmetatable({
        _env = deps.env,
        _logger = deps.logger,
        _eventBus = deps.eventBus,
        _config = deps.config,
        _constants = deps.constants or Constants,
        _scanner = deps.scanner,
        _bridge = deps.bridge,
        _clock = deps.clock or os.clock,
        _isAutoPiloting = false,
        _pilotedTowerId = nil,
        _anchors = {},
        _facing = {},
        _lockedTargetId = nil,
        _skillCooldowns = {},
        _isSuspended = false,
        _suspendedUntil = 0,
        _wasAutoPilotingBeforeSuspend = false,
        _suspendedTowerId = nil,
        _running = false,
        _loopHandle = nil,
    }, UnitController)
    return self
end

function UnitController:_cfg(key, defaultVal)
    if self._config then
        return self._config:get("unitControl." .. key, defaultVal)
    end
    return defaultVal
end

function UnitController:isEnabled()
    return self:_cfg("enabled", false) == true
end

function UnitController:isAutoPiloting()
    return self._isAutoPiloting == true
end

function UnitController:isSuspended()
    if not self._isSuspended then
        return false
    end
    if self._suspendedUntil > 0 and self._clock() >= self._suspendedUntil then
        return false
    end
    return true
end

function UnitController:getAnchor(towerId)
    local a = self._anchors[towerId]
    if not a then
        return nil
    end
    return { x = a.x, y = a.y, z = a.z }
end

function UnitController:setAnchor(towerId, pos)
    local v = vec3(pos)
    self._anchors[towerId] = { x = v.x, y = v.y, z = v.z }
end

function UnitController:getFacing(towerId)
    local f = self._facing[towerId]
    if not f then
        return nil
    end
    return { x = f.x, y = f.y, z = f.z }
end

function UnitController:setFacing(towerId, dirVec)
    local nv, len = normalizeVec(vec3(dirVec))
    if len > 1e-6 then
        self._facing[towerId] = nv
    end
end

function UnitController:getLockedTargetId()
    return self._lockedTargetId
end

function UnitController:clearLockedTarget()
    self._lockedTargetId = nil
end

function UnitController:_ensureAnchorAndFacing(tower)
    if not tower or not tower.id then
        return
    end
    if not self._anchors[tower.id] then
        local p = vec3(tower.position)
        self._anchors[tower.id] = { x = p.x, y = p.y, z = p.z }
    end
    if not self._facing[tower.id] then
        local instFace = readInstanceFacing(tower.instance)
        self._facing[tower.id] = instFace or { x = 0, y = 0, z = -1 }
    end
end

function UnitController:_selectControllableTower(preferredId)
    if not self._scanner then
        return nil
    end
    local candidates = self._scanner:getControllableTowers()
    if #candidates == 0 then
        return nil
    end
    if preferredId and preferredId ~= "" then
        for i = 1, #candidates do
            if candidates[i].id == preferredId then
                return candidates[i]
            end
        end
    end
    local prefName = self:_cfg("preferredUnit", "")
    if type(prefName) == "string" and prefName ~= "" then
        local lowerPref = string.lower(prefName)
        for i = 1, #candidates do
            local lowerName = string.lower(tostring(candidates[i].name or ""))
            if lowerName == lowerPref or lowerName:find(lowerPref, 1, true) then
                return candidates[i]
            end
        end
    end
    return candidates[1]
end

--------------------------------------------------------------------------------
-- Seamless Yield / Suspend API (Macro & Manual Operation Cooperation)
--------------------------------------------------------------------------------

--- Safely suspends unit control (exiting pilot state if active) for durationSec.
--- Pass durationSec = 0 or nil to suspend until resumeControl() is called.
--- @param durationSec number|nil
--- @return boolean
function UnitController:suspendControl(durationSec)
    local now = self._clock()
    local dur = tonumber(durationSec) or 0
    self._isSuspended = true
    self._suspendedUntil = (dur > 0) and (now + dur) or 0

    local controlled = self._scanner and self._scanner:getControlledTower() or nil
    local activeId = (controlled and controlled.id) or self._pilotedTowerId

    if self._isAutoPiloting or controlled ~= nil then
        self._wasAutoPilotingBeforeSuspend = self._isAutoPiloting or (controlled ~= nil)
        self._suspendedTowerId = activeId
        if self._bridge then
            self._bridge:exitUnitControl(controlled or activeId, { bypassThrottle = true })
        end
        self._isAutoPiloting = false
        self._pilotedTowerId = nil
        if self._eventBus then
            self._eventBus:emit("controller:pilot_changed", {
                action = "suspended",
                towerId = activeId,
                durationSec = dur,
                timestamp = now,
            })
        end
    end

    return true
end

--- Resumes control after suspension if battlefield conditions warrant re-entry.
--- @return boolean resumedIntoControl
function UnitController:resumeControl()
    local shouldRestore = self._wasAutoPilotingBeforeSuspend
    local prevTowerId = self._suspendedTowerId

    self._isSuspended = false
    self._suspendedUntil = 0
    self._wasAutoPilotingBeforeSuspend = false
    self._suspendedTowerId = nil

    if not shouldRestore or not self._scanner or not self._bridge then
        return false
    end

    local snap = self._scanner:getSnapshot()
    if not snap or snap.matchResult ~= "ongoing" then
        return false
    end

    local pilotMode = self:_cfg("pilotMode", "boss_only")
    local livingEnemies = getLivingEnemies(snap)
    local livingBosses = getLivingBosses(snap)

    local wantEnter = false
    if pilotMode == "boss_only" then
        wantEnter = (#livingBosses > 0)
    elseif pilotMode == "auto" then
        wantEnter = (#livingEnemies > 0) or (self:_cfg("exitWhenNoEnemies", false) ~= true)
    end

    if not wantEnter then
        return false
    end

    local tower = self:_selectControllableTower(prevTowerId)
    if not tower then
        return false
    end

    local ok = self._bridge:enterUnitControl(tower, { bypassThrottle = true })
    if ok then
        self._isAutoPiloting = true
        self._pilotedTowerId = tower.id
        self:_ensureAnchorAndFacing(tower)
        if self._eventBus then
            self._eventBus:emit("controller:pilot_changed", {
                action = "resumed",
                towerId = tower.id,
                towerName = tower.name,
                timestamp = self._clock(),
            })
        end
        return true
    end
    return false
end

--- Executes fn() with unit control safely exited, then smoothly restores control.
--- @param fn function
--- @return boolean, any, any, any
function UnitController:withControlSuspended(fn)
    if type(fn) ~= "function" then
        return false, "fn must be a function"
    end
    self:suspendControl(0)
    local ok, r1, r2, r3 = pcall(fn)
    self:resumeControl()
    return ok, r1, r2, r3
end

--------------------------------------------------------------------------------
-- Multi-Strategy Target Acquisition & Stickiness
--------------------------------------------------------------------------------

local function enemyEffectiveHp(e)
    return (tonumber(e.hp) or 0) + (tonumber(e.shield) or 0)
end

local function isBetterTarget(mode, a, b, towerPos, clusterInfo)
    if mode == "boss_first" then
        if (a.isBoss == true) ~= (b.isBoss == true) then
            return a.isBoss == true
        end
        if (a.isFlying == true) ~= (b.isFlying == true) then
            return a.isFlying == true
        end
        if (a.pathProgress or 0) ~= (b.pathProgress or 0) then
            return (a.pathProgress or 0) > (b.pathProgress or 0)
        end
        return enemyEffectiveHp(a) > enemyEffectiveHp(b)
    elseif mode == "flying_first" then
        if (a.isFlying == true) ~= (b.isFlying == true) then
            return a.isFlying == true
        end
        if (a.isBoss == true) ~= (b.isBoss == true) then
            return a.isBoss == true
        end
        return (a.pathProgress or 0) > (b.pathProgress or 0)
    elseif mode == "strongest" then
        local ha = enemyEffectiveHp(a)
        local hb = enemyEffectiveHp(b)
        if ha ~= hb then
            return ha > hb
        end
        if (a.isBoss == true) ~= (b.isBoss == true) then
            return a.isBoss == true
        end
        return (a.pathProgress or 0) > (b.pathProgress or 0)
    elseif mode == "closest_to_base" or mode == "first" then
        local pa = tonumber(a.pathProgress) or 0
        local pb = tonumber(b.pathProgress) or 0
        if pa ~= pb then
            return pa > pb
        end
        local da = tonumber(a.distanceToBase) or math.huge
        local db = tonumber(b.distanceToBase) or math.huge
        if da ~= db then
            return da < db
        end
        return enemyEffectiveHp(a) > enemyEffectiveHp(b)
    elseif mode == "nearest" or mode == "closest" then
        local da = distance3D(towerPos, a.position)
        local db = distance3D(towerPos, b.position)
        if da ~= db then
            return da < db
        end
        return (a.pathProgress or 0) > (b.pathProgress or 0)
    elseif mode == "cluster_aoe" then
        local ca = clusterInfo[a.id] or { count = 1, totalHp = 0 }
        local cb = clusterInfo[b.id] or { count = 1, totalHp = 0 }
        if ca.count ~= cb.count then
            return ca.count > cb.count
        end
        if (a.isBoss == true) ~= (b.isBoss == true) then
            return a.isBoss == true
        end
        if ca.totalHp ~= cb.totalHp then
            return ca.totalHp > cb.totalHp
        end
        return (a.pathProgress or 0) > (b.pathProgress or 0)
    end

    -- Fallback: boss_first
    if (a.isBoss == true) ~= (b.isBoss == true) then
        return a.isBoss == true
    end
    return (a.pathProgress or 0) > (b.pathProgress or 0)
end

--- Selects the best target for a controllable tower according to targetMode and stickiness.
--- @param tower table
--- @param snap table
--- @param modeOverride string|nil
--- @return table|nil target, table|nil meta
function UnitController:acquireTarget(tower, snap, modeOverride)
    local living = getLivingEnemies(snap)
    if #living == 0 then
        self._lockedTargetId = nil
        return nil, nil
    end

    local mode = modeOverride or self:_cfg("targetMode", nil) or self:_cfg("targetPriority", "boss_first")
    mode = string.lower(tostring(mode))
    local maxDist = tonumber(self:_cfg("maxDistance", 120)) or 120
    local aoeRadius = tonumber(self:_cfg("aoeRadius", 120)) or 120
    local sticky = self:_cfg("stickinessEnabled", true) == true

    local towerPos = vec3(tower.position)

    -- Compute cluster counts when mode is cluster_aoe
    local clusterInfo = {}
    if mode == "cluster_aoe" then
        for i = 1, #living do
            local center = living[i]
            local count = 0
            local totalHp = 0
            for j = 1, #living do
                if distance3D(center.position, living[j].position) <= aoeRadius + 1e-6 then
                    count = count + 1
                    totalHp = totalHp + enemyEffectiveHp(living[j])
                end
            end
            clusterInfo[center.id] = { count = count, totalHp = totalHp }
        end
    end

    -- Check sticky target first
    if sticky and self._lockedTargetId ~= nil then
        local current = nil
        local hasHigherPriorityBoss = false
        for i = 1, #living do
            local e = living[i]
            if e.id == self._lockedTargetId then
                current = e
            end
            if e.isBoss then
                hasHigherPriorityBoss = true
            end
        end
        if current then
            local curDist = distance3D(towerPos, current.position)
            local withinRange = (maxDist <= 0) or (curDist <= maxDist * 1.25) or (current.isBoss == true)
            local bossOverride = (not current.isBoss) and hasHigherPriorityBoss and (mode == "boss_first")
            if withinRange and not bossOverride then
                return current, {
                    mode = mode,
                    sticky = true,
                    distance = curDist,
                    clusterCount = clusterInfo[current.id] and clusterInfo[current.id].count or nil,
                }
            end
        end
    end

    -- Select best target from living enemies
    local best = living[1]
    for i = 2, #living do
        if isBetterTarget(mode, living[i], best, towerPos, clusterInfo) then
            best = living[i]
        end
    end

    local dist = distance3D(towerPos, best.position)
    if best.id ~= self._lockedTargetId then
        self._lockedTargetId = best.id
        if self._eventBus then
            self._eventBus:emit("controller:target_locked", {
                towerId = tower.id,
                towerName = tower.name,
                targetId = best.id,
                targetName = best.name,
                mode = mode,
                isBoss = best.isBoss == true,
                isFlying = best.isFlying == true,
                distance = dist,
                clusterCount = clusterInfo[best.id] and clusterInfo[best.id].count or nil,
            })
        end
    end

    return best, {
        mode = mode,
        sticky = false,
        distance = dist,
        clusterCount = clusterInfo[best.id] and clusterInfo[best.id].count or nil,
    }
end

--------------------------------------------------------------------------------
-- Leash Positioning & Movement Vector Computation
--------------------------------------------------------------------------------

--- Computes the desired movement direction vector according to movementMode and leashRadius.
--- @param tower table
--- @param target table
--- @param desiredRange number|nil
--- @param modeOverride string|nil
--- @return table { x, y, z }
function UnitController:computeMoveDirection(tower, target, desiredRange, modeOverride)
    local mode = string.lower(tostring(modeOverride or self:_cfg("movementMode", "stationary")))
    if mode == "stationary" or not target then
        return { x = 0, y = 0, z = 0 }
    end

    self:_ensureAnchorAndFacing(tower)
    local pos = vec3(tower.position)
    local tPos = vec3(target.position)
    local anchor = self._anchors[tower.id] or pos
    local leashRadius = tonumber(self:_cfg("leashRadius", 80)) or 80
    local keepMinDist = tonumber(self:_cfg("keepMinDistance", 35)) or 35

    local toAnchor = subVec(anchor, pos)
    local distFromAnchor = vecLen({ x = toAnchor.x, y = 0, z = toAnchor.z })

    local toTarget = subVec(tPos, pos)
    local flatToTarget = { x = toTarget.x, y = 0, z = toTarget.z }
    local distToTarget = vecLen(flatToTarget)

    if mode == "leash_chase" then
        if leashRadius > 0 and distFromAnchor > leashRadius + 1e-4 then
            local backDir = normalizeVec({ x = toAnchor.x, y = 0, z = toAnchor.z })
            return backDir
        end
        local engageRange = desiredRange or 35
        if distToTarget > engageRange then
            local dir = normalizeVec(flatToTarget)
            -- Check if stepping in dir would exceed leashRadius
            if leashRadius > 0 then
                local nextPos = { x = pos.x + dir.x, y = pos.y, z = pos.z + dir.z }
                local nextFromAnchor = vecLen({ x = nextPos.x - anchor.x, y = 0, z = nextPos.z - anchor.z })
                if nextFromAnchor > leashRadius + 1e-4 then
                    return { x = 0, y = 0, z = 0 }
                end
            end
            return dir
        end
        return { x = 0, y = 0, z = 0 }
    elseif mode == "kite" then
        if distToTarget < keepMinDist and distToTarget > 1e-6 then
            local awayDir = normalizeVec({ x = -flatToTarget.x, y = 0, z = -flatToTarget.z })
            if leashRadius > 0 then
                local nextPos = { x = pos.x + awayDir.x, y = pos.y, z = pos.z + awayDir.z }
                local nextFromAnchor = vecLen({ x = nextPos.x - anchor.x, y = 0, z = nextPos.z - anchor.z })
                if nextFromAnchor > leashRadius + 1e-4 then
                    return { x = 0, y = 0, z = 0 }
                end
            end
            return awayDir
        end
        return { x = 0, y = 0, z = 0 }
    end

    return { x = 0, y = 0, z = 0 }
end

--------------------------------------------------------------------------------
-- Non-Blocking Tick, Pilot Lifecycle & Cone-Gated Combo Rotation
--------------------------------------------------------------------------------

--- Runs one non-blocking AI control cycle.
--- @param force boolean|nil Bypass config enabled flag when true
--- @return table actionSummary
function UnitController:tick(force)
    if not force and not self:isEnabled() then
        return { action = "disabled" }
    end
    if not self._scanner or not self._bridge then
        return { action = "missing_deps" }
    end

    local now = self._clock()
    if self._isSuspended then
        if self._suspendedUntil > 0 and now >= self._suspendedUntil then
            self:resumeControl()
        else
            return { action = "suspended" }
        end
    end

    local snap = self._scanner:getSnapshot()
    if not snap then
        return { action = "no_snapshot" }
    end

    local pilotMode = string.lower(tostring(self:_cfg("pilotMode", "boss_only")))
    local livingEnemies = getLivingEnemies(snap)
    local livingBosses = getLivingBosses(snap)
    local controlled = self._scanner:getControlledTower()

    -- Step 1: Pilot entry/exit lifecycle management
    if snap.matchResult ~= "ongoing" then
        if self._isAutoPiloting or (controlled and controlled.id == self._pilotedTowerId) then
            self._bridge:exitUnitControl(controlled or self._pilotedTowerId, { bypassThrottle = true })
            local exitedId = (controlled and controlled.id) or self._pilotedTowerId
            self._isAutoPiloting = false
            self._pilotedTowerId = nil
            self._lockedTargetId = nil
            if self._eventBus then
                self._eventBus:emit("controller:pilot_changed", {
                    action = "exited",
                    reason = "match_ended",
                    towerId = exitedId,
                    timestamp = now,
                })
            end
            return { action = "exited", reason = "match_ended", towerId = exitedId }
        end
        return { action = "idle_match_ended" }
    end

    if pilotMode == "boss_only" then
        if #livingBosses > 0 then
            if not controlled then
                local tower = self:_selectControllableTower(self._pilotedTowerId)
                if not tower then
                    return { action = "no_controllable_tower" }
                end
                local okEnter = self._bridge:enterUnitControl(tower)
                if not okEnter then
                    return { action = "enter_failed", towerId = tower.id }
                end
                self._isAutoPiloting = true
                self._pilotedTowerId = tower.id
                self:_ensureAnchorAndFacing(tower)
                controlled = tower
                if self._eventBus then
                    self._eventBus:emit("controller:pilot_changed", {
                        action = "entered",
                        reason = "boss_present",
                        towerId = tower.id,
                        towerName = tower.name,
                        timestamp = now,
                    })
                end
            end
        else
            if self._isAutoPiloting then
                local exitTarget = controlled or self._pilotedTowerId
                local exitedId = (controlled and controlled.id) or self._pilotedTowerId
                self._bridge:exitUnitControl(exitTarget)
                self._isAutoPiloting = false
                self._pilotedTowerId = nil
                self._lockedTargetId = nil
                if self._eventBus then
                    self._eventBus:emit("controller:pilot_changed", {
                        action = "exited",
                        reason = "bosses_cleared",
                        towerId = exitedId,
                        timestamp = now,
                    })
                end
                return { action = "exited", reason = "bosses_cleared", towerId = exitedId }
            end
            return { action = "waiting_for_boss" }
        end
    elseif pilotMode == "auto" then
        if #livingEnemies > 0 then
            if not controlled then
                local tower = self:_selectControllableTower(self._pilotedTowerId)
                if not tower then
                    return { action = "no_controllable_tower" }
                end
                local okEnter = self._bridge:enterUnitControl(tower)
                if not okEnter then
                    return { action = "enter_failed", towerId = tower.id }
                end
                self._isAutoPiloting = true
                self._pilotedTowerId = tower.id
                self:_ensureAnchorAndFacing(tower)
                controlled = tower
                if self._eventBus then
                    self._eventBus:emit("controller:pilot_changed", {
                        action = "entered",
                        reason = "auto_combat",
                        towerId = tower.id,
                        towerName = tower.name,
                        timestamp = now,
                    })
                end
            end
        elseif self:_cfg("exitWhenNoEnemies", false) == true and self._isAutoPiloting then
            local exitTarget = controlled or self._pilotedTowerId
            local exitedId = (controlled and controlled.id) or self._pilotedTowerId
            self._bridge:exitUnitControl(exitTarget)
            self._isAutoPiloting = false
            self._pilotedTowerId = nil
            self._lockedTargetId = nil
            if self._eventBus then
                self._eventBus:emit("controller:pilot_changed", {
                    action = "exited",
                    reason = "no_enemies",
                    towerId = exitedId,
                    timestamp = now,
                })
            end
            return { action = "exited", reason = "no_enemies", towerId = exitedId }
        end
    elseif pilotMode == "manual_assist" then
        if not controlled then
            return { action = "manual_idle" }
        end
    end

    if not controlled then
        return { action = "not_controlled" }
    end

    -- Step 2: Stun pause guard
    if controlled.isStunned == true then
        return { action = "stunned_pause", towerId = controlled.id }
    end

    self:_ensureAnchorAndFacing(controlled)

    -- Step 3: Target acquisition
    local target = self:acquireTarget(controlled, snap)
    if not target then
        return { action = "no_target", towerId = controlled.id }
    end

    local towerPos = vec3(controlled.position)
    local targetPos = vec3(target.position)
    local aimDir, dist = normalizeVec(subVec(targetPos, towerPos))
    if dist <= 1e-6 then
        aimDir = self._facing[controlled.id] or { x = 0, y = 0, z = -1 }
    end

    local currentFacing = self._facing[controlled.id] or { x = 0, y = 0, z = -1 }
    local angleDeg = angleBetweenDeg(currentFacing, aimDir)

    -- Step 4: Skill priority selection with saveUltForBoss & narrow-cone gate
    local skills = buildSkillList(self._constants, controlled)
    local saveUlt = self:_cfg("saveUltForBoss", true) == true
    local ultThreshold = tonumber(self:_cfg("ultCooldownThreshold", 60)) or 60
    local hasBossTargetOrActive = (target.isBoss == true) or (#livingBosses > 0)

    local chosenSkill = nil
    local blockedByConeSkill = nil
    local minReadyRange = nil

    for i = 1, #skills do
        local sk = skills[i]
        local cdKey = tostring(controlled.id) .. ":" .. string.lower(sk.name)
        local localReadyAt = self._skillCooldowns[cdKey] or 0
        local isReady = (sk.ready ~= false) and ((sk.remaining or 0) <= 0) and (now >= localReadyAt)

        if isReady then
            local isUlt = (sk.isUltimate == true) or ((sk.cooldown or 0) >= ultThreshold)
            local skipForBossSave = saveUlt and isUlt and (not hasBossTargetOrActive)

            if not skipForBossSave then
                if minReadyRange == nil or (sk.range and sk.range < minReadyRange) then
                    minReadyRange = sk.range
                end

                local inRange = (dist <= (sk.range or math.huge) + 1e-6)
                if inRange then
                    local cone = sk.coneAngleDeg or 360
                    local inCone = (cone >= 360) or (angleDeg <= (cone * 0.5) + 1e-4)
                    if inCone then
                        chosenSkill = sk
                        break
                    elseif blockedByConeSkill == nil then
                        blockedByConeSkill = sk
                    end
                end
            end
        end
    end

    -- Step 5: Compute leash-safe movement vector
    local moveDir = self:computeMoveDirection(controlled, target, minReadyRange)

    -- Step 6: Drive unit (cast skill if cone-aligned, otherwise turn/move to align)
    if chosenSkill then
        local okDrive = self._bridge:driveControlledUnit(controlled, {
            aimDirection = aimDir,
            targetPosition = targetPos,
            moveDirection = moveDir,
            targetId = target.id,
            skillSlot = chosenSkill.slot,
            skillName = chosenSkill.name,
            bypassThrottle = true,
        })
        if okDrive then
            local cdKey = tostring(controlled.id) .. ":" .. string.lower(chosenSkill.name)
            if (chosenSkill.cooldown or 0) > 0 then
                self._skillCooldowns[cdKey] = now + chosenSkill.cooldown
            end
            self._facing[controlled.id] = aimDir
            local evt = {
                towerId = controlled.id,
                towerName = controlled.name,
                skillName = chosenSkill.name,
                skillSlot = chosenSkill.slot,
                targetId = target.id,
                targetName = target.name,
                angleDeg = angleDeg,
                distance = dist,
                timestamp = now,
            }
            if self._eventBus then
                self._eventBus:emit("controller:skill_used", evt)
            end
            return {
                action = "skill_used",
                towerId = controlled.id,
                targetId = target.id,
                skillName = chosenSkill.name,
                skillSlot = chosenSkill.slot,
                angleDeg = angleDeg,
                moveDirection = moveDir,
            }
        end
        return { action = "drive_failed", towerId = controlled.id, skillName = chosenSkill.name }
    end

    -- No skill passed cone/range/CD gate: send orientation & movement update
    local okAim = self._bridge:driveControlledUnit(controlled, {
        aimDirection = aimDir,
        targetPosition = targetPos,
        moveDirection = moveDir,
        targetId = target.id,
        bypassThrottle = true,
    })
    if okAim then
        self._facing[controlled.id] = aimDir
    end

    return {
        action = blockedByConeSkill and "aligning_cone" or "aiming",
        towerId = controlled.id,
        targetId = target.id,
        blockedSkill = blockedByConeSkill and blockedByConeSkill.name or nil,
        angleDeg = angleDeg,
        moveDirection = moveDir,
    }
end

function UnitController:start()
    if self._running then
        return
    end
    self._running = true
    if self._eventBus then
        local interval = self:_cfg("updateInterval", 0.2) or 0.2
        self._loopHandle = self._eventBus:startLoop(interval, function()
            if self._running and self:isEnabled() then
                self:tick()
            end
        end, "unit_controller_loop")
    end
end

function UnitController:stop()
    self._running = false
    if self._loopHandle and type(self._loopHandle.stop) == "function" then
        pcall(function()
            self._loopHandle:stop()
        end)
    end
    self._loopHandle = nil
end

function UnitController:destroy()
    self:stop()
    if self._isAutoPiloting and self._bridge then
        local controlled = self._scanner and self._scanner:getControlledTower() or nil
        pcall(function()
            self._bridge:exitUnitControl(controlled or self._pilotedTowerId, { bypassThrottle = true })
        end)
    end
    self._isAutoPiloting = false
    self._pilotedTowerId = nil
    self._lockedTargetId = nil
    self._isSuspended = false
    self._wasAutoPilotingBeforeSuspend = false
end

return UnitController
