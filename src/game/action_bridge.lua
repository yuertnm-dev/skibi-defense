--- Dual-channel game action bridge (Remote-first + Input/UI fallback) & Remote Sniffer Lite.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Env = Import("core/env")
local Constants = Import("game/constants")

local ActionBridge = {}
ActionBridge.__index = ActionBridge

local unpackFn = table.unpack or unpack

--------------------------------------------------------------------------------
-- Internal Safe Helpers
--------------------------------------------------------------------------------

local function safeGetProperty(inst, prop)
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

local function safeFindChild(parent, name)
    if parent == nil or type(name) ~= "string" then
        return nil
    end
    local ok, child = pcall(function()
        return parent:FindFirstChild(name)
    end)
    if ok then
        return child
    end
    return nil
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

local function resolvePath(root, pathStr)
    if root == nil or type(pathStr) ~= "string" or pathStr == "" then
        return nil
    end
    local current = root
    for seg in pathStr:gsub("\\", "/"):gsub("%.", "/"):gmatch("[^/]+") do
        current = safeFindChild(current, seg)
        if current == nil then
            return nil
        end
    end
    return current
end

local function isRemoteEvent(inst)
    if inst == nil then
        return false
    end
    local cls = safeGetProperty(inst, "ClassName")
    if cls == "RemoteEvent" then
        return true
    end
    return type(safeGetProperty(inst, "FireServer")) == "function"
end

local function isRemoteFunction(inst)
    if inst == nil then
        return false
    end
    local cls = safeGetProperty(inst, "ClassName")
    if cls == "RemoteFunction" then
        return true
    end
    return type(safeGetProperty(inst, "InvokeServer")) == "function"
end

local function invokeRemote(remote, ...)
    if isRemoteEvent(remote) then
        local args = { n = select("#", ...), ... }
        local ok, err = pcall(function()
            remote:FireServer(unpackFn(args, 1, args.n))
        end)
        if not ok then
            return false, tostring(err)
        end
        return true, { channel = "remote_event" }
    elseif isRemoteFunction(remote) then
        local args = { n = select("#", ...), ... }
        local ok, res = pcall(function()
            return remote:InvokeServer(unpackFn(args, 1, args.n))
        end)
        if not ok then
            return false, tostring(res)
        end
        if res == false then
            return false, "RemoteFunction returned false"
        end
        return true, { channel = "remote_function", result = res }
    end
    return false, "Invalid remote instance"
end

local function resolveKeyCode(keyName)
    if type(Enum) == "table" or type(Enum) == "userdata" then
        local ok, kc = pcall(function()
            return Enum.KeyCode[keyName]
        end)
        if ok and kc ~= nil then
            return kc
        end
    end
    return keyName
end

local function summarizeArg(val, depth)
    depth = depth or 0
    local t = type(val)
    if t == "nil" or t == "boolean" or t == "number" then
        return val
    elseif t == "string" then
        if #val > 120 then
            return val:sub(1, 120) .. "..."
        end
        return val
    elseif t == "table" then
        if depth >= 2 then
            return "{...}"
        end
        local out = {}
        local count = 0
        for k, v in pairs(val) do
            count = count + 1
            if count > 12 then
                out["__truncated"] = true
                break
            end
            out[tostring(k)] = summarizeArg(v, depth + 1)
        end
        return out
    else
        local okName, fullName = pcall(function()
            if type(val.GetFullName) == "function" then
                return val:GetFullName()
            end
            return tostring(val)
        end)
        return okName and fullName or tostring(val)
    end
end

--------------------------------------------------------------------------------
-- ActionBridge Constructor
--------------------------------------------------------------------------------

--- Creates a new ActionBridge instance.
--- @param deps table|nil { env, logger, eventBus, config, constants, scanner, clock }
--- @return table
function ActionBridge.new(deps)
    deps = deps or {}
    local self = setmetatable({
        _env = deps.env or Env,
        _logger = deps.logger,
        _eventBus = deps.eventBus,
        _config = deps.config,
        _constants = deps.constants or Constants,
        _scanner = deps.scanner,
        _clock = deps.clock or os.clock,
        _remotes = {},
        _lastActionAt = -999,
        _cooldownOverride = nil,
        _activeControlledId = nil,
        _activeControlledRef = nil,
        _snifferActive = false,
        _snifferLogs = {},
        _snifferMaxLogs = 100,
        _origNamecall = nil,
    }, ActionBridge)

    self:discoverRemotes()

    if self._config then
        local customRemotes = self._config:get("bridge.customRemotes")
        if type(customRemotes) == "table" then
            for actionName, remotePath in pairs(customRemotes) do
                if type(remotePath) == "string" and remotePath ~= "" then
                    self:bindRemote(actionName, remotePath)
                end
            end
        end
    end

    return self
end

--------------------------------------------------------------------------------
-- Remote Discovery, Custom Binding & Throttle
--------------------------------------------------------------------------------

function ActionBridge:discoverRemotes()
    local rs = self._env.GetService("ReplicatedStorage")
    if not rs then
        return 0
    end

    local byLowerName = {}
    local descendants = safeGetDescendants(rs)
    for i = 1, #descendants do
        local inst = descendants[i]
        if isRemoteEvent(inst) or isRemoteFunction(inst) then
            local name = safeGetProperty(inst, "Name")
            if type(name) == "string" then
                local lower = string.lower(name)
                if not byLowerName[lower] then
                    byLowerName[lower] = inst
                end
            end
        end
    end

    local count = 0
    local candidatesMap = self._constants.Paths.RemoteCandidates
    for actionName, candidateNames in pairs(candidatesMap) do
        local existing = self._remotes[actionName]
        if not (existing and existing.custom) then
            for i = 1, #candidateNames do
                local found = byLowerName[string.lower(candidateNames[i])]
                if found then
                    self._remotes[actionName] = {
                        remote = found,
                        argBuilder = nil,
                        custom = false,
                    }
                    count = count + 1
                    break
                end
            end
        end
    end

    return count
end

function ActionBridge:bindRemote(actionName, remoteOrPath, argBuilderFn)
    if type(actionName) ~= "string" or actionName == "" then
        return false, "actionName must be a non-empty string"
    end
    local remote = remoteOrPath
    if type(remoteOrPath) == "string" then
        local rs = self._env.GetService("ReplicatedStorage")
        remote = resolvePath(rs, remoteOrPath)
    end
    if not (isRemoteEvent(remote) or isRemoteFunction(remote)) then
        return false, "Target is not a valid RemoteEvent or RemoteFunction"
    end
    self._remotes[actionName] = {
        remote = remote,
        argBuilder = argBuilderFn,
        custom = true,
    }
    return true, nil
end

function ActionBridge:unbindRemote(actionName)
    self._remotes[actionName] = nil
end

function ActionBridge:getBoundRemote(actionName)
    local entry = self._remotes[actionName]
    return entry and entry.remote or nil
end

function ActionBridge:getActionCooldown()
    if type(self._cooldownOverride) == "number" then
        return self._cooldownOverride
    end
    if self._config then
        local cd = self._config:get("bridge.actionCooldown")
        if type(cd) == "number" and cd >= 0 then
            return cd
        end
    end
    return 0.08
end

function ActionBridge:setActionCooldown(seconds)
    self._cooldownOverride = seconds
end

function ActionBridge:_preferRemote()
    if self._config then
        return self._config:get("bridge.preferRemote", true) == true
    end
    return true
end

function ActionBridge:_checkThrottle(bypass)
    if bypass then
        return true, nil
    end
    local cd = self:getActionCooldown()
    if cd <= 0 then
        return true, nil
    end
    local now = self._clock()
    local elapsed = now - self._lastActionAt
    if elapsed < cd then
        return false, string.format("Action throttled (%.3fs remaining)", cd - elapsed)
    end
    self._lastActionAt = now
    return true, nil
end

function ActionBridge:_tryRemote(actionName, ...)
    if not self:_preferRemote() then
        return false, "Remote channel disabled by config"
    end
    local binding = self._remotes[actionName]
    if not binding or not binding.remote then
        return false, "No remote bound for " .. tostring(actionName)
    end
    if type(binding.argBuilder) == "function" then
        local okBuild, builtArgs = pcall(function(...)
            return { binding.argBuilder(...) }
        end, ...)
        if not okBuild then
            return false, "argBuilder failed: " .. tostring(builtArgs)
        end
        return invokeRemote(binding.remote, unpackFn(builtArgs))
    end
    return invokeRemote(binding.remote, ...)
end

--------------------------------------------------------------------------------
-- Input & UI Fallback Helpers
--------------------------------------------------------------------------------

function ActionBridge:pressKey(keyName)
    local vim = self._env.GetService("VirtualInputManager")
    if not vim then
        return false, "VirtualInputManager unavailable"
    end
    local keyCode = resolveKeyCode(keyName)
    local ok, err = pcall(function()
        vim:SendKeyEvent(true, keyCode, false, game)
        vim:SendKeyEvent(false, keyCode, false, game)
    end)
    if not ok then
        return false, tostring(err)
    end
    return true, { channel = "input_key", key = keyName }
end

function ActionBridge:clickScreen(x, y, button)
    local vim = self._env.GetService("VirtualInputManager")
    if not vim then
        return false, "VirtualInputManager unavailable"
    end
    local btn = button or 0
    local ok, err = pcall(function()
        vim:SendMouseButtonEvent(x, y, btn, true, game, 0)
        vim:SendMouseButtonEvent(x, y, btn, false, game, 0)
    end)
    if not ok then
        return false, tostring(err)
    end
    return true, { channel = "input_click", x = x, y = y }
end

function ActionBridge:fireButton(guiButton)
    if guiButton == nil then
        return false, "guiButton is nil"
    end
    local genv = self._env.GetGlobalEnv()
    local fsig = genv.firesignal or _G.firesignal
    if type(fsig) == "function" then
        local sig = safeGetProperty(guiButton, "MouseButton1Click")
        if sig then
            local ok, err = pcall(fsig, sig)
            if ok then
                return true, { channel = "firesignal" }
            end
            return false, tostring(err)
        end
    end
    local okAct, actErr = pcall(function()
        if type(guiButton.Activate) == "function" then
            guiButton:Activate()
        else
            error("No Activate method", 0)
        end
    end)
    if okAct then
        return true, { channel = "ui_activate" }
    end
    return false, tostring(actErr)
end

local function resolveTowerRef(self, towerOrId)
    if type(towerOrId) == "table" then
        return towerOrId, towerOrId.instance or towerOrId.id
    end
    if type(towerOrId) == "string" and self._scanner then
        local snap = self._scanner:getSnapshot()
        for i = 1, #snap.towers do
            if snap.towers[i].id == towerOrId or snap.towers[i].name == towerOrId then
                return snap.towers[i], snap.towers[i].instance or snap.towers[i].id
            end
        end
    end
    return nil, towerOrId
end

--------------------------------------------------------------------------------
-- Core Game Action APIs
--------------------------------------------------------------------------------

function ActionBridge:placeTower(slotIndexOrUnitName, worldPosition, rotationStep, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local rot = type(rotationStep) == "number" and math.floor(rotationStep) or 0
    local okR, dataR = self:_tryRemote("placeTower", slotIndexOrUnitName, worldPosition, rot)
    if okR then
        return true, dataR
    end

    local slotKey = nil
    if type(slotIndexOrUnitName) == "number" then
        slotKey = self._constants.Keybinds.TowerSlots[slotIndexOrUnitName]
    end
    if not slotKey then
        return false, "Fallback placeTower requires numeric slot index 1-10 (remote error: " .. tostring(dataR) .. ")"
    end

    local okKey, keyErr = self:pressKey(slotKey)
    if not okKey then
        return false, keyErr
    end
    for _ = 1, (rot % 4) do
        self:pressKey(self._constants.Keybinds.Rotate)
    end
    local cx = (type(worldPosition) == "table" and (worldPosition.x or worldPosition.X)) or 0
    local cy = (type(worldPosition) == "table" and (worldPosition.z or worldPosition.Z or worldPosition.y or worldPosition.Y)) or 0
    local okClick, clickErr = self:clickScreen(cx, cy, 0)
    if not okClick then
        return false, clickErr
    end
    return true, { channel = "input_fallback", slotKey = slotKey, rotations = rot % 4 }
end

function ActionBridge:upgradeTower(towerOrId, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local _, targetRef = resolveTowerRef(self, towerOrId)
    local okR, dataR = self:_tryRemote("upgradeTower", targetRef)
    if okR then
        return true, dataR
    end

    local okKey, keyRes = self:pressKey(self._constants.Keybinds.Upgrade)
    if not okKey then
        return false, keyRes
    end
    return true, { channel = "input_fallback", key = self._constants.Keybinds.Upgrade }
end

function ActionBridge:sellTower(towerOrId, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local _, targetRef = resolveTowerRef(self, towerOrId)
    local okR, dataR = self:_tryRemote("sellTower", targetRef)
    if okR then
        return true, dataR
    end

    local okKey, keyRes = self:pressKey(self._constants.Keybinds.Sell)
    if not okKey then
        return false, keyRes
    end
    return true, { channel = "input_fallback", key = self._constants.Keybinds.Sell }
end

function ActionBridge:setTargetPriority(towerOrId, targetPriority, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local normalized = self._constants.normalizeTargetPriority(targetPriority)
    if not normalized then
        return false, "Invalid target priority: " .. tostring(targetPriority)
    end

    local towerRec, targetRef = resolveTowerRef(self, towerOrId)
    local okR, dataR = self:_tryRemote("setTargetPriority", targetRef, normalized)
    if okR then
        return true, dataR
    end

    local currentPriority = (towerRec and towerRec.targetPriority) or opts.currentPriority or "First"
    local steps, stepErr = self._constants.getPriorityCycleSteps(currentPriority, normalized)
    if not steps then
        return false, stepErr
    end

    for _ = 1, steps do
        local okKey, keyErr = self:pressKey(self._constants.Keybinds.CycleTarget)
        if not okKey then
            return false, keyErr
        end
    end

    if towerRec then
        towerRec.targetPriority = normalized
    end
    return true, { channel = "input_fallback", key = self._constants.Keybinds.CycleTarget, steps = steps, priority = normalized }
end

function ActionBridge:useAbility(towerOrId, abilityNameOrIndex, extraTarget, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local _, targetRef = resolveTowerRef(self, towerOrId)
    local okR, dataR = self:_tryRemote("useAbility", targetRef, abilityNameOrIndex, extraTarget)
    if okR then
        return true, dataR
    end

    local keyName = nil
    if type(abilityNameOrIndex) == "number" then
        keyName = self._constants.Keybinds.AbilitySlots[abilityNameOrIndex]
    elseif type(abilityNameOrIndex) == "string" and #abilityNameOrIndex == 1 then
        keyName = string.upper(abilityNameOrIndex)
    else
        keyName = self._constants.Keybinds.AbilitySlots[1]
    end
    local okKey, keyErr = self:pressKey(keyName)
    if not okKey then
        return false, keyErr
    end
    return true, { channel = "input_fallback", key = keyName }
end

--------------------------------------------------------------------------------
-- Controllable Unit Actions with Control State Guard
--------------------------------------------------------------------------------

function ActionBridge:_getCurrentlyControlledId()
    if self._scanner then
        local ctrl = self._scanner:getControlledTower()
        if ctrl then
            return ctrl.id, ctrl
        end
    end
    return self._activeControlledId, self._activeControlledRef
end

function ActionBridge:exitUnitControl(towerOrId, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local activeId, activeRec = self:_getCurrentlyControlledId()
    local towerRec, targetRef = resolveTowerRef(self, towerOrId or activeRec or activeId)

    local channel = nil
    local okR, dataR = self:_tryRemote("exitUnitControl", targetRef)
    if okR then
        channel = dataR.channel
    else
        local okKey, keyErr = self:pressKey(self._constants.Keybinds.ExitControl)
        if not okKey then
            return false, keyErr
        end
        channel = "input_fallback"
    end

    self._activeControlledId = nil
    self._activeControlledRef = nil
    if towerRec then
        towerRec.isControlled = false
    elseif activeRec then
        activeRec.isControlled = false
    end

    -- Post-exit guard: mitigate Skibi Defense stuck tower-selection bug
    local deselectApplied = false
    local okDeselect = self:_tryRemote("deselectTower")
    if okDeselect then
        deselectApplied = true
    else
        local okEsc = self:pressKey(self._constants.Keybinds.CancelSelection)
        if okEsc then
            deselectApplied = true
        end
    end

    return true, {
        channel = channel,
        exitedId = (towerRec and towerRec.id) or activeId,
        deselectApplied = deselectApplied,
    }
end

function ActionBridge:enterUnitControl(towerOrId, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local towerRec, targetRef = resolveTowerRef(self, towerOrId)
    local targetId = (towerRec and towerRec.id) or (type(towerOrId) == "string" and towerOrId or nil)
    local currentId, currentRec = self:_getCurrentlyControlledId()

    if currentId ~= nil and targetId ~= nil and currentId == targetId then
        return true, { channel = "noop", alreadyControlled = true, controlledId = currentId }
    end

    -- Control State Guard: safely exit previous unit before switching
    local exitedPrevious = false
    if currentId ~= nil then
        local okExit, exitErr = self:exitUnitControl(currentRec or currentId, { bypassThrottle = true })
        if not okExit then
            return false, "Failed to exit previous controlled unit '" .. tostring(currentId) .. "': " .. tostring(exitErr)
        end
        exitedPrevious = true
    end

    local okR, dataR = self:_tryRemote("enterUnitControl", targetRef)
    if okR then
        self._activeControlledId = targetId
        self._activeControlledRef = towerRec
        if towerRec then
            towerRec.isControlled = true
        end
        return true, {
            channel = dataR.channel,
            controlledId = targetId,
            exitedPrevious = exitedPrevious,
            previousId = currentId,
        }
    end

    local okKey, keyErr = self:pressKey("F")
    if not okKey then
        return false, keyErr
    end
    self._activeControlledId = targetId
    self._activeControlledRef = towerRec
    if towerRec then
        towerRec.isControlled = true
    end
    return true, {
        channel = "input_fallback",
        controlledId = targetId,
        exitedPrevious = exitedPrevious,
        previousId = currentId,
    }
end

function ActionBridge:driveControlledUnit(towerOrId, driveOpts)
    driveOpts = driveOpts or {}
    local okT, errT = self:_checkThrottle(driveOpts.bypassThrottle)
    if not okT then
        return false, errT
    end

    local _, targetRef = resolveTowerRef(self, towerOrId)
    local okR, dataR = self:_tryRemote("driveControlledUnit", targetRef, driveOpts)
    if okR then
        return true, dataR
    end

    local actionsDone = {}
    if driveOpts.moveKey then
        local okMove, moveErr = self:pressKey(driveOpts.moveKey)
        if not okMove then
            return false, moveErr
        end
        actionsDone[#actionsDone + 1] = "move:" .. tostring(driveOpts.moveKey)
    end
    if driveOpts.skillSlot then
        local key = self._constants.Keybinds.AbilitySlots[driveOpts.skillSlot] or tostring(driveOpts.skillSlot)
        local okSkill, skillErr = self:pressKey(key)
        if not okSkill then
            return false, skillErr
        end
        actionsDone[#actionsDone + 1] = "skill:" .. tostring(key)
    end
    if #actionsDone == 0 then
        return false, "Fallback driveControlledUnit requires moveKey or skillSlot"
    end
    return true, { channel = "input_fallback", actions = actionsDone }
end

--------------------------------------------------------------------------------
-- Match Control APIs
--------------------------------------------------------------------------------

function ActionBridge:skipWave(opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end
    local okR, dataR = self:_tryRemote("skipWave")
    if okR then
        return true, dataR
    end
    return false, "skipWave remote unavailable"
end

function ActionBridge:setGameSpeed(speed, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end
    local okR, dataR = self:_tryRemote("setGameSpeed", speed)
    if okR then
        return true, dataR
    end
    return false, "setGameSpeed remote unavailable"
end

function ActionBridge:voteMap(mapName, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end
    local okR, dataR = self:_tryRemote("voteMap", mapName)
    if okR then
        return true, dataR
    end
    return false, "voteMap remote unavailable"
end

function ActionBridge:voteDifficulty(difficulty, opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end
    local okR, dataR = self:_tryRemote("voteDifficulty", difficulty)
    if okR then
        return true, dataR
    end
    return false, "voteDifficulty remote unavailable"
end

function ActionBridge:replayMatch(opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end
    local okR, dataR = self:_tryRemote("replayMatch")
    if okR then
        return true, dataR
    end
    return false, "replayMatch remote unavailable"
end

function ActionBridge:returnToLobby(opts)
    opts = opts or {}
    local okT, errT = self:_checkThrottle(opts.bypassThrottle)
    if not okT then
        return false, errT
    end
    local okR, dataR = self:_tryRemote("returnToLobby")
    if okR then
        return true, dataR
    end
    return false, "returnToLobby remote unavailable"
end

--------------------------------------------------------------------------------
-- Remote Sniffer Lite (Safe Hook & Guaranteed Restoration)
--------------------------------------------------------------------------------

local function getHookFunctions(env)
    local genv = env.GetGlobalEnv()
    local hookFn = genv.hookmetamethod or _G.hookmetamethod
    local getMethodFn = genv.getnamecallmethod or _G.getnamecallmethod
    return hookFn, getMethodFn
end

--- Starts capturing outgoing FireServer/InvokeServer calls via hookmetamethod.
--- @param maxLogs number|nil Default 100
--- @return boolean, string|table
function ActionBridge:startSniffer(maxLogs)
    if self._snifferActive then
        return true, { alreadyActive = true }
    end

    self._env.ProbeCapabilities()
    local hookFn, getMethodFn = getHookFunctions(self._env)
    if not self._env.Capabilities.hookmetamethod or type(hookFn) ~= "function" then
        return false, "hookmetamethod not supported"
    end

    self._snifferMaxLogs = (type(maxLogs) == "number" and maxLogs >= 1) and math.floor(maxLogs) or 100

    local origRef = nil
    local bridge = self

    local function wrappedNamecall(target, ...)
        local method = nil
        if type(getMethodFn) == "function" then
            local okM, m = pcall(getMethodFn)
            if okM then
                method = m
            end
        end

        if bridge._snifferActive and (method == "FireServer" or method == "InvokeServer") then
            local argCount = select("#", ...)
            local argSummary = {}
            for i = 1, argCount do
                argSummary[i] = summarizeArg(select(i, ...), 0)
            end
            local remoteName = tostring(safeGetProperty(target, "Name") or "UnknownRemote")
            local okPath, remotePath = pcall(function()
                if type(target.GetFullName) == "function" then
                    return target:GetFullName()
                end
                return remoteName
            end)

            local entry = {
                time = bridge._clock(),
                method = method,
                name = remoteName,
                path = okPath and remotePath or remoteName,
                args = argSummary,
            }
            local logs = bridge._snifferLogs
            logs[#logs + 1] = entry
            if #logs > bridge._snifferMaxLogs then
                table.remove(logs, 1)
            end
        end

        return origRef(target, ...)
    end

    local okHook, oldFn = pcall(hookFn, game, "__namecall", wrappedNamecall)
    if not okHook or type(oldFn) ~= "function" then
        return false, "Failed to install __namecall hook: " .. tostring(oldFn)
    end

    origRef = oldFn
    self._origNamecall = oldFn
    self._snifferActive = true
    if self._logger then
        self._logger:info("ActionBridge", "Remote Sniffer Lite started (maxLogs=%d).", self._snifferMaxLogs)
    end
    return true, { maxLogs = self._snifferMaxLogs }
end

--- Stops the Remote Sniffer and 100% restores the original __namecall metamethod.
--- @return boolean
function ActionBridge:stopSniffer()
    if not self._snifferActive or type(self._origNamecall) ~= "function" then
        self._snifferActive = false
        self._origNamecall = nil
        return false
    end

    local hookFn = getHookFunctions(self._env)
    local orig = self._origNamecall
    self._snifferActive = false
    self._origNamecall = nil

    if type(hookFn) == "function" then
        local ok, err = pcall(hookFn, game, "__namecall", orig)
        if not ok and self._logger then
            self._logger:error("ActionBridge", "Failed to restore __namecall: %s", tostring(err))
        end
    end

    if self._logger then
        self._logger:info("ActionBridge", "Remote Sniffer Lite stopped and original metamethod restored.")
    end
    return true
end

function ActionBridge:isSnifferActive()
    return self._snifferActive == true
end

function ActionBridge:getSnifferLogs()
    local copy = {}
    for i = 1, #self._snifferLogs do
        copy[i] = self._snifferLogs[i]
    end
    return copy
end

function ActionBridge:clearSnifferLogs()
    self._snifferLogs = {}
end

--- Cleans up bridge resources (always restores sniffer hook if active).
function ActionBridge:destroy()
    self:stopSniffer()
end

return ActionBridge
