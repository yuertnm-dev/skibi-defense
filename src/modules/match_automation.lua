--- Full match automation loop: auto vote, smart auto-skip, speed lock,
--- delayed replay/lobby, cross-match state reset, Anti-AFK, Low-GFX & Webhook.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Env = Import("core/env")
local SkillScheduler = Import("modules/skill_scheduler")

local MatchAutomation = {}
MatchAutomation.__index = MatchAutomation

local LOW_GFX_CLASSES = {
    ParticleEmitter = true,
    Trail = true,
    Beam = true,
    Explosion = true,
    Fire = true,
    Smoke = true,
    Sparkles = true,
}

--------------------------------------------------------------------------------
-- Internal Helpers
--------------------------------------------------------------------------------

local function trim(str)
    if type(str) ~= "string" then
        return ""
    end
    return str:match("^%s*(.-)%s*$")
end

local function hasLivingBoss(snap)
    if not snap then
        return false
    end
    if type(snap.activeBosses) == "table" and #snap.activeBosses > 0 then
        for i = 1, #snap.activeBosses do
            local b = snap.activeBosses[i]
            if b and (b.hp == nil or b.hp > 0) then
                return true
            end
        end
    end
    if type(snap.enemies) == "table" then
        for i = 1, #snap.enemies do
            local e = snap.enemies[i]
            if e and e.isBoss and (e.hp == nil or e.hp > 0) then
                return true
            end
        end
    end
    return false
end

local function safeGetDescendants(inst)
    if inst == nil then
        return {}
    end
    local ok, list = pcall(function()
        if type(inst.GetDescendants) == "function" then
            return inst:GetDescendants()
        end
        return inst:GetChildren()
    end)
    if ok and type(list) == "table" then
        return list
    end
    return {}
end

local function safeGetProp(inst, prop)
    if inst == nil then
        return nil
    end
    local ok, val = pcall(function()
        return inst[prop]
    end)
    if ok then
        return val
    end
    return nil
end

local function safeSetProp(inst, prop, val)
    if inst == nil then
        return false
    end
    local ok = pcall(function()
        inst[prop] = val
    end)
    return ok
end

--------------------------------------------------------------------------------
-- Constructor & Config Helpers
--------------------------------------------------------------------------------

--- Creates a new MatchAutomation instance.
--- @param deps table|nil { env, logger, eventBus, config, scanner, bridge, skillScheduler, macroEngine, unitController, clock }
--- @return table
function MatchAutomation.new(deps)
    deps = deps or {}
    local self = setmetatable({
        _env = deps.env or Env,
        _logger = deps.logger,
        _eventBus = deps.eventBus,
        _config = deps.config,
        _scanner = deps.scanner,
        _bridge = deps.bridge,
        _skillScheduler = deps.skillScheduler,
        _macroEngine = deps.macroEngine,
        _unitController = deps.unitController,
        _clock = deps.clock or os.clock,

        -- Per-match automation flags
        _votedMapThisMatch = false,
        _votedDifficultyThisMatch = false,
        _lastVoteAt = -999,
        _lastSkipWave = -1,
        _lastSkipAt = -999,
        _lastSpeedActionAt = -999,
        _highestWaveSeen = 0,
        _pendingEndActionAt = nil,
        _pendingEndResult = nil,
        _endActionDispatched = false,
        _matchEndedRecorded = false,
        _matchStartClock = nil,
        _matchStartCredits = nil,

        -- Session statistics
        _stats = {
            matchesPlayed = 0,
            wins = 0,
            losses = 0,
            totalCreditsGained = 0,
            lastMatchDurationSec = 0,
            lastMatchWave = 0,
            lastMatchResult = nil,
        },

        -- Anti-AFK state
        _idledConn = nil,
        _antiAfkCount = 0,
        _lastKeepAliveAt = 0,
        _keepAliveIntervalSec = 600,

        -- Low-GFX state
        _lowGfxEnabled = false,
        _lowGfxSaved = {},

        -- Lifecycle handles
        _running = false,
        _unsubs = {},
        _loopHandle = nil,
    }, MatchAutomation)
    return self
end

function MatchAutomation:_cfg(key, defaultVal)
    if self._config then
        return self._config:get("automation." .. key, defaultVal)
    end
    return defaultVal
end

function MatchAutomation:_generalCfg(key, defaultVal)
    if self._config then
        return self._config:get("general." .. key, defaultVal)
    end
    return defaultVal
end

function MatchAutomation:_macroCfg(key, defaultVal)
    if self._config then
        return self._config:get("macro." .. key, defaultVal)
    end
    return defaultVal
end

--------------------------------------------------------------------------------
-- Anti-AFK Protection
--------------------------------------------------------------------------------

--- Executes one lightweight Anti-AFK keep-alive input via VirtualUser or Bridge fallback.
--- @return boolean, string
function MatchAutomation:triggerAntiAfk()
    local now = self._clock()
    local method = "noop"
    local succeeded = false

    local vu = self._env.GetService("VirtualUser")
    if vu ~= nil then
        local ok = pcall(function()
            if type(vu.CaptureController) == "function" then
                vu:CaptureController()
            end
            if type(vu.ClickButton2) == "function" then
                vu:ClickButton2({ x = 0, y = 0 })
            elseif type(vu.Button2Down) == "function" and type(vu.Button2Up) == "function" then
                vu:Button2Down({ x = 0, y = 0 })
                vu:Button2Up({ x = 0, y = 0 })
            else
                error("VirtualUser input methods unavailable", 0)
            end
        end)
        if ok then
            succeeded = true
            method = "virtual_user"
        end
    end

    if not succeeded and self._bridge and type(self._bridge.pressKey) == "function" then
        local okKey = self._bridge:pressKey("RightControl")
        if okKey then
            succeeded = true
            method = "bridge_key"
        end
    end

    self._antiAfkCount = self._antiAfkCount + 1
    self._lastKeepAliveAt = now

    if self._eventBus then
        self._eventBus:emit("automation:anti_afk_triggered", {
            count = self._antiAfkCount,
            method = method,
            timestamp = now,
        })
    end
    return succeeded, method
end

--- Connects to Players.LocalPlayer.Idled when available.
--- @return boolean
function MatchAutomation:enableAntiAfk()
    if self._idledConn ~= nil then
        return true
    end
    local players = self._env.GetService("Players")
    local lp = players and safeGetProp(players, "LocalPlayer") or nil
    local idled = lp and safeGetProp(lp, "Idled") or nil
    if idled ~= nil and type(safeGetProp(idled, "Connect")) == "function" then
        local ok, conn = pcall(function()
            return idled:Connect(function()
                if self:_generalCfg("antiAfk", true) == true then
                    self:triggerAntiAfk()
                end
            end)
        end)
        if ok and conn ~= nil then
            self._idledConn = conn
            return true
        end
    end
    return false
end

--- Disconnects the LocalPlayer.Idled listener.
function MatchAutomation:disableAntiAfk()
    if self._idledConn ~= nil then
        local conn = self._idledConn
        self._idledConn = nil
        pcall(function()
            if type(conn.Disconnect) == "function" then
                conn:Disconnect()
            end
        end)
    end
end

--------------------------------------------------------------------------------
-- Low-GFX / FPS Booster (Idempotent Suppression & Full Restoration)
--------------------------------------------------------------------------------

--- Enables or disables Low-GFX mode, suppressing Workspace visual effects and
--- restoring their exact original Enabled state when disabled or unloaded.
--- @param enabled boolean
--- @return number affectedCount
function MatchAutomation:setLowGfx(enabled)
    local want = (enabled == true)
    if want then
        local workspace = self._env.GetService("Workspace")
        local count = 0
        if workspace then
            local descendants = safeGetDescendants(workspace)
            for i = 1, #descendants do
                local inst = descendants[i]
                local cls = safeGetProp(inst, "ClassName")
                if cls and LOW_GFX_CLASSES[cls] then
                    if self._lowGfxSaved[inst] == nil then
                        local orig = safeGetProp(inst, "Enabled")
                        if orig == nil then
                            orig = true
                        end
                        self._lowGfxSaved[inst] = orig
                    end
                    if safeSetProp(inst, "Enabled", false) then
                        count = count + 1
                    end
                end
            end
        end
        self._lowGfxEnabled = true
        if self._eventBus then
            self._eventBus:emit("automation:low_gfx_changed", {
                enabled = true,
                affected = count,
            })
        end
        return count
    end

    -- Restore original Enabled values
    local restored = 0
    for inst, origVal in pairs(self._lowGfxSaved) do
        if safeSetProp(inst, "Enabled", origVal) then
            restored = restored + 1
        end
    end
    self._lowGfxSaved = {}
    self._lowGfxEnabled = false

    if self._eventBus then
        self._eventBus:emit("automation:low_gfx_changed", {
            enabled = false,
            restored = restored,
        })
    end
    return restored
end

function MatchAutomation:isLowGfxEnabled()
    return self._lowGfxEnabled == true
end

--------------------------------------------------------------------------------
-- Session Stats & Optional Webhook Summary
--------------------------------------------------------------------------------

--- Returns a copy of current farming session statistics.
--- @return table
function MatchAutomation:getSessionStats()
    return {
        matchesPlayed = self._stats.matchesPlayed,
        wins = self._stats.wins,
        losses = self._stats.losses,
        totalCreditsGained = self._stats.totalCreditsGained,
        lastMatchDurationSec = self._stats.lastMatchDurationSec,
        lastMatchWave = self._stats.lastMatchWave,
        lastMatchResult = self._stats.lastMatchResult,
        antiAfkCount = self._antiAfkCount,
        lowGfxEnabled = self._lowGfxEnabled,
    }
end

function MatchAutomation:_sendWebhook(summary)
    local url = trim(tostring(self:_cfg("webhookUrl", "") or ""))
    if url == "" then
        return false, "webhookUrl empty"
    end

    local payloadObj = {
        content = string.format(
            "[Skibi Defense] Match #%d %s | Wave %d | Duration %.1fs | Total Credits +%d",
            summary.matchesPlayed,
            string.upper(tostring(summary.result or "ended")),
            summary.wave or 0,
            summary.durationSec or 0,
            summary.totalCreditsGained or 0
        ),
        stats = summary,
    }

    local encoded, encErr = self._env.JSON.encode(payloadObj)
    if not encoded then
        if self._logger then
            self._logger:warn("MatchAutomation", "Webhook JSON encode failed: %s", tostring(encErr))
        end
        return false, encErr
    end

    local ok, res = self._env.HttpRequest({
        Url = url,
        Method = "POST",
        Headers = {
            ["Content-Type"] = "application/json",
        },
        Body = encoded,
    })

    if not ok then
        if self._logger then
            self._logger:warn("MatchAutomation", "Webhook request failed (non-fatal): %s", tostring(res))
        end
        return false, res
    end

    return true, res
end

--------------------------------------------------------------------------------
-- Smart Auto-Skip Guard
--------------------------------------------------------------------------------

--- Evaluates whether it is safe to auto-skip the current wave.
--- @param snap table
--- @return boolean, string
function MatchAutomation:shouldSkipWave(snap)
    if not snap or snap.matchResult ~= "ongoing" then
        return false, "match_not_ongoing"
    end
    local wave = tonumber(snap.wave) or 0
    if wave <= 0 then
        return false, "pre_wave"
    end

    -- 1. Boss protection
    if self:_cfg("stopSkipOnBoss", true) == true and hasLivingBoss(snap) then
        return false, "boss_active"
    end

    -- 2. Explicit noSkipWaves blacklist
    local noSkipSpec = self:_cfg("noSkipWaves", "")
    if noSkipSpec ~= nil and noSkipSpec ~= "" then
        local noSkipSet = SkillScheduler.parseWaveSpec(noSkipSpec)
        if noSkipSet and noSkipSet[wave] then
            return false, "no_skip_wave"
        end
    end

    -- 3. Minimum base HP percentage guard
    local minHpPct = tonumber(self:_cfg("minBaseHpPercentToSkip", 30)) or 0
    if minHpPct > 0 and tonumber(snap.maxBaseHp) and snap.maxBaseHp > 0 then
        local curPct = ((tonumber(snap.baseHp) or 0) / snap.maxBaseHp) * 100
        if curPct < minHpPct then
            return false, "low_base_hp"
        end
    end

    return true, "ok"
end

--------------------------------------------------------------------------------
-- Match End Handling & Cross-Match State Reset Loop
--------------------------------------------------------------------------------

function MatchAutomation:_onMatchEnded(result, snap)
    if self._matchEndedRecorded then
        return
    end
    self._matchEndedRecorded = true

    local now = self._clock()
    local curWave = (snap and snap.wave) or self._highestWaveSeen
    local curCredits = (snap and snap.credits) or 0
    local startCredits = self._matchStartCredits
    local creditsDelta = 0
    if type(startCredits) == "number" and curCredits > startCredits then
        creditsDelta = curCredits - startCredits
    end
    local duration = (self._matchStartClock ~= nil) and math.max(0, now - self._matchStartClock) or 0

    self._stats.matchesPlayed = self._stats.matchesPlayed + 1
    if result == "victory" then
        self._stats.wins = self._stats.wins + 1
    else
        self._stats.losses = self._stats.losses + 1
    end
    self._stats.totalCreditsGained = self._stats.totalCreditsGained + creditsDelta
    self._stats.lastMatchDurationSec = duration
    self._stats.lastMatchWave = curWave
    self._stats.lastMatchResult = result

    local delaySec = tonumber(self:_cfg("endActionDelaySec", 2.0)) or 2.0
    if delaySec < 0 then
        delaySec = 0
    end
    self._pendingEndResult = result
    self._pendingEndActionAt = now + delaySec
    self._endActionDispatched = false

    self:_sendWebhook({
        result = result,
        wave = curWave,
        durationSec = duration,
        creditsGained = creditsDelta,
        totalCreditsGained = self._stats.totalCreditsGained,
        matchesPlayed = self._stats.matchesPlayed,
        wins = self._stats.wins,
        losses = self._stats.losses,
    })
end

function MatchAutomation:_handleNewMatchReset(snap, now)
    self._votedMapThisMatch = false
    self._votedDifficultyThisMatch = false
    self._lastSkipWave = -1
    self._highestWaveSeen = tonumber(snap.wave) or 0
    self._pendingEndActionAt = nil
    self._pendingEndResult = nil
    self._endActionDispatched = false
    self._matchEndedRecorded = false
    self._matchStartClock = now
    self._matchStartCredits = tonumber(snap.credits) or 0

    if self._skillScheduler and type(self._skillScheduler.resetRuntimeState) == "function" then
        self._skillScheduler:resetRuntimeState()
    end

    local macroRestarted = false
    if self._macroEngine and self:_macroCfg("loopMacro", true) == true then
        local okRestart = self._macroEngine:restartPlayback()
        if okRestart then
            macroRestarted = true
        end
    end

    if self._eventBus then
        self._eventBus:emit("automation:match_reset", {
            wave = snap.wave or 0,
            macroRestarted = macroRestarted,
            timestamp = now,
        })
    end
    if self._logger then
        self._logger:info("MatchAutomation", "New match detected (wave=%d); state reset complete.", snap.wave or 0)
    end
    return macroRestarted
end

--------------------------------------------------------------------------------
-- Main Non-Blocking Tick & Lifecycle
--------------------------------------------------------------------------------

--- Executes one non-blocking automation tick.
--- @return table
function MatchAutomation:tick()
    local now = self._clock()
    local snap = self._scanner and self._scanner:getSnapshot() or nil

    -- Periodic Anti-AFK keep-alive fallback (even when automation.enabled is false)
    if self:_generalCfg("antiAfk", true) == true then
        if self._lastKeepAliveAt == 0 then
            self._lastKeepAliveAt = now
        elseif (now - self._lastKeepAliveAt) >= self._keepAliveIntervalSec then
            self:triggerAntiAfk()
        end
    end

    if not snap then
        return { action = "no_snapshot" }
    end

    -- Initialize match baseline on first ongoing observation
    if snap.matchResult == "ongoing" and self._matchStartClock == nil then
        self._matchStartClock = now
        self._matchStartCredits = tonumber(snap.credits) or 0
    end

    local wave = tonumber(snap.wave) or 0

    -- Detect match end from snapshot (in case event was not subscribed or missed)
    if snap.matchResult ~= "ongoing" then
        if not self._matchEndedRecorded then
            self:_onMatchEnded(snap.matchResult, snap)
        end

        if self._pendingEndActionAt ~= nil and not self._endActionDispatched then
            if now < self._pendingEndActionAt then
                return {
                    action = "waiting_end_delay",
                    remainingSec = self._pendingEndActionAt - now,
                }
            end
            self._endActionDispatched = true
            if self:_cfg("enabled", false) == true and self._bridge then
                if self:_cfg("autoReplay", false) == true then
                    local ok, res = self._bridge:replayMatch()
                    return { action = ok and "replayed" or "replay_failed", result = res }
                elseif self:_cfg("autoReturnLobby", false) == true then
                    local ok, res = self._bridge:returnToLobby()
                    return { action = ok and "returned_lobby" or "return_lobby_failed", result = res }
                end
            end
            return { action = "match_ended_idle" }
        end

        return { action = "match_ended" }
    end

    -- Detect new match start (wave dropped back to 0/1 after high wave or after match end)
    if wave <= 1 and (self._highestWaveSeen >= 2 or self._matchEndedRecorded or self._endActionDispatched) then
        local macroRestarted = self:_handleNewMatchReset(snap, now)
        return {
            action = "match_reset",
            wave = wave,
            macroRestarted = macroRestarted,
        }
    end

    if wave > self._highestWaveSeen then
        self._highestWaveSeen = wave
    end

    if self:_cfg("enabled", false) ~= true or not self._bridge then
        return { action = "disabled" }
    end

    -- 1. Auto Map & Difficulty voting (per-match dedupe + throttle)
    local targetMap = trim(tostring(self:_cfg("targetMap", "") or ""))
    if targetMap ~= "" and not self._votedMapThisMatch and (now - self._lastVoteAt) >= 1.0 then
        local ok = self._bridge:voteMap(targetMap)
        if ok then
            self._votedMapThisMatch = true
            self._lastVoteAt = now
            return { action = "voted_map", map = targetMap }
        end
    end

    local targetDiff = trim(tostring(self:_cfg("targetDifficulty", "") or ""))
    if targetDiff ~= "" and not self._votedDifficultyThisMatch and (now - self._lastVoteAt) >= 1.0 then
        local ok = self._bridge:voteDifficulty(targetDiff)
        if ok then
            self._votedDifficultyThisMatch = true
            self._lastVoteAt = now
            return { action = "voted_difficulty", difficulty = targetDiff }
        end
    end

    -- 2. Auto Game Speed maintenance
    local targetSpeed = tonumber(self:_cfg("targetSpeed", 0)) or 0
    if targetSpeed > 0 and snap.gameSpeed ~= targetSpeed and (now - self._lastSpeedActionAt) >= 1.0 then
        local ok = self._bridge:setGameSpeed(targetSpeed)
        if ok then
            self._lastSpeedActionAt = now
            return { action = "set_speed", speed = targetSpeed }
        end
    end

    -- 3. Smart Auto-Skip Wave
    if self:_cfg("autoSkipWave", false) == true and wave > 0 then
        local canSkip, reason = self:shouldSkipWave(snap)
        if not canSkip then
            return { action = "skip_blocked", reason = reason, wave = wave }
        end
        if wave ~= self._lastSkipWave and (now - self._lastSkipAt) >= 0.5 then
            local ok, res = self._bridge:skipWave()
            if ok then
                self._lastSkipWave = wave
                self._lastSkipAt = now
                return { action = "skipped_wave", wave = wave }
            end
            return { action = "skip_failed", wave = wave, error = res }
        end
    end

    return { action = "idle" }
end

function MatchAutomation:start()
    if self._running then
        return true
    end
    self._running = true

    if self:_generalCfg("antiAfk", true) == true then
        self:enableAntiAfk()
    end

    if self:_cfg("lowGfx", false) == true then
        self:setLowGfx(true)
    end

    if self._eventBus then
        self._unsubs[#self._unsubs + 1] = self._eventBus:on("game:match_ended", function(evt)
            local res = (evt and evt.result) or "defeat"
            local snap = self._scanner and self._scanner:getSnapshot() or nil
            self:_onMatchEnded(res, snap)
        end)

        self._unsubs[#self._unsubs + 1] = self._eventBus:on("config:changed", function(evt)
            if not evt then
                return
            end
            if evt.path == "automation.lowGfx" then
                self:setLowGfx(evt.newValue == true)
            elseif evt.path == "general.antiAfk" then
                if evt.newValue == true then
                    self:enableAntiAfk()
                else
                    self:disableAntiAfk()
                end
            end
        end)

        self._loopHandle = self._eventBus:startLoop(0.25, function()
            self:tick()
        end, "match_automation_loop")
    end

    return true
end

function MatchAutomation:stop()
    self._running = false
    if self._loopHandle and type(self._loopHandle.stop) == "function" then
        self._loopHandle:stop()
    end
    self._loopHandle = nil

    for i = 1, #self._unsubs do
        local h = self._unsubs[i]
        if type(h) == "table" and type(h.Disconnect) == "function" then
            h:Disconnect()
        end
    end
    self._unsubs = {}

    self:disableAntiAfk()
    if self._lowGfxEnabled then
        self:setLowGfx(false)
    end
end

function MatchAutomation:destroy()
    self:stop()
end

return MatchAutomation
