--- Smart Tower Defense Macro Engine (dual-source recorder, relative-anchor
--- adaptive wave+cash player, controllable-unit yield & economy assistant).
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Env = Import("core/env")
local Constants = Import("game/constants")

local MacroEngine = {}
MacroEngine.__index = MacroEngine

MacroEngine.MACROS_DIR = "macros"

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

local function validateMacroName(name)
    if type(name) ~= "string" then
        return nil, "Macro name must be a string"
    end
    local cleaned = trim(name)
    if cleaned == "" then
        return nil, "Macro name cannot be empty"
    end
    if not cleaned:match("^[%w_%-%.]+$") or cleaned:find("..", 1, true) then
        return nil, "Macro name contains invalid characters: " .. tostring(name)
    end
    return cleaned, nil
end

local function macroPath(name)
    return MacroEngine.MACROS_DIR .. "/" .. name .. ".json"
end

local function extractVec3(pos)
    if type(pos) == "table" or type(pos) == "userdata" then
        local ok, x, y, z = pcall(function()
            local vx = pos.x ~= nil and pos.x or pos.X
            local vy = pos.y ~= nil and pos.y or pos.Y
            local vz = pos.z ~= nil and pos.z or pos.Z
            return vx, vy, vz
        end)
        if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
            return { x = x, y = y, z = z }
        end
    end
    return nil
end

local function distance3D(a, b)
    if not a or not b then
        return math.huge
    end
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    local dz = (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function toRelPos(worldPos, anchorPos)
    local wp = extractVec3(worldPos)
    if not wp then
        return nil
    end
    local ap = extractVec3(anchorPos) or { x = 0, y = 0, z = 0 }
    return {
        dx = wp.x - ap.x,
        dy = wp.y - ap.y,
        dz = wp.z - ap.z,
    }
end

local function toWorldPos(relPos, fallbackPos, anchorPos)
    local ap = extractVec3(anchorPos) or { x = 0, y = 0, z = 0 }
    if type(relPos) == "table" and type(relPos.dx) == "number" and type(relPos.dy) == "number" and type(relPos.dz) == "number" then
        return {
            x = ap.x + relPos.dx,
            y = ap.y + relPos.dy,
            z = ap.z + relPos.dz,
        }
    end
    local fp = extractVec3(fallbackPos)
    if fp then
        return fp
    end
    return { x = ap.x, y = ap.y, z = ap.z }
end

local function unitNamesMatch(constants, a, b)
    if type(a) ~= "string" or type(b) ~= "string" or a == "" or b == "" then
        return false
    end
    local la = string.lower(trim(a))
    local lb = string.lower(trim(b))
    if la == lb then
        return true
    end
    if constants and type(constants.matchUnit) == "function" then
        local ca = constants.matchUnit(a)
        local cb = constants.matchUnit(b)
        if ca and cb and ca.name == cb.name then
            return true
        end
    end
    return false
end

local function isEconomyTower(constants, tower)
    if not tower then
        return false
    end
    if string.lower(tostring(tower.role or "")) == "economy" then
        return true
    end
    if constants and type(constants.matchUnit) == "function" then
        local cat = constants.matchUnit(tower.name)
        if cat and cat.role == "economy" then
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- Constructor & Configuration Helpers
--------------------------------------------------------------------------------

--- Creates a new MacroEngine instance.
--- @param deps table|nil { env, logger, eventBus, config, constants, scanner, bridge, unitController, clock }
--- @return table
function MacroEngine.new(deps)
    deps = deps or {}
    local self = setmetatable({
        _env = deps.env or Env,
        _logger = deps.logger,
        _eventBus = deps.eventBus,
        _config = deps.config,
        _constants = deps.constants or Constants,
        _scanner = deps.scanner,
        _bridge = deps.bridge,
        _unitController = deps.unitController,
        _clock = deps.clock or os.clock,

        -- Recording state
        _recording = false,
        _recordingName = nil,
        _recordedSteps = {},
        _recordTowerTags = {},
        _nextTowerTagSeq = 1,
        _prevRecordTowers = {},
        _prevRecordWave = 0,

        -- Playback state
        _playbackState = "idle", -- "idle" | "playing" | "paused" | "completed"
        _activeMacroName = nil,
        _activeMacroData = nil,
        _stepIndex = 1,
        _tagToTowerId = {},
        _retryCount = 0,
        _nextRetryAt = 0,
        _waitReason = "idle",

        -- Loop lifecycle
        _running = false,
        _loopHandle = nil,
    }, MacroEngine)
    return self
end

function MacroEngine:_cfg(key, defaultVal)
    if self._config then
        return self._config:get("macro." .. key, defaultVal)
    end
    return defaultVal
end

function MacroEngine:_getAnchorPos()
    if self._scanner and type(self._scanner.getMapAnchor) == "function" then
        local anchor = self._scanner:getMapAnchor()
        if anchor and anchor.position then
            return extractVec3(anchor.position) or { x = 0, y = 0, z = 0 }
        end
    end
    return { x = 0, y = 0, z = 0 }
end

function MacroEngine:_getMyTowers(snap)
    local out = {}
    if not snap or type(snap.towers) ~= "table" then
        return out
    end
    for i = 1, #snap.towers do
        local t = snap.towers[i]
        if t and t.isOwnedByLocal then
            out[#out + 1] = t
        end
    end
    return out
end

function MacroEngine:_withSafeControlYield(fn)
    if self._unitController and type(self._unitController.withControlSuspended) == "function" then
        local okCall, r1, r2, r3 = self._unitController:withControlSuspended(fn)
        if not okCall then
            return false, tostring(r1)
        end
        return r1, r2, r3
    end
    local okCall, r1, r2, r3 = pcall(fn)
    if not okCall then
        return false, tostring(r1)
    end
    return r1, r2, r3
end

--------------------------------------------------------------------------------
-- Macro Storage Management (SkibiDefense/macros/<name>.json)
--------------------------------------------------------------------------------

--- Lists all saved macro names (sorted alphabetically, without .json suffix).
--- @return table
function MacroEngine:listMacros()
    local files = self._env.FS.listFiles(MacroEngine.MACROS_DIR)
    local names = {}
    for i = 1, #files do
        local f = files[i]
        local base = f:match("([^/\\]+)%.json$")
        if base then
            names[#names + 1] = base
        end
    end
    table.sort(names)
    return names
end

--- Saves a macro data table to SkibiDefense/macros/<name>.json.
--- @param name string
--- @param data table
--- @return boolean, string|nil
function MacroEngine:saveMacro(name, data)
    local validName, err = validateMacroName(name)
    if not validName then
        return false, err
    end
    if type(data) ~= "table" then
        return false, "Macro data must be a table"
    end

    self._env.FS.makeFolder(MacroEngine.MACROS_DIR)
    local payload = deepCopy(data)
    payload.name = validName
    if type(payload.steps) ~= "table" then
        payload.steps = {}
    end
    payload.stepCount = #payload.steps

    local encoded, encErr = self._env.JSON.encode(payload)
    if not encoded then
        return false, encErr
    end

    local ok, writeErr = self._env.FS.writeFile(macroPath(validName), encoded)
    if not ok then
        return false, writeErr
    end

    if self._eventBus then
        self._eventBus:emit("macro:saved", {
            name = validName,
            stepCount = payload.stepCount,
        })
    end
    return true, nil
end

--- Loads a macro table from SkibiDefense/macros/<name>.json.
--- @param name string
--- @return table|nil, string|nil
function MacroEngine:loadMacro(name)
    local validName, err = validateMacroName(name)
    if not validName then
        return nil, err
    end

    local raw, readErr = self._env.FS.readFile(macroPath(validName))
    if not raw then
        return nil, readErr
    end

    local decoded, decErr = self._env.JSON.decode(raw)
    if type(decoded) ~= "table" then
        return nil, decErr or "Invalid macro JSON structure"
    end
    if type(decoded.steps) ~= "table" then
        decoded.steps = {}
    end
    decoded.name = decoded.name or validName
    return decoded, nil
end

--- Deletes a saved macro file.
--- @param name string
--- @return boolean, string|nil
function MacroEngine:deleteMacro(name)
    local validName, err = validateMacroName(name)
    if not validName then
        return false, err
    end

    local ok, delErr = self._env.FS.deleteFile(macroPath(validName))
    if not ok then
        return false, delErr
    end

    if self._eventBus then
        self._eventBus:emit("macro:deleted", { name = validName })
    end
    return true, nil
end

--- Exports a saved macro as a JSON string.
--- @param name string
--- @return string|nil, string|nil
function MacroEngine:exportMacroJSON(name)
    local data, err = self:loadMacro(name)
    if not data then
        return nil, err
    end
    return self._env.JSON.encode(data)
end

--- Imports a macro from a JSON string and saves it under the given name.
--- @param name string
--- @param jsonStr string
--- @return boolean, table|string
function MacroEngine:importMacroJSON(name, jsonStr)
    local validName, err = validateMacroName(name)
    if not validName then
        return false, err
    end
    if type(jsonStr) ~= "string" or trim(jsonStr) == "" then
        return false, "JSON string cannot be empty"
    end

    local decoded, decErr = self._env.JSON.decode(jsonStr)
    if type(decoded) ~= "table" then
        return false, decErr or "Invalid macro JSON"
    end
    if type(decoded.steps) ~= "table" then
        return false, "Macro JSON missing 'steps' array"
    end

    local okSave, saveErr = self:saveMacro(validName, decoded)
    if not okSave then
        return false, saveErr
    end
    return true, decoded
end

--------------------------------------------------------------------------------
-- Dual-Source Recorder (Snapshot Diff + Explicit Steps & Relative Anchor)
--------------------------------------------------------------------------------

function MacroEngine:_allocateTowerTag(towerId)
    if towerId and self._recordTowerTags[towerId] then
        return self._recordTowerTags[towerId]
    end
    local tag = "T" .. tostring(self._nextTowerTagSeq)
    self._nextTowerTagSeq = self._nextTowerTagSeq + 1
    if towerId then
        self._recordTowerTags[towerId] = tag
    end
    return tag
end

--- Starts recording a macro (both snapshot-diff auto-capture and explicit steps).
--- @param macroName string|nil
--- @return boolean, string|nil
function MacroEngine:startRecording(macroName)
    local targetName = macroName
    if type(targetName) ~= "string" or trim(targetName) == "" then
        targetName = "macro_" .. tostring(math.floor(self._clock()))
    end
    local validName, err = validateMacroName(targetName)
    if not validName then
        return false, err
    end

    if self._playbackState == "playing" or self._playbackState == "paused" then
        self:stopPlayback()
    end

    self._recording = true
    self._recordingName = validName
    self._recordedSteps = {}
    self._recordTowerTags = {}
    self._nextTowerTagSeq = 1
    self._prevRecordTowers = {}
    self._prevRecordWave = 0

    -- Capture baseline owned towers so pre-existing towers are tracked without bogus 'place' events
    if self._scanner then
        local snap = self._scanner:getSnapshot()
        if snap then
            self._prevRecordWave = snap.wave or 0
            local anchor = self:_getAnchorPos()
            local myTowers = self:_getMyTowers(snap)
            for i = 1, #myTowers do
                local t = myTowers[i]
                local tag = self:_allocateTowerTag(t.id)
                local pos = extractVec3(t.position) or { x = 0, y = 0, z = 0 }
                self._prevRecordTowers[t.id] = {
                    id = t.id,
                    tag = tag,
                    name = t.name,
                    level = t.level or 1,
                    targetPriority = t.targetPriority or "First",
                    upgradeCost = t.upgradeCost or 0,
                    position = pos,
                    relPos = toRelPos(pos, anchor),
                }
            end
        end
    end

    if self._eventBus then
        self._eventBus:emit("macro:recording_started", { name = validName })
    end
    if self._logger then
        self._logger:info("MacroEngine", "Recording started: '%s'", validName)
    end
    return true, nil
end

--- Stops recording and optionally persists the recorded macro to storage.
--- @param shouldSave boolean|nil
--- @return table|nil, string|nil
function MacroEngine:stopRecording(shouldSave)
    if not self._recording then
        return nil, "Not currently recording"
    end

    self._recording = false
    local macroData = {
        name = self._recordingName,
        version = 1,
        createdAt = self._clock(),
        stepCount = #self._recordedSteps,
        steps = deepCopy(self._recordedSteps),
    }

    local saveErr = nil
    if shouldSave == true then
        local ok, err = self:saveMacro(self._recordingName, macroData)
        if not ok then
            saveErr = err
        end
    end

    if self._eventBus then
        self._eventBus:emit("macro:recording_stopped", {
            name = self._recordingName,
            stepCount = macroData.stepCount,
            saved = (shouldSave == true and saveErr == nil),
        })
    end
    return macroData, saveErr
end

function MacroEngine:isRecording()
    return self._recording == true
end

--- Explicitly records a macro step (supports place, upgrade, target, sell, ability, skipWave).
--- @param step table
--- @return table|nil, string|nil
function MacroEngine:recordStep(step)
    if not self._recording then
        return nil, "Cannot recordStep while not recording"
    end
    if type(step) ~= "table" or type(step.action) ~= "string" or step.action == "" then
        return nil, "step must be a table with a non-empty 'action' field"
    end

    local snap = self._scanner and self._scanner:getSnapshot() or nil
    local anchor = self:_getAnchorPos()
    local entry = deepCopy(step)

    if entry.wave == nil then
        entry.wave = (snap and snap.wave) or 0
    end
    if entry.waveElapsed == nil then
        entry.waveElapsed = (snap and snap.waveElapsed) or 0
    end
    if entry.timestamp == nil then
        entry.timestamp = self._clock()
    end

    if entry.action == "place" then
        if not entry.towerTag then
            entry.towerTag = self:_allocateTowerTag(entry.towerId)
        elseif entry.towerId then
            self._recordTowerTags[entry.towerId] = entry.towerTag
        end
        local wp = extractVec3(entry.position)
        if wp then
            entry.position = wp
            if not entry.relPos then
                entry.relPos = toRelPos(wp, anchor)
            end
        end
    else
        if not entry.towerTag and entry.towerId then
            entry.towerTag = self._recordTowerTags[entry.towerId]
        end
        if entry.position and not entry.relPos then
            local wp = extractVec3(entry.position)
            if wp then
                entry.position = wp
                entry.relPos = toRelPos(wp, anchor)
            end
        end
    end

    self._recordedSteps[#self._recordedSteps + 1] = entry
    return entry, nil
end

--- Compares current snapshot with previous recorded snapshot to auto-capture
--- place / upgrade / target / sell actions.
--- @param snap table
--- @return number capturedCount
function MacroEngine:captureSnapshotDiff(snap)
    if not self._recording or not snap then
        return 0
    end

    local anchor = self:_getAnchorPos()
    local myTowers = self:_getMyTowers(snap)
    local currentById = {}
    local captured = 0

    for i = 1, #myTowers do
        local t = myTowers[i]
        currentById[t.id] = t
        local prev = self._prevRecordTowers[t.id]
        local pos = extractVec3(t.position) or { x = 0, y = 0, z = 0 }
        local relPos = toRelPos(pos, anchor)

        if not prev then
            -- New tower placed
            local tag = self:_allocateTowerTag(t.id)
            local step = {
                action = "place",
                wave = snap.wave or 0,
                waveElapsed = snap.waveElapsed or 0,
                unitName = t.name,
                towerTag = tag,
                relPos = relPos,
                position = pos,
                cost = tonumber(t.cost) or 0,
            }
            self._recordedSteps[#self._recordedSteps + 1] = step
            captured = captured + 1

            self._prevRecordTowers[t.id] = {
                id = t.id,
                tag = tag,
                name = t.name,
                level = t.level or 1,
                targetPriority = t.targetPriority or "First",
                upgradeCost = t.upgradeCost or 0,
                position = pos,
                relPos = relPos,
            }
        else
            -- Check level upgrades
            local curLevel = tonumber(t.level) or 1
            local prevLevel = tonumber(prev.level) or 1
            if curLevel > prevLevel then
                for lvl = prevLevel + 1, curLevel do
                    local step = {
                        action = "upgrade",
                        wave = snap.wave or 0,
                        waveElapsed = snap.waveElapsed or 0,
                        towerTag = prev.tag,
                        unitName = t.name,
                        fromLevel = lvl - 1,
                        toLevel = lvl,
                        cost = tonumber(prev.upgradeCost) or 0,
                        relPos = deepCopy(prev.relPos),
                        position = deepCopy(prev.position),
                    }
                    self._recordedSteps[#self._recordedSteps + 1] = step
                    captured = captured + 1
                end
            end

            -- Check target priority change
            local curPrio = t.targetPriority or "First"
            if curPrio ~= prev.targetPriority then
                local step = {
                    action = "target",
                    wave = snap.wave or 0,
                    waveElapsed = snap.waveElapsed or 0,
                    towerTag = prev.tag,
                    unitName = t.name,
                    targetPriority = curPrio,
                    relPos = deepCopy(prev.relPos),
                    position = deepCopy(prev.position),
                }
                self._recordedSteps[#self._recordedSteps + 1] = step
                captured = captured + 1
            end

            prev.level = curLevel
            prev.targetPriority = curPrio
            prev.upgradeCost = t.upgradeCost or 0
            prev.position = pos
            prev.relPos = relPos
        end
    end

    -- Check sold / removed towers (guard against match reset wiping towers)
    local curWave = snap.wave or 0
    local allowSellDetect = (snap.matchResult == "ongoing") and (curWave >= (self._prevRecordWave or 0))
    local removedIds = {}
    for id, prev in pairs(self._prevRecordTowers) do
        if not currentById[id] then
            removedIds[#removedIds + 1] = id
            if allowSellDetect then
                local step = {
                    action = "sell",
                    wave = curWave,
                    waveElapsed = snap.waveElapsed or 0,
                    towerTag = prev.tag,
                    unitName = prev.name,
                    relPos = deepCopy(prev.relPos),
                    position = deepCopy(prev.position),
                }
                self._recordedSteps[#self._recordedSteps + 1] = step
                captured = captured + 1
            end
        end
    end
    for i = 1, #removedIds do
        self._prevRecordTowers[removedIds[i]] = nil
    end

    self._prevRecordWave = curWave
    return captured
end

--------------------------------------------------------------------------------
-- Adaptive Wave + Cash Dual-Gated Non-Blocking Player
--------------------------------------------------------------------------------

--- Starts playing back a saved macro by name or an in-memory macro table.
--- @param macroNameOrTable string|table
--- @return boolean, string|nil
function MacroEngine:startPlayback(macroNameOrTable)
    local data = nil
    local name = nil

    if type(macroNameOrTable) == "string" then
        local loaded, err = self:loadMacro(macroNameOrTable)
        if not loaded then
            return false, err
        end
        data = loaded
        name = loaded.name or macroNameOrTable
    elseif type(macroNameOrTable) == "table" then
        data = deepCopy(macroNameOrTable)
        if type(data.steps) ~= "table" then
            return false, "Macro table missing 'steps' array"
        end
        name = data.name or "inline_macro"
    else
        return false, "startPlayback expects a macro name or macro table"
    end

    if self._recording then
        self:stopRecording(false)
    end

    self._activeMacroName = name
    self._activeMacroData = data
    self._stepIndex = 1
    self._tagToTowerId = {}
    self._retryCount = 0
    self._nextRetryAt = 0

    if #data.steps == 0 then
        self._playbackState = "completed"
        self._waitReason = "completed"
    else
        self._playbackState = "playing"
        self._waitReason = "ready"
    end

    if self._eventBus then
        self._eventBus:emit("macro:playback_started", {
            name = name,
            totalSteps = #data.steps,
        })
    end
    return true, nil
end

function MacroEngine:pausePlayback()
    if self._playbackState == "playing" then
        self._playbackState = "paused"
        self._waitReason = "paused"
        return true
    end
    return false
end

function MacroEngine:resumePlayback()
    if self._playbackState == "paused" then
        self._playbackState = "playing"
        self._waitReason = "ready"
        return true
    end
    return false
end

function MacroEngine:stopPlayback()
    local wasActive = (self._playbackState ~= "idle")
    self._playbackState = "idle"
    self._waitReason = "idle"
    self._stepIndex = 1
    self._tagToTowerId = {}
    self._retryCount = 0
    self._nextRetryAt = 0
    if wasActive and self._eventBus then
        self._eventBus:emit("macro:playback_stopped", { name = self._activeMacroName })
    end
    return wasActive
end

--- Restarts playback from step 1 using the active macro (or config macro.activeMacro).
--- @return boolean, string|nil
function MacroEngine:restartPlayback()
    if self._activeMacroData then
        return self:startPlayback(self._activeMacroData)
    end
    local cfgMacro = self:_cfg("activeMacro", "")
    if type(cfgMacro) == "string" and trim(cfgMacro) ~= "" then
        return self:startPlayback(cfgMacro)
    end
    return false, "No active macro to restart"
end

--- Returns current engine status for UI display and diagnostics.
--- @return table
function MacroEngine:getStatus()
    local total = (self._activeMacroData and type(self._activeMacroData.steps) == "table")
        and #self._activeMacroData.steps
        or 0
    return {
        state = self._playbackState,
        isRecording = self._recording,
        recordingName = self._recordingName,
        recordedSteps = #self._recordedSteps,
        macroName = self._activeMacroName,
        currentStep = self._stepIndex,
        totalSteps = total,
        waitReason = self._waitReason,
        retryCount = self._retryCount,
    }
end

function MacroEngine:_resolveTowerForStep(step, snap)
    local myTowers = self:_getMyTowers(snap)
    local byId = {}
    for i = 1, #myTowers do
        byId[myTowers[i].id] = myTowers[i]
    end

    -- 1. Direct towerTag -> runtime tower ID lookup
    if step.towerTag and self._tagToTowerId[step.towerTag] then
        local mappedId = self._tagToTowerId[step.towerTag]
        if byId[mappedId] then
            return byId[mappedId]
        end
    end

    -- 2. Direct towerId lookup
    if step.towerId and byId[step.towerId] then
        if step.towerTag then
            self._tagToTowerId[step.towerTag] = step.towerId
        end
        return byId[step.towerId]
    end

    -- 3. Secondary proximity + unitName fallback matching
    local boundIds = {}
    for _, tid in pairs(self._tagToTowerId) do
        boundIds[tid] = true
    end

    local anchor = self:_getAnchorPos()
    local hasTargetPos = (type(step.relPos) == "table" or extractVec3(step.position) ~= nil)
    local targetPos = hasTargetPos and toWorldPos(step.relPos, step.position, anchor) or nil

    local bestTower = nil
    local bestDist = math.huge
    for i = 1, #myTowers do
        local t = myTowers[i]
        local nameOk = (not step.unitName) or unitNamesMatch(self._constants, t.name, step.unitName)
        if nameOk and not boundIds[t.id] then
            if targetPos then
                local d = distance3D(extractVec3(t.position), targetPos)
                if d <= 20 and d < bestDist then
                    bestDist = d
                    bestTower = t
                end
            else
                bestTower = t
                break
            end
        end
    end

    if bestTower and step.towerTag then
        self._tagToTowerId[step.towerTag] = bestTower.id
    end
    return bestTower
end

function MacroEngine:_bindNewlyPlacedTower(step, prevIds, expectedWorldPos)
    if not step.towerTag or not self._scanner then
        return
    end
    local snap = self._scanner:scan()
    local myTowers = self:_getMyTowers(snap)
    local bestTower = nil
    local bestDist = math.huge

    for i = 1, #myTowers do
        local t = myTowers[i]
        if not prevIds[t.id] then
            local d = distance3D(extractVec3(t.position), expectedWorldPos)
            if d < bestDist then
                bestDist = d
                bestTower = t
            end
        end
    end

    if bestTower then
        self._tagToTowerId[step.towerTag] = bestTower.id
    end
end

function MacroEngine:_executeStep(step, snap)
    if not self._bridge then
        return false, "ActionBridge unavailable"
    end

    local action = step.action
    if action == "place" then
        local anchor = self:_getAnchorPos()
        local worldPos = toWorldPos(step.relPos, step.position, anchor)
        local prevIds = {}
        local myTowers = self:_getMyTowers(snap)
        for i = 1, #myTowers do
            prevIds[myTowers[i].id] = true
        end

        local ok, res = self:_withSafeControlYield(function()
            return self._bridge:placeTower(step.slot or step.unitName, worldPos, step.rotation or 0, {
                bypassThrottle = step.bypassThrottle,
            })
        end)
        if ok then
            self:_bindNewlyPlacedTower(step, prevIds, worldPos)
        end
        return ok, res
    elseif action == "upgrade" then
        local tower = self:_resolveTowerForStep(step, snap)
        if not tower then
            return false, "Target tower not found for tag: " .. tostring(step.towerTag)
        end
        return self:_withSafeControlYield(function()
            return self._bridge:upgradeTower(tower, { bypassThrottle = step.bypassThrottle })
        end)
    elseif action == "target" then
        local tower = self:_resolveTowerForStep(step, snap)
        if not tower then
            return false, "Target tower not found for tag: " .. tostring(step.towerTag)
        end
        return self:_withSafeControlYield(function()
            return self._bridge:setTargetPriority(tower, step.targetPriority, { bypassThrottle = step.bypassThrottle })
        end)
    elseif action == "sell" then
        local tower = self:_resolveTowerForStep(step, snap)
        if not tower then
            return false, "Target tower not found for tag: " .. tostring(step.towerTag)
        end
        local ok, res = self:_withSafeControlYield(function()
            return self._bridge:sellTower(tower, { bypassThrottle = step.bypassThrottle })
        end)
        if ok and step.towerTag then
            self._tagToTowerId[step.towerTag] = nil
        end
        return ok, res
    elseif action == "ability" then
        local tower = self:_resolveTowerForStep(step, snap)
        if not tower and (step.towerTag or step.towerId) then
            return false, "Target tower not found for ability: " .. tostring(step.towerTag or step.towerId)
        end
        return self._bridge:useAbility(tower or step.towerId, step.ability or 1, step.extraTarget, {
            bypassThrottle = step.bypassThrottle,
        })
    elseif action == "skipWave" then
        return self._bridge:skipWave({ bypassThrottle = step.bypassThrottle })
    end

    return false, "Unsupported macro action: " .. tostring(action)
end

function MacroEngine:_handleStepFailure(step, errMsg, now)
    local autoRetry = self:_cfg("autoRetryOnFail", true) == true
    local maxRetries = tonumber(self:_cfg("maxRetries", 3)) or 3
    local backoff = tonumber(self:_cfg("retryBackoffSec", 0.5)) or 0.5

    if autoRetry and self._retryCount < maxRetries then
        self._retryCount = self._retryCount + 1
        self._nextRetryAt = now + (backoff * self._retryCount)
        self._waitReason = "waiting_retry"
        if self._logger then
            self._logger:warn(
                "MacroEngine",
                "Step #%d (%s) failed (%s); retry %d/%d in %.2fs",
                self._stepIndex,
                tostring(step.action),
                tostring(errMsg),
                self._retryCount,
                maxRetries,
                backoff * self._retryCount
            )
        end
        return {
            action = "waiting_retry",
            stepIndex = self._stepIndex,
            retryCount = self._retryCount,
            error = errMsg,
        }
    end

    -- Exceeded retries or retry disabled -> skip step without deadlocking
    local skippedIdx = self._stepIndex
    self._stepIndex = self._stepIndex + 1
    self._retryCount = 0
    self._nextRetryAt = 0
    self._waitReason = "ready"

    if self._logger then
        self._logger:warn(
            "MacroEngine",
            "Skipping step #%d (%s) after retries exhausted: %s",
            skippedIdx,
            tostring(step.action),
            tostring(errMsg)
        )
    end
    if self._eventBus then
        self._eventBus:emit("macro:step_skipped", {
            stepIndex = skippedIdx,
            step = step,
            error = errMsg,
        })
    end

    local total = #self._activeMacroData.steps
    if self._stepIndex > total then
        self._playbackState = "completed"
        self._waitReason = "completed"
        if self._eventBus then
            self._eventBus:emit("macro:playback_completed", {
                name = self._activeMacroName,
                totalSteps = total,
            })
        end
    end

    return {
        action = "step_skipped",
        stepIndex = skippedIdx,
        error = errMsg,
    }
end

--------------------------------------------------------------------------------
-- Smart Economy Assistant (No-Macro / Post-Macro Auto-Upgrade & Auto-Sell)
--------------------------------------------------------------------------------

function MacroEngine:_getUnitLevelCap(tower)
    local caps = self:_cfg("unitLevelCaps", nil)
    if type(caps) ~= "table" then
        return nil
    end
    if caps[tower.name] ~= nil then
        return tonumber(caps[tower.name])
    end
    for unitKey, capVal in pairs(caps) do
        if unitNamesMatch(self._constants, tower.name, unitKey) then
            return tonumber(capVal)
        end
    end
    return nil
end

--- Runs one tick of Smart Economy Assistant (auto-sell economy wave + priority auto-upgrade).
--- @param snap table
--- @return table|nil
function MacroEngine:runEconomyTick(snap)
    if not snap or not self._bridge or snap.matchResult ~= "ongoing" then
        return nil
    end

    local myTowers = self:_getMyTowers(snap)
    local wave = tonumber(snap.wave) or 0

    -- 1. Late-wave auto-sell economy towers to reclaim cash & tower slots
    local sellWave = tonumber(self:_cfg("autoSellEconomyWave", 0)) or 0
    if sellWave > 0 and wave >= sellWave then
        for i = 1, #myTowers do
            local t = myTowers[i]
            if isEconomyTower(self._constants, t) then
                local ok, res = self:_withSafeControlYield(function()
                    return self._bridge:sellTower(t)
                end)
                if ok then
                    if self._eventBus then
                        self._eventBus:emit("macro:economy_sold", {
                            towerId = t.id,
                            towerName = t.name,
                            wave = wave,
                        })
                    end
                    return {
                        action = "auto_sell_economy",
                        towerId = t.id,
                        towerName = t.name,
                        wave = wave,
                    }
                end
                return {
                    action = "auto_sell_failed",
                    towerId = t.id,
                    error = res,
                }
            end
        end
    end

    -- 2. Auto-upgrade with economy priority & per-unit level caps
    if self:_cfg("autoUpgrade", false) ~= true then
        return nil
    end

    local prioritizeEconomy = self:_cfg("prioritizeEconomy", true) == true
    local unlockWave = tonumber(self:_cfg("unlockCapsAtWave", 0)) or 0
    local capsActive = not (unlockWave > 0 and wave >= unlockWave)
    local cash = tonumber(snap.cash) or 0

    local econUpgradeable = {}
    local otherUpgradeable = {}

    for i = 1, #myTowers do
        local t = myTowers[i]
        local lvl = tonumber(t.level) or 1
        local maxLvl = tonumber(t.maxLevel) or 5
        local capped = false

        if capsActive then
            local cap = self:_getUnitLevelCap(t)
            if cap ~= nil and lvl >= cap then
                capped = true
            end
        end

        if lvl < maxLvl and not capped then
            if isEconomyTower(self._constants, t) then
                econUpgradeable[#econUpgradeable + 1] = t
            else
                otherUpgradeable[#otherUpgradeable + 1] = t
            end
        end
    end

    -- When prioritizeEconomy is true and any economy tower is not yet maxed,
    -- exclusively focus on economy towers (saving cash if needed).
    local pool = otherUpgradeable
    if prioritizeEconomy and #econUpgradeable > 0 then
        pool = econUpgradeable
    elseif #econUpgradeable > 0 then
        for i = 1, #econUpgradeable do
            pool[#pool + 1] = econUpgradeable[i]
        end
    end

    local best = nil
    local bestCost = math.huge
    for i = 1, #pool do
        local t = pool[i]
        local cost = tonumber(t.upgradeCost) or 0
        if cost <= cash then
            if cost < bestCost or (cost == bestCost and best and (t.level or 1) < (best.level or 1)) then
                bestCost = cost
                best = t
            end
        end
    end

    if not best then
        return {
            action = "economy_waiting",
            poolSize = #pool,
            cash = cash,
        }
    end

    local ok, res = self:_withSafeControlYield(function()
        return self._bridge:upgradeTower(best)
    end)
    if ok then
        if self._eventBus then
            self._eventBus:emit("macro:auto_upgraded", {
                towerId = best.id,
                towerName = best.name,
                fromLevel = best.level,
                cost = bestCost,
            })
        end
        return {
            action = "auto_upgrade",
            towerId = best.id,
            towerName = best.name,
            role = best.role,
            cost = bestCost,
        }
    end

    return {
        action = "auto_upgrade_failed",
        towerId = best.id,
        error = res,
    }
end

--------------------------------------------------------------------------------
-- Main Non-Blocking Tick & Lifecycle
--------------------------------------------------------------------------------

--- Executes one non-blocking tick of recording, adaptive playback, or economy assistant.
--- @return table
function MacroEngine:tick()
    local now = self._clock()
    local snap = self._scanner and self._scanner:getSnapshot() or nil
    if not snap then
        return { action = "no_snapshot" }
    end

    -- 1. Recording mode: auto-capture battlefield diffs
    if self._recording then
        local captured = self:captureSnapshotDiff(snap)
        return { action = "recording", captured = captured, stepCount = #self._recordedSteps }
    end

    -- 2. Adaptive playback state machine
    if self._playbackState == "playing" and self._activeMacroData then
        local steps = self._activeMacroData.steps
        if self._stepIndex > #steps then
            self._playbackState = "completed"
            self._waitReason = "completed"
            if self._eventBus then
                self._eventBus:emit("macro:playback_completed", {
                    name = self._activeMacroName,
                    totalSteps = #steps,
                })
            end
        else
            if now < self._nextRetryAt then
                self._waitReason = "waiting_retry"
                return { action = "waiting_retry", stepIndex = self._stepIndex }
            end

            local step = steps[self._stepIndex]
            local reqWave = tonumber(step.wave) or 0
            local curWave = tonumber(snap.wave) or 0
            if curWave < reqWave then
                self._waitReason = "waiting_wave"
                return {
                    action = "waiting_wave",
                    stepIndex = self._stepIndex,
                    requiredWave = reqWave,
                    currentWave = curWave,
                }
            end

            -- Optional intra-wave delay scaled by playbackSpeed
            local rawDelay = tonumber(step.waveDelay or step.delay) or 0
            if rawDelay > 0 and curWave == reqWave then
                local speed = tonumber(self:_cfg("playbackSpeed", 1.0)) or 1.0
                if speed < 0.1 then
                    speed = 0.1
                end
                local scaledDelay = rawDelay / speed
                if (tonumber(snap.waveElapsed) or 0) < scaledDelay then
                    self._waitReason = "waiting_delay"
                    return {
                        action = "waiting_delay",
                        stepIndex = self._stepIndex,
                        requiredDelay = scaledDelay,
                    }
                end
            end

            -- Pre-resolve tower & required cash
            local targetTower = nil
            if step.action == "upgrade" or step.action == "target" or step.action == "sell" or step.action == "ability" then
                targetTower = self:_resolveTowerForStep(step, snap)
                if not targetTower and (step.towerTag or step.towerId) then
                    return self:_handleStepFailure(step, "Target tower not found", now)
                end
            end

            local requiredCash = tonumber(step.cost) or 0
            if step.action == "upgrade" and targetTower and tonumber(targetTower.upgradeCost) and targetTower.upgradeCost > 0 then
                requiredCash = targetTower.upgradeCost
            end

            if requiredCash > 0 and (tonumber(snap.cash) or 0) < requiredCash then
                self._waitReason = "waiting_cash"
                return {
                    action = "waiting_cash",
                    stepIndex = self._stepIndex,
                    requiredCash = requiredCash,
                    currentCash = snap.cash or 0,
                }
            end

            self._waitReason = "executing"
            local ok, res = self:_executeStep(step, snap)
            if ok then
                local executedIdx = self._stepIndex
                self._stepIndex = self._stepIndex + 1
                self._retryCount = 0
                self._nextRetryAt = 0

                if self._eventBus then
                    self._eventBus:emit("macro:step_executed", {
                        stepIndex = executedIdx,
                        step = step,
                    })
                end

                if self._stepIndex > #steps then
                    self._playbackState = "completed"
                    self._waitReason = "completed"
                    if self._eventBus then
                        self._eventBus:emit("macro:playback_completed", {
                            name = self._activeMacroName,
                            totalSteps = #steps,
                        })
                    end
                else
                    self._waitReason = "ready"
                end

                return {
                    action = "step_executed",
                    stepIndex = executedIdx,
                    stepAction = step.action,
                    result = res,
                }
            end

            return self:_handleStepFailure(step, res, now)
        end
    end

    -- 3. Smart Economy Assistant (when macro is idle or completed)
    if self._playbackState == "idle" or self._playbackState == "completed" then
        local econRes = self:runEconomyTick(snap)
        if econRes then
            return econRes
        end
    end

    return { action = "idle" }
end

function MacroEngine:start()
    if self._running then
        return true
    end
    self._running = true
    if self._eventBus then
        self._loopHandle = self._eventBus:startLoop(0.25, function()
            self:tick()
        end, "macro_engine_loop")
    end
    return true
end

function MacroEngine:stop()
    self._running = false
    if self._loopHandle and type(self._loopHandle.stop) == "function" then
        self._loopHandle:stop()
    end
    self._loopHandle = nil
    if self._recording then
        self:stopRecording(false)
    end
    self:stopPlayback()
end

function MacroEngine:destroy()
    self:stop()
end

return MacroEngine
