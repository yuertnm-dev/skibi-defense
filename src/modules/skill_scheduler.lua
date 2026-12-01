--- Multi-dimensional active skill scheduler with chain-stagger anti-overlap.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Constants = Import("game/constants")

local SkillScheduler = {}
SkillScheduler.__index = SkillScheduler

--------------------------------------------------------------------------------
-- Internal Helpers
--------------------------------------------------------------------------------

local function deepCopy(val)
    if type(val) ~= "table" then
        return val
    end
    local out = {}
    for k, v in pairs(val) do
        out[deepCopy(k)] = deepCopy(v)
    end
    return out
end

local function trim(str)
    if type(str) ~= "string" then
        return ""
    end
    return str:match("^%s*(.-)%s*$")
end

local function distance3D(a, b)
    if not a or not b then
        return math.huge
    end
    local ax = a.x or a.X or 0
    local ay = a.y or a.Y or 0
    local az = a.z or a.Z or 0
    local bx = b.x or b.X or 0
    local by = b.y or b.Y or 0
    local bz = b.z or b.Z or 0
    local dx = ax - bx
    local dy = ay - by
    local dz = az - bz
    return math.sqrt(dx * dx + dy * dy + dz * dz)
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

local function bossMatchesNames(boss, bossNames)
    if type(bossNames) ~= "table" or #bossNames == 0 then
        return true
    end
    local lowerName = string.lower(tostring(boss.name or ""))
    for i = 1, #bossNames do
        local kw = string.lower(trim(tostring(bossNames[i] or "")))
        if kw ~= "" and lowerName:find(kw, 1, true) then
            return true
        end
    end
    return false
end

local function towerMatchesUnitName(constants, tower, unitName)
    if unitName == nil or unitName == "" or unitName == "*" then
        return true
    end
    local targetLower = string.lower(trim(tostring(unitName)))
    if targetLower == "" or targetLower == "*" then
        return true
    end
    local towerLower = string.lower(tostring(tower.name or ""))
    if towerLower == targetLower or towerLower:find(targetLower, 1, true) then
        return true
    end
    if constants and type(constants.matchUnit) == "function" then
        local catTower = constants.matchUnit(tower.name)
        local catRule = constants.matchUnit(unitName)
        if catTower and catRule and catTower.name == catRule.name then
            return true
        end
    end
    return false
end

local function resolveAbilityInfo(constants, tower, abilitySpec)
    local matchedInst = nil
    local matchedCat = nil
    local catalogUnit = constants and constants.matchUnit and constants.matchUnit(tower.name) or nil

    local isNum = (type(abilitySpec) == "number")
    local lowerSpec = (type(abilitySpec) == "string") and string.lower(trim(abilitySpec)) or nil

    if type(tower.abilities) == "table" then
        for i = 1, #tower.abilities do
            local ab = tower.abilities[i]
            if isNum and ab.slot == abilitySpec then
                matchedInst = ab
                break
            elseif lowerSpec and string.lower(tostring(ab.name or "")) == lowerSpec then
                matchedInst = ab
                break
            end
        end
        if not matchedInst and abilitySpec == nil and #tower.abilities > 0 then
            matchedInst = tower.abilities[1]
        end
    end

    if catalogUnit and type(catalogUnit.skills) == "table" then
        for skillName, meta in pairs(catalogUnit.skills) do
            if isNum and meta.slot == abilitySpec then
                matchedCat = { name = skillName, meta = meta }
                break
            elseif lowerSpec and string.lower(skillName) == lowerSpec then
                matchedCat = { name = skillName, meta = meta }
                break
            elseif matchedInst and string.lower(skillName) == string.lower(tostring(matchedInst.name or "")) then
                matchedCat = { name = skillName, meta = meta }
                break
            end
        end
    end

    local resolvedName = (matchedInst and matchedInst.name)
        or (matchedCat and matchedCat.name)
        or (type(abilitySpec) == "string" and abilitySpec)
        or (isNum and ("slot_" .. tostring(abilitySpec)))
        or "slot_1"

    local resolvedSlot = (matchedInst and matchedInst.slot)
        or (matchedCat and matchedCat.meta and matchedCat.meta.slot)
        or (isNum and abilitySpec)
        or 1

    local resolvedCooldown = (matchedInst and matchedInst.cooldown and matchedInst.cooldown > 0 and matchedInst.cooldown)
        or (matchedCat and matchedCat.meta and matchedCat.meta.cooldown)
        or 0

    local resolvedRange = (matchedInst and matchedInst.range and matchedInst.range > 0 and matchedInst.range)
        or (matchedCat and matchedCat.meta and matchedCat.meta.range)
        or 0

    local resolvedDuration = (matchedCat and matchedCat.meta and matchedCat.meta.duration) or nil

    local instReady = true
    if matchedInst then
        if matchedInst.ready == false or (type(matchedInst.remaining) == "number" and matchedInst.remaining > 0) then
            instReady = false
        end
    end

    local abilityArg = abilitySpec
    if abilityArg == nil then
        abilityArg = (matchedInst and matchedInst.name) or (matchedCat and matchedCat.name) or resolvedSlot
    end

    return {
        key = string.lower(tostring(resolvedName)),
        name = resolvedName,
        slot = resolvedSlot,
        arg = abilityArg,
        cooldown = resolvedCooldown,
        range = resolvedRange,
        duration = resolvedDuration,
        instReady = instReady,
        catalogUnit = catalogUnit,
    }
end

--------------------------------------------------------------------------------
-- Wave Expression Parser & Preset Templates
--------------------------------------------------------------------------------

--- Parses wave specifications into a lookup set { [waveNum] = true }.
--- Supports:
---   - array of numbers: { 15, 20, 25 }
---   - lookup set: { [15] = true, [20] = true }
---   - string expressions: "10, 15, 20-25, 30"
---   - single number: 15
--- @param spec any
--- @return table|nil
function SkillScheduler.parseWaveSpec(spec)
    if spec == nil then
        return nil
    end

    local waveSet = {}
    local count = 0

    if type(spec) == "number" then
        local n = math.floor(spec)
        if n > 0 then
            waveSet[n] = true
            count = 1
        end
    elseif type(spec) == "string" then
        local cleaned = spec:gsub(";", ",")
        for token in cleaned:gmatch("[^,]+") do
            local part = trim(token)
            if part ~= "" then
                local aStr, bStr = part:match("^(%d+)%s*%-%s*(%d+)$")
                if aStr and bStr then
                    local a = tonumber(aStr)
                    local b = tonumber(bStr)
                    if a and b then
                        if a > b then
                            a, b = b, a
                        end
                        for w = a, b do
                            if not waveSet[w] then
                                waveSet[w] = true
                                count = count + 1
                            end
                        end
                    end
                else
                    local single = tonumber(part)
                    if single then
                        local w = math.floor(single)
                        if w > 0 and not waveSet[w] then
                            waveSet[w] = true
                            count = count + 1
                        end
                    end
                end
            end
        end
    elseif type(spec) == "table" then
        for k, v in pairs(spec) do
            if type(v) == "number" then
                local w = math.floor(v)
                if w > 0 and not waveSet[w] then
                    waveSet[w] = true
                    count = count + 1
                end
            elseif type(k) == "number" and v == true then
                local w = math.floor(k)
                if w > 0 and not waveSet[w] then
                    waveSet[w] = true
                    count = count + 1
                end
            end
        end
    end

    if count == 0 then
        return nil
    end
    return waveSet
end

--- Returns built-in ready-to-use skill scheduling rule templates.
--- @return table
function SkillScheduler.getPresetTemplates()
    return deepCopy({
        {
            id = "preset_boss_in_range_burst",
            name = "Boss 进射程自动爆发",
            enabled = true,
            priority = 90,
            unitName = "*",
            ability = 1,
            conditionLogic = "AND",
            requireBoss = true,
            requireEnemyInRange = true,
            bossHpPercentMin = 15,
            bossHpPercentMax = 100,
        },
        {
            id = "preset_clockman_timestop_chain",
            name = "Ultimate Clockman 时停链无缝接力",
            enabled = true,
            priority = 100,
            unitName = "Ultimate Clockman",
            ability = "TimeStop",
            conditionLogic = "AND",
            requireBoss = true,
            chainGroup = "timestop",
            chainStagger = true,
            chainDurationSec = 10,
            chainBufferSec = 0.3,
        },
        {
            id = "preset_high_pressure_waves",
            name = "高压波次(20/25/30波延迟3s)自动开大",
            enabled = true,
            priority = 80,
            unitName = "*",
            ability = 1,
            conditionLogic = "AND",
            waves = "20, 25, 30",
            waveDelaySec = 3,
            oncePerWave = true,
        },
        {
            id = "preset_emergency_base_control",
            name = "基地危急/快漏怪紧急控制",
            enabled = true,
            priority = 110,
            unitName = "Clock Girl",
            ability = "TimeSlow",
            conditionLogic = "OR",
            emergencyBaseHpPercent = 30,
            minPathProgress = 0.85,
            chainGroup = "slow",
            chainStagger = true,
            chainDurationSec = 8,
            chainBufferSec = 0.3,
        },
    })
end

--------------------------------------------------------------------------------
-- Constructor & Rule Management
--------------------------------------------------------------------------------

--- Creates a new SkillScheduler instance.
--- @param deps table|nil { env, logger, eventBus, config, constants, scanner, bridge, clock }
--- @return table
function SkillScheduler.new(deps)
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
        _rules = {},
        _nextRuleSeq = 1,
        _cooldowns = {},
        _chainLocks = {},
        _ruleFiredWave = {},
        _running = false,
        _unsubs = {},
        _loopHandle = nil,
        _syncingConfig = false,
    }, SkillScheduler)

    self:syncFromConfig()
    return self
end

function SkillScheduler:_normalizeRule(rule)
    local copy = deepCopy(rule or {})
    if type(copy.id) ~= "string" or trim(copy.id) == "" then
        copy.id = "rule_" .. tostring(self._nextRuleSeq)
        self._nextRuleSeq = self._nextRuleSeq + 1
    end
    if copy.enabled == nil then
        copy.enabled = true
    else
        copy.enabled = (copy.enabled == true)
    end
    copy.priority = tonumber(copy.priority) or 0
    copy.unitName = (copy.unitName ~= nil and copy.unitName ~= "") and tostring(copy.unitName) or "*"
    if copy.ability == nil and copy.skill ~= nil then
        copy.ability = copy.skill
    end
    local logic = string.upper(tostring(copy.conditionLogic or "AND"))
    if logic ~= "OR" then
        logic = "AND"
    end
    copy.conditionLogic = logic
    return copy
end

function SkillScheduler:_syncToConfig()
    if not self._config or self._syncingConfig then
        return
    end
    self._syncingConfig = true
    pcall(function()
        self._config:set("skillScheduler.rules", deepCopy(self._rules))
    end)
    self._syncingConfig = false
end

function SkillScheduler:syncFromConfig()
    if not self._config then
        return
    end
    local cfgRules = self._config:get("skillScheduler.rules")
    if type(cfgRules) == "table" then
        self._rules = {}
        for i = 1, #cfgRules do
            if type(cfgRules[i]) == "table" then
                self._rules[#self._rules + 1] = self:_normalizeRule(cfgRules[i])
            end
        end
    end
end

function SkillScheduler:addRule(rule)
    if type(rule) ~= "table" then
        return nil, "Rule must be a table"
    end
    local norm = self:_normalizeRule(rule)
    local replaced = false
    for i = 1, #self._rules do
        if self._rules[i].id == norm.id then
            self._rules[i] = norm
            replaced = true
            break
        end
    end
    if not replaced then
        self._rules[#self._rules + 1] = norm
    end
    self:_syncToConfig()
    return deepCopy(norm), nil
end

function SkillScheduler:updateRule(id, patch)
    if type(id) ~= "string" or type(patch) ~= "table" then
        return false, "Invalid id or patch"
    end
    for i = 1, #self._rules do
        if self._rules[i].id == id then
            local merged = deepCopy(self._rules[i])
            for k, v in pairs(patch) do
                if k ~= "id" then
                    merged[k] = deepCopy(v)
                end
            end
            self._rules[i] = self:_normalizeRule(merged)
            self:_syncToConfig()
            return true, deepCopy(self._rules[i])
        end
    end
    return false, "Rule not found: " .. tostring(id)
end

function SkillScheduler:removeRule(id)
    for i = 1, #self._rules do
        if self._rules[i].id == id then
            table.remove(self._rules, i)
            self._ruleFiredWave[id] = nil
            self:_syncToConfig()
            return true
        end
    end
    return false
end

function SkillScheduler:setRuleEnabled(id, enabled)
    for i = 1, #self._rules do
        if self._rules[i].id == id then
            self._rules[i].enabled = (enabled == true)
            self:_syncToConfig()
            return true
        end
    end
    return false
end

function SkillScheduler:getRules()
    return deepCopy(self._rules)
end

function SkillScheduler:clearRules()
    self._rules = {}
    self._ruleFiredWave = {}
    self:_syncToConfig()
end

function SkillScheduler:getChainLock(group)
    local lock = self._chainLocks[group]
    if not lock then
        return nil
    end
    local now = self._clock()
    if now >= lock.untilTime then
        return nil
    end
    return deepCopy(lock)
end

function SkillScheduler:getCooldownRemaining(towerId, abilityKey)
    local key = tostring(towerId) .. ":" .. string.lower(tostring(abilityKey))
    local readyAt = self._cooldowns[key]
    if not readyAt then
        return 0
    end
    local rem = readyAt - self._clock()
    if rem < 0 then
        return 0
    end
    return rem
end

function SkillScheduler:resetRuntimeState()
    self._cooldowns = {}
    self._chainLocks = {}
    self._ruleFiredWave = {}
end

--------------------------------------------------------------------------------
-- Multi-Dimensional Condition Evaluator
--------------------------------------------------------------------------------

function SkillScheduler:_evaluateConditions(rule, snap, tower, abilityInfo)
    local wave = snap.wave or 0
    if rule.oncePerWave and self._ruleFiredWave[rule.id] == wave then
        return false, "oncePerWave_already_fired"
    end

    local results = {}
    local livingEnemies = getLivingEnemies(snap)
    local livingBosses = getLivingBosses(snap)

    -- Filter bosses by bossNames if specified
    local matchingBosses = livingBosses
    if type(rule.bossNames) == "table" and #rule.bossNames > 0 then
        matchingBosses = {}
        for i = 1, #livingBosses do
            if bossMatchesNames(livingBosses[i], rule.bossNames) then
                matchingBosses[#matchingBosses + 1] = livingBosses[i]
            end
        end
    end

    -- 1. Wave set / expression
    if rule.waves ~= nil then
        local waveSet = SkillScheduler.parseWaveSpec(rule.waves)
        results[#results + 1] = (waveSet ~= nil and waveSet[wave] == true)
    end

    -- 2. minWave / maxWave / everyNWaves
    if type(rule.minWave) == "number" then
        results[#results + 1] = (wave >= rule.minWave)
    end
    if type(rule.maxWave) == "number" then
        results[#results + 1] = (wave <= rule.maxWave)
    end
    if type(rule.everyNWaves) == "number" and rule.everyNWaves > 0 then
        results[#results + 1] = (wave > 0 and (wave % rule.everyNWaves == 0))
    end

    -- 3. waveDelaySec
    if type(rule.waveDelaySec) == "number" and rule.waveDelaySec > 0 then
        local elapsed = snap.waveElapsed or 0
        results[#results + 1] = (elapsed >= rule.waveDelaySec)
    end

    -- 4. Boss presence & bossNames
    if rule.requireBoss == true then
        results[#results + 1] = (#matchingBosses > 0)
    elseif type(rule.bossNames) == "table" and #rule.bossNames > 0 then
        results[#results + 1] = (#matchingBosses > 0)
    end

    -- 5. Boss HP percent range
    if type(rule.bossHpPercentMin) == "number" or type(rule.bossHpPercentMax) == "number" then
        local hpMin = rule.bossHpPercentMin or 0
        local hpMax = rule.bossHpPercentMax or 100
        local hpMatched = false
        for i = 1, #matchingBosses do
            local b = matchingBosses[i]
            local pct = 0
            if type(b.maxHp) == "number" and b.maxHp > 0 then
                pct = ((b.hp or 0) / b.maxHp) * 100
            end
            if pct >= hpMin - 1e-6 and pct <= hpMax + 1e-6 then
                hpMatched = true
                break
            end
        end
        results[#results + 1] = hpMatched
    end

    -- 6. Boss shield check
    if rule.requireBossShield == true then
        local shieldMatched = false
        for i = 1, #matchingBosses do
            if type(matchingBosses[i].shield) == "number" and matchingBosses[i].shield > 0 then
                shieldMatched = true
                break
            end
        end
        results[#results + 1] = shieldMatched
    end

    -- 7. Enemy / Boss in range check
    local rangeCheckRadius = nil
    if type(rule.rangeOverride) == "number" and rule.rangeOverride > 0 then
        rangeCheckRadius = rule.rangeOverride
    elseif abilityInfo and type(abilityInfo.range) == "number" and abilityInfo.range > 0 then
        rangeCheckRadius = abilityInfo.range
    end

    if rule.requireEnemyInRange == true then
        local effectiveRange = rangeCheckRadius or 999
        local foundInRange = false
        if rule.requireBoss == true or (type(rule.bossNames) == "table" and #rule.bossNames > 0) then
            for i = 1, #matchingBosses do
                if distance3D(tower.position, matchingBosses[i].position) <= effectiveRange + 1e-6 then
                    foundInRange = true
                    break
                end
            end
        else
            if self._scanner and type(self._scanner.getEnemiesInRange) == "function" then
                local inRange = self._scanner:getEnemiesInRange(tower.position, effectiveRange)
                foundInRange = (#inRange > 0)
            else
                for i = 1, #livingEnemies do
                    if distance3D(tower.position, livingEnemies[i].position) <= effectiveRange + 1e-6 then
                        foundInRange = true
                        break
                    end
                end
            end
        end
        results[#results + 1] = foundInRange
    end

    -- 8. Minimum enemy count (in range if rangeOverride/requireEnemyInRange specified, else field-wide)
    if type(rule.minEnemyCount) == "number" and rule.minEnemyCount > 0 then
        local count = 0
        if type(rule.rangeOverride) == "number" and rule.rangeOverride > 0 then
            for i = 1, #livingEnemies do
                if distance3D(tower.position, livingEnemies[i].position) <= rule.rangeOverride + 1e-6 then
                    count = count + 1
                end
            end
        elseif rule.requireEnemyInRange == true and rangeCheckRadius then
            for i = 1, #livingEnemies do
                if distance3D(tower.position, livingEnemies[i].position) <= rangeCheckRadius + 1e-6 then
                    count = count + 1
                end
            end
        else
            count = #livingEnemies
        end
        results[#results + 1] = (count >= rule.minEnemyCount)
    end

    -- 9. Emergency base HP percent
    if type(rule.emergencyBaseHpPercent) == "number" then
        local basePct = 100
        if type(snap.maxBaseHp) == "number" and snap.maxBaseHp > 0 then
            basePct = ((snap.baseHp or 0) / snap.maxBaseHp) * 100
        end
        results[#results + 1] = (basePct <= rule.emergencyBaseHpPercent + 1e-6)
    end

    -- 10. Minimum path progress (anti-leak emergency)
    if type(rule.minPathProgress) == "number" then
        local maxProg = 0
        for i = 1, #livingEnemies do
            local p = tonumber(livingEnemies[i].pathProgress) or 0
            if p > maxProg then
                maxProg = p
            end
        end
        results[#results + 1] = (maxProg >= rule.minPathProgress - 1e-6)
    end

    if #results == 0 then
        return true, "no_conditions"
    end

    if rule.conditionLogic == "OR" then
        for i = 1, #results do
            if results[i] == true then
                return true, "or_matched"
            end
        end
        return false, "or_none_matched"
    end

    for i = 1, #results do
        if results[i] ~= true then
            return false, "and_failed"
        end
    end
    return true, "and_matched"
end

--------------------------------------------------------------------------------
-- Non-Blocking Tick & Lifecycle
--------------------------------------------------------------------------------

function SkillScheduler:isEnabled()
    if self._config then
        return self._config:get("skillScheduler.enabled", false) == true
    end
    return true
end

--- Executes one non-blocking evaluation cycle across all enabled rules.
--- @param force boolean|nil Bypass config enabled flag when true
--- @return table { casts = {}, evaluated = number }
function SkillScheduler:tick(force)
    local result = {
        casts = {},
        evaluated = 0,
    }

    if not force and not self:isEnabled() then
        return result
    end
    if not self._scanner or not self._bridge then
        return result
    end

    local snap = self._scanner:getSnapshot()
    if not snap or snap.matchResult ~= "ongoing" then
        return result
    end

    local myTowers = self._scanner:getMyTowers()
    if #myTowers == 0 or #self._rules == 0 then
        return result
    end

    -- Sort rules by priority descending (stable tie-break by original index)
    local ordered = {}
    for i = 1, #self._rules do
        if self._rules[i].enabled then
            ordered[#ordered + 1] = { rule = self._rules[i], idx = i }
        end
    end
    table.sort(ordered, function(a, b)
        if a.rule.priority ~= b.rule.priority then
            return a.rule.priority > b.rule.priority
        end
        return a.idx < b.idx
    end)

    local now = self._clock()
    local defaultChainDur = self._config and self._config:get("skillScheduler.defaultChainDurationSec", 8) or 8
    local defaultChainBuf = self._config and self._config:get("skillScheduler.chainBufferSec", 0.3) or 0.3

    for rIdx = 1, #ordered do
        local rule = ordered[rIdx].rule
        result.evaluated = result.evaluated + 1

        local ruleCanContinue = true
        if rule.oncePerWave and self._ruleFiredWave[rule.id] == (snap.wave or 0) then
            ruleCanContinue = false
        end

        if ruleCanContinue then
            for tIdx = 1, #myTowers do
                local tower = myTowers[tIdx]
                local eligible = true

                if tower.isStunned == true then
                    eligible = false
                end
                if eligible and rule.towerId ~= nil and rule.towerId ~= "" and tower.id ~= rule.towerId then
                    eligible = false
                end
                if eligible and type(rule.minTowerLevel) == "number" and (tower.level or 1) < rule.minTowerLevel then
                    eligible = false
                end
                if eligible and not towerMatchesUnitName(self._constants, tower, rule.unitName) then
                    eligible = false
                end

                local abInfo = nil
                local cdKey = nil
                local chainGroup = nil
                local useChainStagger = false

                if eligible then
                    abInfo = resolveAbilityInfo(self._constants, tower, rule.ability)
                    if not abInfo.instReady then
                        eligible = false
                    end
                end

                if eligible then
                    cdKey = tostring(tower.id) .. ":" .. abInfo.key
                    local readyAt = self._cooldowns[cdKey]
                    if readyAt and now < readyAt then
                        eligible = false
                    end
                end

                if eligible then
                    chainGroup = rule.chainGroup or tower.chainGroup or (abInfo.catalogUnit and abInfo.catalogUnit.chainGroup)
                    useChainStagger = (chainGroup ~= nil and chainGroup ~= "" and rule.chainStagger ~= false)
                    if useChainStagger then
                        local lock = self._chainLocks[chainGroup]
                        if lock and now < lock.untilTime then
                            eligible = false
                        end
                    end
                end

                if eligible then
                    local condOk = self:_evaluateConditions(rule, snap, tower, abInfo)
                    if condOk then
                        local okCast, castData = self._bridge:useAbility(
                            tower,
                            abInfo.arg,
                            rule.extraTarget,
                            { bypassThrottle = rule.bypassThrottle == true }
                        )
                        if okCast then
                            local cdSec = tonumber(rule.cooldownSec) or abInfo.cooldown or 0
                            if cdSec > 0 then
                                self._cooldowns[cdKey] = now + cdSec
                            end

                            if useChainStagger then
                                local dur = tonumber(rule.chainDurationSec) or abInfo.duration or defaultChainDur
                                local buf = tonumber(rule.chainBufferSec)
                                if buf == nil then
                                    buf = defaultChainBuf
                                end
                                local lockDur = dur - buf
                                if lockDur < 0 then
                                    lockDur = 0
                                end
                                self._chainLocks[chainGroup] = {
                                    untilTime = now + lockDur,
                                    ownerTowerId = tower.id,
                                    ruleId = rule.id,
                                    startedAt = now,
                                }
                            end

                            if rule.oncePerWave then
                                self._ruleFiredWave[rule.id] = snap.wave or 0
                            end

                            local evt = {
                                ruleId = rule.id,
                                ruleName = rule.name or rule.id,
                                towerId = tower.id,
                                towerName = tower.name,
                                ability = abInfo.name,
                                slot = abInfo.slot,
                                chainGroup = chainGroup,
                                wave = snap.wave or 0,
                                timestamp = now,
                                channel = type(castData) == "table" and castData.channel or nil,
                            }
                            result.casts[#result.casts + 1] = evt

                            if self._eventBus then
                                self._eventBus:emit("scheduler:skill_cast", evt)
                            end
                            if self._logger then
                                self._logger:info(
                                    "SkillScheduler",
                                    "Cast %s on %s (%s) [rule=%s, wave=%d]",
                                    tostring(abInfo.name),
                                    tostring(tower.name),
                                    tostring(tower.id),
                                    tostring(rule.id),
                                    snap.wave or 0
                                )
                            end

                            if rule.oncePerWave or rule.maxCastsPerTick == 1 then
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    return result
end

--- Starts event-driven listeners and periodic managed tick loop.
function SkillScheduler:start()
    if self._running then
        return
    end
    self._running = true

    if self._eventBus then
        local unsubWave = self._eventBus:on("game:wave_changed", function()
            if self._running and self:isEnabled() then
                self:tick()
            end
        end)
        local unsubBoss = self._eventBus:on("game:boss_spawned", function()
            if self._running and self:isEnabled() then
                self:tick()
            end
        end)
        local unsubCfg = self._eventBus:on("config:changed", function(evt)
            if evt and evt.path == "skillScheduler.rules" and not self._syncingConfig then
                self:syncFromConfig()
            end
        end)
        self._unsubs[#self._unsubs + 1] = unsubWave
        self._unsubs[#self._unsubs + 1] = unsubBoss
        self._unsubs[#self._unsubs + 1] = unsubCfg

        local interval = self._config and self._config:get("skillScheduler.tickInterval", 0.25) or 0.25
        self._loopHandle = self._eventBus:startLoop(interval, function()
            if self._running and self:isEnabled() then
                self:tick()
            end
        end, "skill_scheduler_loop")
    end
end

--- Stops listeners and periodic tick loop.
function SkillScheduler:stop()
    self._running = false
    for i = 1, #self._unsubs do
        if type(self._unsubs[i]) == "function" then
            pcall(self._unsubs[i])
        end
    end
    self._unsubs = {}
    if self._loopHandle and type(self._loopHandle.stop) == "function" then
        pcall(function()
            self._loopHandle:stop()
        end)
    end
    self._loopHandle = nil
end

function SkillScheduler:destroy()
    self:stop()
end

return SkillScheduler
