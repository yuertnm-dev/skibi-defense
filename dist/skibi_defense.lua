--[[
    Skibi Defense Automation Suite (Bundled Single-File Distribution)
    AUTO-GENERATED FILE - DO NOT EDIT DIRECTLY.
    Edit modular sources under src/ and rebuild with: python3 tools/bundle.py
    Version: 1.0.0
    Entry: init
    Modules: 14
    Source-SHA256: 8e21293782a0
]]--

local function __SKIBI_DEFENSE_BUNDLE__()
    local __MODULES = {}
    local __CACHE = {}
    local __LOADING = {}
    local __NIL_SENTINEL = {}

    local function normalizeModuleName(name)
        local cleaned = tostring(name):gsub("\\", "/")
        cleaned = cleaned:gsub("^%./", ""):gsub("^src/", ""):gsub("%.lua$", "")
        return cleaned
    end

    local function Import(name)
        local key = normalizeModuleName(name)
        local cached = __CACHE[key]
        if cached ~= nil then
            if cached == __NIL_SENTINEL then
                return nil
            end
            return cached
        end
        if __LOADING[key] then
            error("[SkibiDefense] Circular dependency detected while importing '" .. key .. "'", 0)
        end
        local loader = __MODULES[key]
        if type(loader) ~= "function" then
            error("[SkibiDefense] Module not found: '" .. key .. "'", 0)
        end
        __LOADING[key] = true
        local ok, result = pcall(loader, Import)
        __LOADING[key] = nil
        if not ok then
            error(result, 0)
        end
        if result == nil then
            __CACHE[key] = __NIL_SENTINEL
            return nil
        end
        __CACHE[key] = result
        return result
    end
    -- Module: core/config
    __MODULES["core/config"] = function(Import)
        --- Configuration & multi-profile persistence manager with deep-merge and fault recovery.
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Env = Import("core/env")

        local Config = {}
        Config.__index = Config

        Config.PROFILES_DIR = "profiles"
        Config.DEFAULT_PROFILE = "default"

        --- Complete default configuration schema with reserved namespaces for upcoming rounds.
        Config.DEFAULT_SCHEMA = {
            general = {
                logLevel = "INFO",
                autoSave = true,
                debugMode = false,
                antiAfk = true,
                activeProfile = "default",
            },
            unitControl = {
                enabled = false,
                targetPriority = "first",
                autoAbility = false,
                maxDistance = 120,
                updateInterval = 0.2,
                pilotMode = "boss_only",
                preferredUnit = "",
                exitWhenNoEnemies = false,
                targetMode = "boss_first",
                movementMode = "stationary",
                leashRadius = 80,
                keepMinDistance = 35,
                aoeRadius = 120,
                saveUltForBoss = true,
                ultCooldownThreshold = 60,
                stickinessEnabled = true,
            },
            skillScheduler = {
                enabled = false,
                tickInterval = 0.25,
                chainBufferSec = 0.3,
                defaultChainDurationSec = 8,
                rules = {},
            },
            macro = {
                enabled = false,
                activeMacro = "",
                recordMode = false,
                playbackSpeed = 1.0,
                autoRetryOnFail = true,
                loopMacro = true,
                maxRetries = 3,
                retryBackoffSec = 0.5,
                autoUpgrade = false,
                prioritizeEconomy = true,
                unitLevelCaps = {},
                unlockCapsAtWave = 0,
                autoSellEconomyWave = 0,
            },
            automation = {
                enabled = false,
                autoReady = false,
                autoSkipWave = false,
                autoReplay = false,
                autoReturnLobby = false,
                targetMap = "",
                targetDifficulty = "Normal",
                stopSkipOnBoss = true,
                noSkipWaves = "",
                minBaseHpPercentToSkip = 30,
                targetSpeed = 0,
                endActionDelaySec = 2.0,
                lowGfx = false,
                webhookUrl = "",
            },
            ui = {
                visible = true,
                toggleKey = "RightShift",
                theme = "dark",
                activeTab = "general",
                windowPosition = {
                    x = 80,
                    y = 80,
                },
                pillPosition = {
                    x = 24,
                    y = 160,
                },
            },
            scanner = {
                interval = 0.25,
                bossHpThreshold = 50000000,
            },
            bridge = {
                actionCooldown = 0.08,
                preferRemote = true,
                customRemotes = {},
            },
        }

        --------------------------------------------------------------------------------
        -- Deep Copy & Deep Merge Utilities
        --------------------------------------------------------------------------------

        local function isArray(tbl)
            if type(tbl) ~= "table" then
                return false
            end
            local count = 0
            local maxIdx = 0
            for k, _ in pairs(tbl) do
                if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
                    return false
                end
                count = count + 1
                if k > maxIdx then
                    maxIdx = k
                end
            end
            return count > 0 and count == maxIdx
        end

        --- Deeply copies a Lua value (tables copied recursively).
        --- @param value any
        --- @return any
        function Config.deepCopy(value)
            if type(value) ~= "table" then
                return value
            end
            local copy = {}
            for k, v in pairs(value) do
                copy[Config.deepCopy(k)] = Config.deepCopy(v)
            end
            return copy
        end

        --- Deeply merges overrides onto defaults without mutating either input.
        --- Dictionary tables are merged recursively; arrays and primitives replace defaults.
        --- @param defaults table
        --- @param overrides table|nil
        --- @return table
        function Config.deepMerge(defaults, overrides)
            local result = Config.deepCopy(defaults)
            if type(overrides) ~= "table" then
                return result
            end
            for k, v in pairs(overrides) do
                local baseVal = result[k]
                if type(baseVal) == "table" and type(v) == "table" and (not isArray(baseVal)) and (not isArray(v)) then
                    result[k] = Config.deepMerge(baseVal, v)
                else
                    result[k] = Config.deepCopy(v)
                end
            end
            return result
        end

        local function validateProfileName(name)
            if type(name) ~= "string" then
                return nil, "Profile name must be a string"
            end
            local trimmed = name:match("^%s*(.-)%s*$")
            if trimmed == "" then
                return nil, "Profile name cannot be empty"
            end
            if not trimmed:match("^[%w_%-%.]+$") or trimmed:find("..", 1, true) then
                return nil, "Profile name contains invalid characters: " .. tostring(name)
            end
            return trimmed, nil
        end

        local function profilePath(name)
            return Config.PROFILES_DIR .. "/" .. name .. ".json"
        end

        local function splitPath(path)
            local parts = {}
            for seg in path:gmatch("[^%.]+") do
                parts[#parts + 1] = seg
            end
            return parts
        end

        --------------------------------------------------------------------------------
        -- Config Manager Instance
        --------------------------------------------------------------------------------

        --- Creates a new Config instance.
        --- @param deps table|nil { env, logger, eventBus, schema }
        --- @return table
        function Config.new(deps)
            deps = deps or {}
            local schema = deps.schema or Config.DEFAULT_SCHEMA

            local self = setmetatable({
                _env = deps.env or Env,
                _logger = deps.logger,
                _eventBus = deps.eventBus,
                _schema = Config.deepCopy(schema),
                _profileName = Config.DEFAULT_PROFILE,
                _data = Config.deepCopy(schema),
            }, Config)

            return self
        end

        --- Returns a deep copy of the default schema.
        --- @return table
        function Config:getDefaults()
            return Config.deepCopy(self._schema)
        end

        --- Returns a deep copy of the active configuration table.
        --- @return table
        function Config:getAll()
            return Config.deepCopy(self._data)
        end

        --- Returns the currently loaded profile name.
        --- @return string
        function Config:getActiveProfile()
            return self._profileName
        end

        --- Reads a value by dot-separated path (e.g., "ui.windowPosition.x").
        --- @param path string
        --- @param defaultValue any|nil
        --- @return any
        function Config:get(path, defaultValue)
            if type(path) ~= "string" or path == "" then
                return defaultValue
            end
            local node = self._data
            for _, seg in ipairs(splitPath(path)) do
                if type(node) ~= "table" then
                    return defaultValue
                end
                node = node[seg]
                if node == nil then
                    return defaultValue
                end
            end
            if type(node) == "table" then
                return Config.deepCopy(node)
            end
            return node
        end

        --- Writes a value by dot-separated path, emits "config:changed", and optionally auto-saves.
        --- @param path string
        --- @param value any
        --- @param opts table|nil { silent, noSave }
        --- @return boolean, string|nil
        function Config:set(path, value, opts)
            opts = opts or {}
            if type(path) ~= "string" or path == "" then
                return false, "Config path must be a non-empty string"
            end

            local parts = splitPath(path)
            if #parts == 0 then
                return false, "Invalid config path"
            end

            local node = self._data
            for i = 1, #parts - 1 do
                local key = parts[i]
                if type(node[key]) ~= "table" then
                    node[key] = {}
                end
                node = node[key]
            end

            local leaf = parts[#parts]
            local oldValue = node[leaf]
            if type(oldValue) == "table" then
                oldValue = Config.deepCopy(oldValue)
            end
            node[leaf] = Config.deepCopy(value)

            if not opts.silent and self._eventBus then
                self._eventBus:emit("config:changed", {
                    path = path,
                    oldValue = oldValue,
                    newValue = Config.deepCopy(value),
                    profile = self._profileName,
                })
            end

            if not opts.noSave and self:get("general.autoSave", true) then
                self:saveProfile(self._profileName)
            end

            return true, nil
        end

        --- Resets active configuration to schema defaults.
        --- @param opts table|nil { noSave }
        function Config:resetToDefaults(opts)
            opts = opts or {}
            self._data = Config.deepCopy(self._schema)
            self._data.general.activeProfile = self._profileName

            if self._eventBus then
                self._eventBus:emit("config:reset", {
                    profile = self._profileName,
                })
            end

            if not opts.noSave and self:get("general.autoSave", true) then
                self:saveProfile(self._profileName)
            end
        end

        --- Saves the active configuration to profiles/<name>.json.
        --- @param name string|nil
        --- @return boolean, string|nil
        function Config:saveProfile(name)
            local targetName = name or self._profileName
            local validName, err = validateProfileName(targetName)
            if not validName then
                return false, err
            end

            self._env.FS.makeFolder(Config.PROFILES_DIR)
            local payload = Config.deepCopy(self._data)
            if type(payload.general) == "table" then
                payload.general.activeProfile = validName
            end

            local encoded, encErr = self._env.JSON.encode(payload)
            if not encoded then
                if self._logger then
                    self._logger:error("Config", "Failed to encode profile '%s': %s", validName, tostring(encErr))
                end
                return false, encErr
            end

            local ok, writeErr = self._env.FS.writeFile(profilePath(validName), encoded)
            if not ok then
                if self._logger then
                    self._logger:error("Config", "Failed to write profile '%s': %s", validName, tostring(writeErr))
                end
                return false, writeErr
            end

            if self._eventBus then
                self._eventBus:emit("config:saved", { profile = validName })
            end

            return true, nil
        end

        --- Loads a profile from profiles/<name>.json, deep-merging with defaults and recovering on corrupt JSON.
        --- @param name string|nil
        --- @return boolean, table|string
        function Config:loadProfile(name)
            local targetName = name or Config.DEFAULT_PROFILE
            local validName, err = validateProfileName(targetName)
            if not validName then
                return false, err
            end

            self._profileName = validName
            local filePath = profilePath(validName)
            local info = {
                profile = validName,
                created = false,
                recovered = false,
                error = nil,
            }

            if not self._env.FS.isFile(filePath) then
                self._data = Config.deepCopy(self._schema)
                self._data.general.activeProfile = validName
                info.created = true
                if self._logger then
                    self._logger:info("Config", "Profile '%s' not found; initialized defaults.", validName)
                end
                if self:get("general.autoSave", true) then
                    self:saveProfile(validName)
                end
                if self._eventBus then
                    self._eventBus:emit("config:loaded", info)
                end
                return true, info
            end

            local raw, readErr = self._env.FS.readFile(filePath)
            if not raw then
                self._data = Config.deepCopy(self._schema)
                self._data.general.activeProfile = validName
                info.recovered = true
                info.error = readErr
                if self._logger then
                    self._logger:warn("Config", "Unable to read profile '%s' (%s); restored defaults.", validName, tostring(readErr))
                end
                if self._eventBus then
                    self._eventBus:emit("config:recovered", info)
                end
                return true, info
            end

            local decoded, decErr = self._env.JSON.decode(raw)
            if type(decoded) ~= "table" then
                self._data = Config.deepCopy(self._schema)
                self._data.general.activeProfile = validName
                info.recovered = true
                info.error = decErr or "Root JSON value is not an object"
                if self._logger then
                    self._logger:warn("Config", "Corrupted JSON in profile '%s' (%s); recovered with defaults.", validName, tostring(info.error))
                end
                if self:get("general.autoSave", true) then
                    self:saveProfile(validName)
                end
                if self._eventBus then
                    self._eventBus:emit("config:recovered", info)
                end
                if self._eventBus then
                    self._eventBus:emit("config:loaded", info)
                end
                return true, info
            end

            self._data = Config.deepMerge(self._schema, decoded)
            self._data.general.activeProfile = validName

            if self._logger then
                self._logger:info("Config", "Loaded profile '%s'.", validName)
            end
            if self._eventBus then
                self._eventBus:emit("config:loaded", info)
            end

            return true, info
        end

        --- Deletes a saved profile (default profile is protected).
        --- @param name string
        --- @return boolean, string|nil
        function Config:deleteProfile(name)
            local validName, err = validateProfileName(name)
            if not validName then
                return false, err
            end
            if validName == Config.DEFAULT_PROFILE then
                return false, "Cannot delete the default profile"
            end

            local ok, delErr = self._env.FS.deleteFile(profilePath(validName))
            if not ok then
                return false, delErr
            end

            if self._profileName == validName then
                self:loadProfile(Config.DEFAULT_PROFILE)
            end

            if self._eventBus then
                self._eventBus:emit("config:deleted", { profile = validName })
            end

            return true, nil
        end

        --- Lists all saved profile names in sorted order.
        --- @return table
        function Config:listProfiles()
            local files = self._env.FS.listFiles(Config.PROFILES_DIR)
            local profiles = {}
            for i = 1, #files do
                local name = files[i]:match("([^/]+)%.json$")
                if name then
                    profiles[#profiles + 1] = name
                end
            end
            table.sort(profiles)
            return profiles
        end

        return Config
    end

    -- Module: core/env
    __MODULES["core/env"] = function(Import)
        --- Executor environment compatibility & fallback layer.
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Env = {}

        Env.INSTANCE_KEY = "__SKIBI_DEFENSE_INSTANCE"
        Env.FS_ROOT = "SkibiDefense"

        local unpackFn = table.unpack or unpack

        --------------------------------------------------------------------------------
        -- Global Environment & Singleton Helpers
        --------------------------------------------------------------------------------

        --- Returns executor global environment (getgenv) or falls back to _G.
        --- @return table
        function Env.GetGlobalEnv()
            if type(getgenv) == "function" then
                local ok, genv = pcall(getgenv)
                if ok and type(genv) == "table" then
                    return genv
                end
            end
            return _G
        end

        --- Returns the currently registered script instance, if any.
        --- @return table|nil
        function Env.GetInstance()
            local genv = Env.GetGlobalEnv()
            return genv[Env.INSTANCE_KEY]
        end

        --- Registers the active script instance in the global environment.
        --- @param instance table|nil
        function Env.SetInstance(instance)
            local genv = Env.GetGlobalEnv()
            genv[Env.INSTANCE_KEY] = instance
        end

        --- Clears the global instance slot if it matches expectedInstance (or unconditionally if nil).
        --- @param expectedInstance table|nil
        function Env.ClearInstance(expectedInstance)
            local genv = Env.GetGlobalEnv()
            if expectedInstance == nil or genv[Env.INSTANCE_KEY] == expectedInstance then
                genv[Env.INSTANCE_KEY] = nil
            end
        end

        --------------------------------------------------------------------------------
        -- Safe Roblox Service Accessors
        --------------------------------------------------------------------------------

        --- Safely retrieves a Roblox service via game:GetService.
        --- @param serviceName string
        --- @return any|nil
        function Env.GetService(serviceName)
            if type(game) ~= "userdata" and type(game) ~= "table" then
                return nil
            end
            local ok, service = pcall(function()
                return game:GetService(serviceName)
            end)
            if ok then
                return service
            end
            return nil
        end

        --- Safely retrieves game.PlaceId (returns 0 outside Roblox).
        --- @return number
        function Env.GetPlaceId()
            if type(game) ~= "userdata" and type(game) ~= "table" then
                return 0
            end
            local ok, placeId = pcall(function()
                return game.PlaceId
            end)
            if ok and type(placeId) == "number" then
                return placeId
            end
            return 0
        end

        --------------------------------------------------------------------------------
        -- Capability Probing
        --------------------------------------------------------------------------------

        local function hasGlobalFunction(name)
            local genv = Env.GetGlobalEnv()
            if type(genv[name]) == "function" then
                return true
            end
            if type(_G[name]) == "function" then
                return true
            end
            return false
        end

        local function getGlobalFunction(name)
            local genv = Env.GetGlobalEnv()
            if type(genv[name]) == "function" then
                return genv[name]
            end
            if type(_G[name]) == "function" then
                return _G[name]
            end
            return nil
        end

        local function getHttpRequestFunction()
            local genv = Env.GetGlobalEnv()
            local sources = { genv, _G }
            for i = 1, #sources do
                local src = sources[i]
                if type(src) == "table" then
                    if type(src.request) == "function" then
                        return src.request
                    end
                    if type(src.http_request) == "function" then
                        return src.http_request
                    end
                    if type(src.syn) == "table" and type(src.syn.request) == "function" then
                        return src.syn.request
                    end
                    if type(src.fluxus) == "table" and type(src.fluxus.request) == "function" then
                        return src.fluxus.request
                    end
                    if type(src.http) == "table" and type(src.http.request) == "function" then
                        return src.http.request
                    end
                end
            end
            return nil
        end

        --- Executes an HTTP request via the executor's available request function.
        --- Gracefully returns (false, "http request not supported") when unavailable.
        --- @param reqTable table { Url, Method, Headers, Body }
        --- @return boolean, any
        function Env.HttpRequest(reqTable)
            if type(reqTable) ~= "table" then
                return false, "reqTable must be a table"
            end
            local fn = getHttpRequestFunction()
            if type(fn) ~= "function" then
                return false, "http request not supported"
            end

            local payload = {}
            for k, v in pairs(reqTable) do
                payload[k] = v
            end
            if payload.Url == nil and type(payload.url) == "string" then
                payload.Url = payload.url
            end
            if payload.Method == nil and type(payload.method) == "string" then
                payload.Method = payload.method
            end
            if payload.Headers == nil and type(payload.headers) == "table" then
                payload.Headers = payload.headers
            end
            if payload.Body == nil and payload.body ~= nil then
                payload.Body = payload.body
            end
            if type(payload.Url) ~= "string" or payload.Url == "" then
                return false, "Url must be a non-empty string"
            end

            local ok, res = pcall(fn, payload)
            if not ok then
                return false, tostring(res)
            end
            return true, res
        end

        local function getClipboardFunction()
            local genv = Env.GetGlobalEnv()
            local sources = { genv, _G }
            for i = 1, #sources do
                local src = sources[i]
                if type(src) == "table" then
                    if type(src.setclipboard) == "function" then
                        return src.setclipboard
                    end
                    if type(src.toclipboard) == "function" then
                        return src.toclipboard
                    end
                end
            end
            return nil
        end

        --- Copies text to the system clipboard using the executor's clipboard API.
        --- Gracefully returns (false, "clipboard not supported") when unavailable.
        --- @param text string
        --- @return boolean, string|nil
        function Env.SetClipboard(text)
            local fn = getClipboardFunction()
            if type(fn) ~= "function" then
                return false, "clipboard not supported"
            end
            local ok, err = pcall(fn, tostring(text or ""))
            if not ok then
                return false, tostring(err)
            end
            return true, nil
        end

        --- Safely resolves the best available GUI container parent in priority order:
        --- gethui() -> CoreGui -> LocalPlayer.PlayerGui -> nil.
        --- @return any|nil
        function Env.GetSecureGuiParent()
            local gethuiFn = getGlobalFunction("gethui")
            if type(gethuiFn) == "function" then
                local ok, container = pcall(gethuiFn)
                if ok and container ~= nil then
                    return container
                end
            end

            local coreGui = Env.GetService("CoreGui")
            if coreGui ~= nil then
                local ok = pcall(function()
                    return coreGui.Name
                end)
                if ok then
                    return coreGui
                end
            end

            local players = Env.GetService("Players")
            if players ~= nil then
                local okLp, lp = pcall(function()
                    return players.LocalPlayer
                end)
                if okLp and lp ~= nil then
                    local okPg, pg = pcall(function()
                        if type(lp.FindFirstChild) == "function" then
                            local found = lp:FindFirstChild("PlayerGui")
                            if found ~= nil then
                                return found
                            end
                        end
                        return lp.PlayerGui
                    end)
                    if okPg and pg ~= nil then
                        return pg
                    end
                end
            end

            return nil
        end

        --- Probes executor and Roblox service capabilities and populates Env.Capabilities.
        --- @return table
        function Env.ProbeCapabilities()
            local hasGetgenv = type(getgenv) == "function"
            local hasFs = hasGlobalFunction("isfolder")
                and hasGlobalFunction("makefolder")
                and hasGlobalFunction("isfile")
                and hasGlobalFunction("readfile")
                and hasGlobalFunction("writefile")
                and hasGlobalFunction("delfile")
                and hasGlobalFunction("listfiles")

            local httpService = Env.GetService("HttpService")
            local hasHttpJson = false
            if httpService ~= nil then
                local ok = pcall(function()
                    return type(httpService.JSONEncode) == "function" and type(httpService.JSONDecode) == "function"
                end)
                hasHttpJson = ok
            end

            local hasTask = type(task) == "table" and type(task.spawn) == "function"

            Env.Capabilities = {
                getgenv = hasGetgenv,
                gethui = hasGlobalFunction("gethui"),
                clipboard = getClipboardFunction() ~= nil,
                filesystem = hasFs,
                httpService = hasHttpJson,
                httpRequest = getHttpRequestFunction() ~= nil,
                virtualInputManager = Env.GetService("VirtualInputManager") ~= nil,
                virtualUser = Env.GetService("VirtualUser") ~= nil,
                firesignal = hasGlobalFunction("firesignal"),
                hookmetamethod = hasGlobalFunction("hookmetamethod"),
                taskLibrary = hasTask,
            }
            return Env.Capabilities
        end

        --------------------------------------------------------------------------------
        -- Task / Scheduler Compatibility Wrapper
        --------------------------------------------------------------------------------

        Env.Task = {}

        function Env.Task.spawn(fn, ...)
            if type(task) == "table" and type(task.spawn) == "function" then
                return task.spawn(fn, ...)
            end
            local co = coroutine.create(fn)
            local ok, err = coroutine.resume(co, ...)
            if not ok then
                error(err, 0)
            end
            return co
        end

        function Env.Task.defer(fn, ...)
            if type(task) == "table" and type(task.defer) == "function" then
                return task.defer(fn, ...)
            end
            return Env.Task.spawn(fn, ...)
        end

        function Env.Task.delay(seconds, fn, ...)
            if type(task) == "table" and type(task.delay) == "function" then
                return task.delay(seconds, fn, ...)
            end
            local args = { n = select("#", ...), ... }
            return Env.Task.spawn(function()
                Env.Task.wait(seconds)
                fn(unpackFn(args, 1, args.n))
            end)
        end

        function Env.Task.wait(seconds)
            if type(task) == "table" and type(task.wait) == "function" then
                return task.wait(seconds)
            end
            if type(wait) == "function" then
                return wait(seconds)
            end
            return seconds or 0
        end

        function Env.Task.cancel(handle)
            if handle == nil then
                return false
            end
            if type(handle) == "table" and type(handle.cancel) == "function" then
                pcall(handle.cancel, handle)
                return true
            end
            if type(task) == "table" and type(task.cancel) == "function" then
                local ok = pcall(task.cancel, handle)
                return ok
            end
            return false
        end

        --------------------------------------------------------------------------------
        -- Filesystem Abstraction with Memory Fallback
        --------------------------------------------------------------------------------

        local memoryFolders = {}
        local memoryFiles = {}
        local forceMemoryFS = false

        local function initMemoryRoot()
            memoryFolders[Env.FS_ROOT] = true
        end

        initMemoryRoot()

        local function normalizePath(relPath)
            if type(relPath) ~= "string" then
                return nil, "path must be a string"
            end
            local cleaned = relPath:gsub("\\", "/")
            cleaned = cleaned:gsub("^/+", ""):gsub("/+$", "")
            if cleaned == "" then
                return Env.FS_ROOT, nil
            end

            local segments = {}
            for seg in cleaned:gmatch("[^/]+") do
                if seg == ".." then
                    return nil, "path traversal ('..') is not allowed"
                elseif seg ~= "." then
                    segments[#segments + 1] = seg
                end
            end

            if #segments == 0 then
                return Env.FS_ROOT, nil
            end

            if segments[1] == Env.FS_ROOT then
                return table.concat(segments, "/"), nil
            end
            return Env.FS_ROOT .. "/" .. table.concat(segments, "/"), nil
        end

        local function parentDir(fullPath)
            return fullPath:match("^(.*)/[^/]+$")
        end

        local function ensureMemoryFolders(folderPath)
            local acc = nil
            for seg in folderPath:gmatch("[^/]+") do
                if acc == nil then
                    acc = seg
                else
                    acc = acc .. "/" .. seg
                end
                memoryFolders[acc] = true
            end
        end

        local function shouldUseMemoryFS()
            if forceMemoryFS then
                return true
            end
            if not Env.Capabilities then
                Env.ProbeCapabilities()
            end
            return not Env.Capabilities.filesystem
        end

        Env.FS = {
            isFallback = false,
            fallbackWarning = nil,
        }

        local function syncFSMode()
            local fallback = shouldUseMemoryFS()
            Env.FS.isFallback = fallback
            if fallback then
                Env.FS.fallbackWarning = "Executor filesystem APIs unavailable; using in-memory virtual storage (data will not persist across sessions)."
            else
                Env.FS.fallbackWarning = nil
            end
            return fallback
        end

        --- Forces memory filesystem mode (primarily for testing).
        --- @param enabled boolean
        function Env.SetMemoryFS(enabled)
            forceMemoryFS = enabled and true or false
            syncFSMode()
        end

        --- Clears all data in the in-memory virtual filesystem.
        function Env.FS.resetMemory()
            memoryFolders = {}
            memoryFiles = {}
            initMemoryRoot()
        end

        function Env.FS.isFolder(relPath)
            local fullPath, err = normalizePath(relPath or "")
            if not fullPath then
                return false, err
            end
            if syncFSMode() then
                return memoryFolders[fullPath] == true
            end
            local fn = getGlobalFunction("isfolder")
            local ok, res = pcall(fn, fullPath)
            return ok and res == true
        end

        function Env.FS.makeFolder(relPath)
            local fullPath, err = normalizePath(relPath or "")
            if not fullPath then
                return false, err
            end
            if syncFSMode() then
                ensureMemoryFolders(fullPath)
                return true
            end
            local isFolderFn = getGlobalFunction("isfolder")
            local makeFolderFn = getGlobalFunction("makefolder")
            local acc = nil
            for seg in fullPath:gmatch("[^/]+") do
                if acc == nil then
                    acc = seg
                else
                    acc = acc .. "/" .. seg
                end
                local okCheck, exists = pcall(isFolderFn, acc)
                if not okCheck or not exists then
                    local okMake, makeErr = pcall(makeFolderFn, acc)
                    if not okMake then
                        return false, tostring(makeErr)
                    end
                end
            end
            return true
        end

        function Env.FS.isFile(relPath)
            local fullPath, err = normalizePath(relPath)
            if not fullPath then
                return false, err
            end
            if syncFSMode() then
                return memoryFiles[fullPath] ~= nil
            end
            local fn = getGlobalFunction("isfile")
            local ok, res = pcall(fn, fullPath)
            return ok and res == true
        end

        function Env.FS.readFile(relPath)
            local fullPath, err = normalizePath(relPath)
            if not fullPath then
                return nil, err
            end
            if syncFSMode() then
                local content = memoryFiles[fullPath]
                if content == nil then
                    return nil, "file not found: " .. fullPath
                end
                return content, nil
            end
            if not Env.FS.isFile(relPath) then
                return nil, "file not found: " .. fullPath
            end
            local fn = getGlobalFunction("readfile")
            local ok, content = pcall(fn, fullPath)
            if not ok then
                return nil, tostring(content)
            end
            return content, nil
        end

        function Env.FS.writeFile(relPath, content)
            local fullPath, err = normalizePath(relPath)
            if not fullPath then
                return false, err
            end
            if type(content) ~= "string" then
                content = tostring(content)
            end
            local dir = parentDir(fullPath)
            if dir then
                local okDir, dirErr = Env.FS.makeFolder(dir)
                if not okDir then
                    return false, dirErr
                end
            end
            if syncFSMode() then
                memoryFiles[fullPath] = content
                return true, nil
            end
            local fn = getGlobalFunction("writefile")
            local ok, writeErr = pcall(fn, fullPath, content)
            if not ok then
                return false, tostring(writeErr)
            end
            return true, nil
        end

        function Env.FS.deleteFile(relPath)
            local fullPath, err = normalizePath(relPath)
            if not fullPath then
                return false, err
            end
            if syncFSMode() then
                if memoryFiles[fullPath] == nil then
                    return false, "file not found: " .. fullPath
                end
                memoryFiles[fullPath] = nil
                return true, nil
            end
            if not Env.FS.isFile(relPath) then
                return false, "file not found: " .. fullPath
            end
            local fn = getGlobalFunction("delfile")
            local ok, delErr = pcall(fn, fullPath)
            if not ok then
                return false, tostring(delErr)
            end
            return true, nil
        end

        function Env.FS.listFiles(relPath)
            local fullPath, err = normalizePath(relPath or "")
            if not fullPath then
                return {}, err
            end
            if syncFSMode() then
                local results = {}
                local prefix = fullPath .. "/"
                local prefixLen = #prefix
                for path, _ in pairs(memoryFiles) do
                    if path:sub(1, prefixLen) == prefix then
                        local rest = path:sub(prefixLen + 1)
                        if not rest:find("/", 1, true) then
                            results[#results + 1] = path
                        end
                    end
                end
                table.sort(results)
                return results, nil
            end
            if not Env.FS.isFolder(relPath or "") then
                return {}, nil
            end
            local fn = getGlobalFunction("listfiles")
            local ok, list = pcall(fn, fullPath)
            if not ok or type(list) ~= "table" then
                return {}, tostring(list)
            end
            local normalized = {}
            for i = 1, #list do
                normalized[i] = tostring(list[i]):gsub("\\", "/")
            end
            table.sort(normalized)
            return normalized, nil
        end

        --------------------------------------------------------------------------------
        -- Pure Lua JSON Encoder / Decoder + HttpService Bridge
        --------------------------------------------------------------------------------

        Env.JSON = {}

        local escapeMap = {
            ["\\"] = "\\\\",
            ['"'] = '\\"',
            ["\b"] = "\\b",
            ["\f"] = "\\f",
            ["\n"] = "\\n",
            ["\r"] = "\\r",
            ["\t"] = "\\t",
        }

        local function escapeString(str)
            return str:gsub('[%z\1-\31\\"]', function(ch)
                local mapped = escapeMap[ch]
                if mapped then
                    return mapped
                end
                return string.format("\\u%04x", string.byte(ch))
            end)
        end

        local function isArrayTable(tbl)
            local maxIdx = 0
            local count = 0
            for k, _ in pairs(tbl) do
                if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
                    return false, 0
                end
                if k > maxIdx then
                    maxIdx = k
                end
                count = count + 1
            end
            if count == 0 then
                return false, 0
            end
            return maxIdx == count, count
        end

        local function encodeValue(val, stack)
            local t = type(val)
            if val == nil then
                return "null"
            elseif t == "boolean" then
                return val and "true" or "false"
            elseif t == "number" then
                if val ~= val or val == math.huge or val == -math.huge then
                    error("Cannot encode NaN or Infinity to JSON", 0)
                end
                return string.format("%.14g", val)
            elseif t == "string" then
                return '"' .. escapeString(val) .. '"'
            elseif t == "table" then
                if stack[val] then
                    error("Circular reference detected during JSON encoding", 0)
                end
                stack[val] = true
                local isArr, count = isArrayTable(val)
                local parts = {}
                if isArr then
                    for i = 1, count do
                        parts[i] = encodeValue(val[i], stack)
                    end
                    stack[val] = nil
                    return "[" .. table.concat(parts, ",") .. "]"
                else
                    local keys = {}
                    for k, _ in pairs(val) do
                        if type(k) ~= "string" then
                            stack[val] = nil
                            error("JSON object keys must be strings (got " .. type(k) .. ")", 0)
                        end
                        keys[#keys + 1] = k
                    end
                    table.sort(keys)
                    for i = 1, #keys do
                        local k = keys[i]
                        parts[i] = '"' .. escapeString(k) .. '":' .. encodeValue(val[k], stack)
                    end
                    stack[val] = nil
                    return "{" .. table.concat(parts, ",") .. "}"
                end
            else
                error("Unsupported JSON value type: " .. t, 0)
            end
        end

        local function codepointToUtf8(cp)
            if cp <= 0x7F then
                return string.char(cp)
            elseif cp <= 0x7FF then
                local b1 = 0xC0 + math.floor(cp / 0x40)
                local b2 = 0x80 + (cp % 0x40)
                return string.char(b1, b2)
            elseif cp <= 0xFFFF then
                local b1 = 0xE0 + math.floor(cp / 0x1000)
                local b2 = 0x80 + (math.floor(cp / 0x40) % 0x40)
                local b3 = 0x80 + (cp % 0x40)
                return string.char(b1, b2, b3)
            elseif cp <= 0x10FFFF then
                local b1 = 0xF0 + math.floor(cp / 0x40000)
                local b2 = 0x80 + (math.floor(cp / 0x1000) % 0x40)
                local b3 = 0x80 + (math.floor(cp / 0x40) % 0x40)
                local b4 = 0x80 + (cp % 0x40)
                return string.char(b1, b2, b3, b4)
            end
            return "?"
        end

        local function decodePureInternal(str)
            if type(str) ~= "string" then
                error("Expected JSON string, got " .. type(str), 0)
            end

            local len = #str
            local pos = 1

            local function skipWhitespace()
                while pos <= len do
                    local b = string.byte(str, pos)
                    if b == 32 or b == 9 or b == 10 or b == 13 then
                        pos = pos + 1
                    else
                        break
                    end
                end
            end

            local parseValue

            local function parseString()
                pos = pos + 1 -- skip opening quote
                local chunks = {}
                local startPos = pos
                while pos <= len do
                    local b = string.byte(str, pos)
                    if b == 34 then -- '"'
                        if pos > startPos then
                            chunks[#chunks + 1] = str:sub(startPos, pos - 1)
                        end
                        pos = pos + 1
                        return table.concat(chunks)
                    elseif b == 92 then -- '\'
                        if pos > startPos then
                            chunks[#chunks + 1] = str:sub(startPos, pos - 1)
                        end
                        pos = pos + 1
                        if pos > len then
                            error("Unterminated escape sequence in JSON string", 0)
                        end
                        local esc = str:sub(pos, pos)
                        if esc == '"' or esc == "\\" or esc == "/" then
                            chunks[#chunks + 1] = esc
                            pos = pos + 1
                        elseif esc == "b" then
                            chunks[#chunks + 1] = "\b"
                            pos = pos + 1
                        elseif esc == "f" then
                            chunks[#chunks + 1] = "\f"
                            pos = pos + 1
                        elseif esc == "n" then
                            chunks[#chunks + 1] = "\n"
                            pos = pos + 1
                        elseif esc == "r" then
                            chunks[#chunks + 1] = "\r"
                            pos = pos + 1
                        elseif esc == "t" then
                            chunks[#chunks + 1] = "\t"
                            pos = pos + 1
                        elseif esc == "u" then
                            local hex = str:sub(pos + 1, pos + 4)
                            if #hex < 4 or not hex:match("^[0-9a-fA-F]+$") then
                                error("Invalid unicode escape in JSON string at position " .. pos, 0)
                            end
                            local cp = tonumber(hex, 16)
                            pos = pos + 5
                            -- Handle UTF-16 surrogate pair
                            if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos, pos + 1) == "\\u" then
                                local hex2 = str:sub(pos + 2, pos + 5)
                                if #hex2 == 4 and hex2:match("^[0-9a-fA-F]+$") then
                                    local low = tonumber(hex2, 16)
                                    if low >= 0xDC00 and low <= 0xDFFF then
                                        cp = 0x10000 + ((cp - 0xD800) * 0x400) + (low - 0xDC00)
                                        pos = pos + 6
                                    end
                                end
                            end
                            chunks[#chunks + 1] = codepointToUtf8(cp)
                        else
                            error("Invalid escape character '\\" .. esc .. "' at position " .. pos, 0)
                        end
                        startPos = pos
                    elseif b < 32 then
                        error("Unescaped control character in JSON string at position " .. pos, 0)
                    else
                        pos = pos + 1
                    end
                end
                error("Unterminated JSON string", 0)
            end

            local function parseNumber()
                local numStr = str:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
                if not numStr then
                    error("Invalid number at position " .. pos, 0)
                end
                -- Reject leading zeros like 01 or trailing dot like 1.
                if numStr:match("^-?0%d") or numStr:match("%.$") or numStr:match("[eE][+-]?$") then
                    error("Malformed number '" .. numStr .. "' at position " .. pos, 0)
                end
                local num = tonumber(numStr)
                if not num then
                    error("Unable to parse number '" .. numStr .. "' at position " .. pos, 0)
                end
                pos = pos + #numStr
                return num
            end

            local function parseArray()
                pos = pos + 1 -- skip '['
                local arr = {}
                skipWhitespace()
                if pos <= len and str:sub(pos, pos) == "]" then
                    pos = pos + 1
                    return arr
                end
                local idx = 1
                while pos <= len do
                    skipWhitespace()
                    arr[idx] = parseValue()
                    idx = idx + 1
                    skipWhitespace()
                    local ch = str:sub(pos, pos)
                    if ch == "]" then
                        pos = pos + 1
                        return arr
                    elseif ch == "," then
                        pos = pos + 1
                    else
                        error("Expected ',' or ']' in JSON array at position " .. pos, 0)
                    end
                end
                error("Unterminated JSON array", 0)
            end

            local function parseObject()
                pos = pos + 1 -- skip '{'
                local obj = {}
                skipWhitespace()
                if pos <= len and str:sub(pos, pos) == "}" then
                    pos = pos + 1
                    return obj
                end
                while pos <= len do
                    skipWhitespace()
                    if str:sub(pos, pos) ~= '"' then
                        error("Expected string key in JSON object at position " .. pos, 0)
                    end
                    local key = parseString()
                    skipWhitespace()
                    if str:sub(pos, pos) ~= ":" then
                        error("Expected ':' after key in JSON object at position " .. pos, 0)
                    end
                    pos = pos + 1
                    skipWhitespace()
                    obj[key] = parseValue()
                    skipWhitespace()
                    local ch = str:sub(pos, pos)
                    if ch == "}" then
                        pos = pos + 1
                        return obj
                    elseif ch == "," then
                        pos = pos + 1
                    else
                        error("Expected ',' or '}' in JSON object at position " .. pos, 0)
                    end
                end
                error("Unterminated JSON object", 0)
            end

            parseValue = function()
                skipWhitespace()
                if pos > len then
                    error("Unexpected end of JSON input", 0)
                end
                local ch = str:sub(pos, pos)
                if ch == '"' then
                    return parseString()
                elseif ch == "{" then
                    return parseObject()
                elseif ch == "[" then
                    return parseArray()
                elseif ch == "t" then
                    if str:sub(pos, pos + 3) == "true" then
                        pos = pos + 4
                        return true
                    end
                    error("Invalid literal at position " .. pos, 0)
                elseif ch == "f" then
                    if str:sub(pos, pos + 4) == "false" then
                        pos = pos + 5
                        return false
                    end
                    error("Invalid literal at position " .. pos, 0)
                elseif ch == "n" then
                    if str:sub(pos, pos + 3) == "null" then
                        pos = pos + 4
                        return nil
                    end
                    error("Invalid literal at position " .. pos, 0)
                elseif ch == "-" or (ch >= "0" and ch <= "9") then
                    return parseNumber()
                else
                    error("Unexpected character '" .. ch .. "' at position " .. pos, 0)
                end
            end

            local result = parseValue()
            skipWhitespace()
            if pos <= len then
                error("Trailing characters in JSON at position " .. pos, 0)
            end
            return result
        end

        --- Pure Lua JSON encoder.
        --- @param value any
        --- @return string|nil, string|nil
        function Env.JSON.encodePure(value)
            local ok, res = pcall(encodeValue, value, {})
            if not ok then
                return nil, tostring(res)
            end
            return res, nil
        end

        --- Pure Lua JSON decoder.
        --- @param str string
        --- @return any, string|nil
        function Env.JSON.decodePure(str)
            local ok, res = pcall(decodePureInternal, str)
            if not ok then
                return nil, tostring(res)
            end
            return res, nil
        end

        --- Encodes value to JSON using HttpService when available, falling back to pure Lua.
        --- @param value any
        --- @return string|nil, string|nil
        function Env.JSON.encode(value)
            local httpService = Env.GetService("HttpService")
            if httpService ~= nil then
                local ok, res = pcall(function()
                    return httpService:JSONEncode(value)
                end)
                if ok and type(res) == "string" then
                    return res, nil
                end
            end
            return Env.JSON.encodePure(value)
        end

        --- Decodes JSON string using HttpService when available, falling back to pure Lua.
        --- @param str string
        --- @return any, string|nil
        function Env.JSON.decode(str)
            local httpService = Env.GetService("HttpService")
            if httpService ~= nil then
                local ok, res = pcall(function()
                    return httpService:JSONDecode(str)
                end)
                if ok then
                    return res, nil
                end
            end
            return Env.JSON.decodePure(str)
        end

        -- Initial probe on module load
        Env.ProbeCapabilities()
        syncFSMode()

        return Env
    end

    -- Module: core/event_bus
    __MODULES["core/event_bus"] = function(Import)
        --- Lightweight pub/sub event bus and unified resource lifecycle manager (Janitor/Maid).
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Env = Import("core/env")

        local EventBus = {}
        EventBus.__index = EventBus

        local Janitor = {}
        Janitor.__index = Janitor

        --------------------------------------------------------------------------------
        -- Resource Cleanup Helper
        --------------------------------------------------------------------------------

        local function cleanupResource(resource, logger)
            if resource == nil then
                return
            end
            local rtype = type(resource)
            local ok, err = true, nil

            if rtype == "function" then
                ok, err = pcall(resource)
            elseif rtype == "table" or rtype == "userdata" then
                if type(resource.Disconnect) == "function" then
                    ok, err = pcall(function() resource:Disconnect() end)
                elseif type(resource.disconnect) == "function" then
                    ok, err = pcall(function() resource:disconnect() end)
                elseif type(resource.stop) == "function" then
                    ok, err = pcall(function() resource:stop() end)
                elseif type(resource.cancel) == "function" then
                    ok, err = pcall(function() resource:cancel() end)
                elseif type(resource.Destroy) == "function" then
                    ok, err = pcall(function() resource:Destroy() end)
                elseif type(resource.destroy) == "function" then
                    ok, err = pcall(function() resource:destroy() end)
                end
            elseif rtype == "thread" then
                Env.Task.cancel(resource)
            end

            if not ok and logger then
                logger:error("Janitor", "Cleanup error: %s", tostring(err))
            end
        end

        --------------------------------------------------------------------------------
        -- Janitor (Standalone Resource Scope)
        --------------------------------------------------------------------------------

        function Janitor.new(logger)
            return setmetatable({
                _logger = logger,
                _destroyed = false,
                _order = {},
                _named = {},
                _nextAnonId = 1,
            }, Janitor)
        end

        function Janitor:isDestroyed()
            return self._destroyed
        end

        function Janitor:getCount()
            local count = 0
            for _ in pairs(self._named) do
                count = count + 1
            end
            return count
        end

        function Janitor:add(resource, name)
            if resource == nil then
                return nil
            end
            if self._destroyed then
                cleanupResource(resource, self._logger)
                return nil
            end

            local key = name
            if key == nil then
                key = "__anon_" .. tostring(self._nextAnonId)
                self._nextAnonId = self._nextAnonId + 1
            elseif self._named[key] ~= nil then
                -- Replace existing named resource cleanly
                cleanupResource(self._named[key], self._logger)
                self._named[key] = nil
            end

            self._named[key] = resource
            self._order[#self._order + 1] = key
            return resource
        end

        function Janitor:addConnection(conn, name)
            return self:add(conn, name)
        end

        function Janitor:addTask(taskHandle, name)
            return self:add(taskHandle, name)
        end

        function Janitor:addCleanup(fn, name)
            assert(type(fn) == "function", "Janitor:addCleanup expects a function")
            return self:add(fn, name)
        end

        --- Starts a managed background loop that stops cleanly on destroy().
        --- @param intervalSec number
        --- @param fn function
        --- @param name string|nil
        --- @return table controller { stop, isRunning }
        function Janitor:startLoop(intervalSec, fn, name)
            assert(type(fn) == "function", "Janitor:startLoop expects a function")
            local interval = (type(intervalSec) == "number" and intervalSec >= 0) and intervalSec or 0.1

            local running = not self._destroyed
            local handle = nil

            local controller = {
                isRunning = function()
                    return running
                end,
                stop = function()
                    if not running then
                        return
                    end
                    running = false
                    if handle ~= nil then
                        Env.Task.cancel(handle)
                        handle = nil
                    end
                end,
            }

            if self._destroyed then
                return controller
            end

            self:add(controller, name)

            handle = Env.Task.spawn(function()
                while running and not self._destroyed do
                    local ok, err = pcall(fn)
                    if not ok and self._logger then
                        self._logger:error("EventBus", "Loop error (%s): %s", tostring(name or "anon"), tostring(err))
                    end
                    if not running or self._destroyed then
                        break
                    end
                    Env.Task.wait(interval)
                end
                running = false
            end)

            return controller
        end

        function Janitor:remove(name)
            if name == nil then
                return false
            end
            local res = self._named[name]
            if res == nil then
                return false
            end
            self._named[name] = nil
            cleanupResource(res, self._logger)
            return true
        end

        function Janitor:destroy()
            if self._destroyed then
                return
            end
            self._destroyed = true

            -- Clean up in reverse LIFO order
            for i = #self._order, 1, -1 do
                local key = self._order[i]
                local res = self._named[key]
                if res ~= nil then
                    self._named[key] = nil
                    cleanupResource(res, self._logger)
                end
            end

            self._order = {}
            self._named = {}
        end

        --------------------------------------------------------------------------------
        -- EventBus (Pub/Sub + Built-in Janitor)
        --------------------------------------------------------------------------------

        function EventBus.newJanitor(logger)
            return Janitor.new(logger)
        end

        --- Creates a new EventBus instance with integrated lifecycle management.
        --- @param logger table|nil
        --- @return table
        function EventBus.new(logger)
            local self = setmetatable({
                _logger = logger,
                _listeners = {},
                _nextListenerId = 1,
                _janitor = Janitor.new(logger),
                _destroyed = false,
            }, EventBus)
            return self
        end

        --- Subscribes to an event. Returns a handle with :Disconnect() and callable unsubscribe.
        --- @param eventName string
        --- @param callback function
        --- @return table handle
        function EventBus:on(eventName, callback)
            assert(type(eventName) == "string" and eventName ~= "", "EventBus:on expects a non-empty eventName")
            assert(type(callback) == "function", "EventBus:on expects a function")

            local handle = {
                Connected = false,
                Disconnect = function() end,
            }

            if self._destroyed then
                return handle
            end

            local bucket = self._listeners[eventName]
            if not bucket then
                bucket = {}
                self._listeners[eventName] = bucket
            end

            local id = self._nextListenerId
            self._nextListenerId = id + 1

            local record = {
                id = id,
                callback = callback,
                once = false,
                active = true,
            }
            bucket[id] = record

            handle.Connected = true
            handle._id = id
            handle._eventName = eventName
            handle.Disconnect = function()
                if record.active then
                    record.active = false
                    handle.Connected = false
                    local b = self._listeners[eventName]
                    if b then
                        b[id] = nil
                    end
                end
            end

            return handle
        end

        --- Subscribes to an event for a single emission only.
        --- @param eventName string
        --- @param callback function
        --- @return table handle
        function EventBus:once(eventName, callback)
            assert(type(eventName) == "string" and eventName ~= "", "EventBus:once expects a non-empty eventName")
            assert(type(callback) == "function", "EventBus:once expects a function")

            local handle
            handle = self:on(eventName, function(...)
                handle:Disconnect()
                callback(...)
            end)
            return handle
        end

        --- Unsubscribes by handle or callback function.
        --- @param eventName string
        --- @param target table|function
        function EventBus:off(eventName, target)
            if type(target) == "table" and type(target.Disconnect) == "function" then
                target:Disconnect()
                return
            end
            local bucket = self._listeners[eventName]
            if not bucket then
                return
            end
            if type(target) == "function" then
                for id, rec in pairs(bucket) do
                    if rec.callback == target then
                        rec.active = false
                        bucket[id] = nil
                    end
                end
            end
        end

        --- Emits an event to all active subscribers.
        --- @param eventName string
        function EventBus:emit(eventName, ...)
            if self._destroyed then
                return 0
            end
            local bucket = self._listeners[eventName]
            if not bucket then
                return 0
            end

            -- Snapshot in deterministic registration order
            local snapshot = {}
            for _, rec in pairs(bucket) do
                if rec.active then
                    snapshot[#snapshot + 1] = rec
                end
            end
            table.sort(snapshot, function(a, b)
                return a.id < b.id
            end)

            local invoked = 0
            for i = 1, #snapshot do
                local rec = snapshot[i]
                if rec.active and not self._destroyed then
                    invoked = invoked + 1
                    local ok, err = pcall(rec.callback, ...)
                    if not ok and self._logger then
                        self._logger:error("EventBus", "Listener error on '%s': %s", tostring(eventName), tostring(err))
                    end
                end
            end
            return invoked
        end

        --- Returns the number of active listeners for eventName (or all events if nil).
        --- @param eventName string|nil
        --- @return number
        function EventBus:listenerCount(eventName)
            if eventName ~= nil then
                local bucket = self._listeners[eventName]
                if not bucket then
                    return 0
                end
                local c = 0
                for _, rec in pairs(bucket) do
                    if rec.active then
                        c = c + 1
                    end
                end
                return c
            end
            local total = 0
            for _, bucket in pairs(self._listeners) do
                for _, rec in pairs(bucket) do
                    if rec.active then
                        total = total + 1
                    end
                end
            end
            return total
        end

        --- Clears listeners for a specific event, or all events if eventName is nil.
        --- @param eventName string|nil
        function EventBus:clearListeners(eventName)
            if eventName ~= nil then
                local bucket = self._listeners[eventName]
                if bucket then
                    for _, rec in pairs(bucket) do
                        rec.active = false
                    end
                    self._listeners[eventName] = nil
                end
            else
                for _, bucket in pairs(self._listeners) do
                    for _, rec in pairs(bucket) do
                        rec.active = false
                    end
                end
                self._listeners = {}
            end
        end

        -- Forward Janitor lifecycle methods directly on EventBus
        function EventBus:add(resource, name)
            return self._janitor:add(resource, name)
        end

        function EventBus:addConnection(conn, name)
            return self._janitor:addConnection(conn, name)
        end

        function EventBus:addTask(taskHandle, name)
            return self._janitor:addTask(taskHandle, name)
        end

        function EventBus:addCleanup(fn, name)
            return self._janitor:addCleanup(fn, name)
        end

        function EventBus:startLoop(intervalSec, fn, name)
            return self._janitor:startLoop(intervalSec, fn, name)
        end

        function EventBus:removeResource(name)
            return self._janitor:remove(name)
        end

        function EventBus:getResourceCount()
            return self._janitor:getCount()
        end

        function EventBus:isDestroyed()
            return self._destroyed
        end

        --- Cleanly tears down all managed connections, loops, cleanups, and event listeners.
        function EventBus:destroy()
            if self._destroyed then
                return
            end
            self._destroyed = true
            self:clearListeners()
            self._janitor:destroy()
        end

        return EventBus
    end

    -- Module: core/logger
    __MODULES["core/logger"] = function(Import)
        --- Leveled logger with fixed-capacity ring buffer and subscriber callbacks.
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Logger = {}
        Logger.__index = Logger

        Logger.Levels = {
            DEBUG = 1,
            INFO = 2,
            WARN = 3,
            ERROR = 4,
        }

        local LEVEL_NAMES = {
            [1] = "DEBUG",
            [2] = "INFO",
            [3] = "WARN",
            [4] = "ERROR",
        }

        local function normalizeLevel(level)
            if type(level) == "number" then
                if LEVEL_NAMES[level] then
                    return level, LEVEL_NAMES[level]
                end
                return Logger.Levels.INFO, "INFO"
            elseif type(level) == "string" then
                local upper = string.upper(level)
                local num = Logger.Levels[upper]
                if num then
                    return num, upper
                end
            end
            return Logger.Levels.INFO, "INFO"
        end

        local function formatTimestamp(epochSeconds)
            if type(os) == "table" and type(os.date) == "function" then
                local ok, formatted = pcall(os.date, "%H:%M:%S", epochSeconds)
                if ok and type(formatted) == "string" then
                    return formatted
                end
            end
            return tostring(epochSeconds or 0)
        end

        --- Formats a structured log entry into a human-readable line.
        --- @param entry table
        --- @return string
        function Logger.formatEntry(entry)
            local ts = formatTimestamp(entry.time)
            local tag = entry.tag and tostring(entry.tag) or "App"
            local lvl = entry.level or "INFO"
            local msg = entry.message ~= nil and tostring(entry.message) or ""
            return string.format("[%s][%s][%s] %s", ts, lvl, tag, msg)
        end

        --- Creates a new Logger instance.
        --- @param opts table|nil { minLevel, maxEntries, sink, silent }
        --- @return table
        function Logger.new(opts)
            opts = opts or {}
            local minNum, _ = normalizeLevel(opts.minLevel or "INFO")
            local maxEntries = opts.maxEntries or 200
            if type(maxEntries) ~= "number" or maxEntries < 1 then
                maxEntries = 200
            end

            local self = setmetatable({
                _minLevel = minNum,
                _maxEntries = math.floor(maxEntries),
                _buffer = {},
                _head = 1,
                _count = 0,
                _subscribers = {},
                _nextSubId = 1,
                _silent = opts.silent == true,
                _sink = opts.sink,
            }, Logger)

            return self
        end

        --- Sets the minimum log level (e.g., "DEBUG", "INFO", "WARN", "ERROR" or 1..4).
        --- @param level string|number
        function Logger:setLevel(level)
            local num, _ = normalizeLevel(level)
            self._minLevel = num
        end

        --- Gets the current minimum log level name and numeric value.
        --- @return string, number
        function Logger:getLevel()
            return LEVEL_NAMES[self._minLevel] or "INFO", self._minLevel
        end

        --- Returns the current number of entries stored in the ring buffer.
        --- @return number
        function Logger:getCount()
            return self._count
        end

        --- Returns the configured ring buffer capacity.
        --- @return number
        function Logger:getCapacity()
            return self._maxEntries
        end

        --- Clears all entries from the ring buffer.
        function Logger:clear()
            self._buffer = {}
            self._head = 1
            self._count = 0
        end

        --- Registers a callback invoked on every accepted log entry.
        --- @param callback function
        --- @return function unsubscribe
        function Logger:subscribe(callback)
            assert(type(callback) == "function", "Logger:subscribe expects a function")
            local id = self._nextSubId
            self._nextSubId = id + 1
            self._subscribers[id] = callback

            local active = true
            return function()
                if active then
                    active = false
                    self._subscribers[id] = nil
                end
            end
        end

        --- Removes all log subscribers.
        function Logger:clearSubscribers()
            self._subscribers = {}
        end

        local function pushRing(self, entry)
            local cap = self._maxEntries
            if self._count < cap then
                local idx = ((self._head + self._count - 1) % cap) + 1
                self._buffer[idx] = entry
                self._count = self._count + 1
            else
                self._buffer[self._head] = entry
                self._head = (self._head % cap) + 1
            end
        end

        --- Returns entries in chronological order (oldest to newest), with optional filtering.
        --- @param filter table|nil { minLevel, tag, limit }
        --- @return table
        function Logger:getEntries(filter)
            local cap = self._maxEntries
            local out = {}
            local minNum = nil
            local filterTag = nil
            local limit = nil

            if type(filter) == "table" then
                if filter.minLevel ~= nil then
                    minNum = normalizeLevel(filter.minLevel)
                end
                filterTag = filter.tag
                limit = filter.limit
            end

            for i = 0, self._count - 1 do
                local idx = ((self._head + i - 1) % cap) + 1
                local entry = self._buffer[idx]
                if entry then
                    local pass = true
                    if minNum and entry.levelNum < minNum then
                        pass = false
                    end
                    if pass and filterTag and entry.tag ~= filterTag then
                        pass = false
                    end
                    if pass then
                        out[#out + 1] = entry
                    end
                end
            end

            if type(limit) == "number" and limit >= 0 and #out > limit then
                local sliced = {}
                local startIdx = #out - limit + 1
                for i = startIdx, #out do
                    sliced[#sliced + 1] = out[i]
                end
                return sliced
            end

            return out
        end

        --- Logs a message at the given level.
        --- @param level string|number
        --- @param tag string
        --- @param message any
        --- @return table|nil entry
        function Logger:log(level, tag, message, ...)
            local levelNum, levelName = normalizeLevel(level)
            if levelNum < self._minLevel then
                return nil
            end

            local msgStr
            local argCount = select("#", ...)
            if argCount > 0 and type(message) == "string" then
                local ok, formatted = pcall(string.format, message, ...)
                if ok then
                    msgStr = formatted
                else
                    msgStr = message
                end
            else
                msgStr = tostring(message)
            end

            local nowTime = (type(os) == "table" and type(os.time) == "function") and os.time() or 0
            local entry = {
                time = nowTime,
                level = levelName,
                levelNum = levelNum,
                tag = tag or "App",
                message = msgStr,
            }

            pushRing(self, entry)

            if not self._silent then
                local line = Logger.formatEntry(entry)
                if type(self._sink) == "function" then
                    pcall(self._sink, line, entry)
                elseif type(print) == "function" then
                    pcall(print, line)
                end
            end

            -- Snapshot subscribers to allow safe unsubscribe during callback
            local subs = {}
            for _, cb in pairs(self._subscribers) do
                subs[#subs + 1] = cb
            end
            for i = 1, #subs do
                pcall(subs[i], entry)
            end

            return entry
        end

        function Logger:debug(tag, message, ...)
            return self:log(Logger.Levels.DEBUG, tag, message, ...)
        end

        function Logger:info(tag, message, ...)
            return self:log(Logger.Levels.INFO, tag, message, ...)
        end

        function Logger:warn(tag, message, ...)
            return self:log(Logger.Levels.WARN, tag, message, ...)
        end

        function Logger:error(tag, message, ...)
            return self:log(Logger.Levels.ERROR, tag, message, ...)
        end

        return Logger
    end

    -- Module: game/action_bridge
    __MODULES["game/action_bridge"] = function(Import)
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
    end

    -- Module: game/constants
    __MODULES["game/constants"] = function(Import)
        --- Skibi Defense game constants, catalogs, keybinds, and instance path candidates.
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Constants = {}

        --------------------------------------------------------------------------------
        -- Known Skibi Defense PlaceIds
        --------------------------------------------------------------------------------

        Constants.SupportedPlaceIds = {
            [14279693118] = "Skibi Defense Main / Lobby",
            [15444929588] = "Skibi Defense Lobby (Alt)",
            [15860930970] = "Skibi Defense Match",
        }

        --------------------------------------------------------------------------------
        -- Native Keybinds & Target Priority Cycling
        --------------------------------------------------------------------------------

        Constants.Keybinds = {
            TowerSlots = {
                [1] = "One",
                [2] = "Two",
                [3] = "Three",
                [4] = "Four",
                [5] = "Five",
                [6] = "Six",
                [7] = "Seven",
                [8] = "Eight",
                [9] = "Nine",
                [10] = "Zero",
            },
            SlotChars = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" },
            Upgrade = "E",
            Sell = "X",
            CycleTarget = "Q",
            Rotate = "R",
            Pause = "Z",
            ExitControl = "Backspace",
            CancelSelection = "Escape",
            AbilitySlots = {
                [1] = "One",
                [2] = "Two",
                [3] = "Three",
                [4] = "Four",
                [5] = "Five",
            },
        }

        Constants.TargetPriorities = {
            "First",
            "Last",
            "Strongest",
            "Weakest",
            "Closest",
        }

        local PRIORITY_INDEX = {}
        local PRIORITY_LOWER_MAP = {}
        for i = 1, #Constants.TargetPriorities do
            local name = Constants.TargetPriorities[i]
            PRIORITY_INDEX[name] = i
            PRIORITY_LOWER_MAP[string.lower(name)] = name
        end

        --- Normalizes a target priority string (case-insensitive) to canonical casing.
        --- @param priority string|nil
        --- @return string|nil
        function Constants.normalizeTargetPriority(priority)
            if type(priority) ~= "string" then
                return nil
            end
            local trimmed = priority:match("^%s*(.-)%s*$")
            if trimmed == "" then
                return nil
            end
            return PRIORITY_LOWER_MAP[string.lower(trimmed)]
        end

        --- Computes the exact number of Q key presses to cycle from current to target priority.
        --- @param currentPriority string
        --- @param targetPriority string
        --- @return number|nil, string|nil
        function Constants.getPriorityCycleSteps(currentPriority, targetPriority)
            local cur = Constants.normalizeTargetPriority(currentPriority)
            local tgt = Constants.normalizeTargetPriority(targetPriority)
            if not cur then
                return nil, "Invalid current target priority: " .. tostring(currentPriority)
            end
            if not tgt then
                return nil, "Invalid target priority: " .. tostring(targetPriority)
            end
            local count = #Constants.TargetPriorities
            local curIdx = PRIORITY_INDEX[cur]
            local tgtIdx = PRIORITY_INDEX[tgt]
            return (tgtIdx - curIdx) % count, nil
        end

        --------------------------------------------------------------------------------
        -- Boss Catalog & Heuristic Rules
        --------------------------------------------------------------------------------

        Constants.BossConfig = {
            defaultBossHpThreshold = 50000000,
            flyingAltitudeThreshold = 12,
            bossKeywords = {
                "boss",
                "titan",
                "juggernaut",
                "g-toilet",
                "g-man",
                "gman",
                "familiar face",
                "jeffrey",
                "corrupted",
                "overlord",
                "emperor",
                "astro",
            },
        }

        Constants.BossCatalog = {
            ["Scientist Boss Toilet"] = {
                name = "Scientist Boss Toilet",
                isBoss = true,
                isFlying = true,
                offTrack = true,
                canStunTowers = true,
                hasHighShield = false,
                threat = 10,
                aliases = { "Scientist Boss", "Chief Scientist" },
            },
            ["A Familiar Face"] = {
                name = "A Familiar Face",
                isBoss = true,
                isFlying = false,
                offTrack = false,
                canStunTowers = true,
                ignoreStunResist = true,
                hasHighShield = true,
                threat = 10,
                aliases = { "Familiar Face" },
            },
            ["G-Toilet"] = {
                name = "G-Toilet",
                isBoss = true,
                isFlying = true,
                offTrack = false,
                canStunTowers = true,
                hasHighShield = true,
                threat = 9,
                aliases = { "G-Man", "GMan", "G-Toilet Boss" },
            },
            ["Astro Juggernaut"] = {
                name = "Astro Juggernaut",
                isBoss = true,
                isFlying = true,
                offTrack = false,
                canStunTowers = true,
                hasHighShield = true,
                threat = 10,
                aliases = { "CORRUPTED JUGGERNAUT", "Corrupted Juggernaut", "Juggernaut" },
            },
            ["Upgraded Controlled Speaker Titan"] = {
                name = "Upgraded Controlled Speaker Titan",
                isBoss = true,
                isFlying = false,
                offTrack = false,
                canStunTowers = true,
                hasHighShield = false,
                threat = 9,
                aliases = { "Controlled Speaker Titan", "Infected Speaker Titan" },
            },
            ["Jeffrey"] = {
                name = "Jeffrey",
                isBoss = true,
                isFlying = false,
                offTrack = false,
                canStunTowers = true,
                hasHighShield = false,
                threat = 9,
                aliases = {},
            },
            ["Corrupted"] = {
                name = "Corrupted",
                isBoss = true,
                isFlying = false,
                offTrack = false,
                canStunTowers = true,
                hasHighShield = true,
                threat = 8,
                aliases = { "Corrupted Boss" },
            },
        }

        --- Looks up a boss entry in BossCatalog by exact name, alias, or substring.
        --- @param enemyName string|nil
        --- @return table|nil
        function Constants.matchBoss(enemyName)
            if type(enemyName) ~= "string" or enemyName == "" then
                return nil
            end
            local direct = Constants.BossCatalog[enemyName]
            if direct then
                return direct
            end
            local lowerName = string.lower(enemyName)
            for key, info in pairs(Constants.BossCatalog) do
                if string.lower(key) == lowerName then
                    return info
                end
                if type(info.aliases) == "table" then
                    for i = 1, #info.aliases do
                        if string.lower(info.aliases[i]) == lowerName then
                            return info
                        end
                    end
                end
            end
            for key, info in pairs(Constants.BossCatalog) do
                if lowerName:find(string.lower(key), 1, true) then
                    return info
                end
                if type(info.aliases) == "table" then
                    for i = 1, #info.aliases do
                        if lowerName:find(string.lower(info.aliases[i]), 1, true) then
                            return info
                        end
                    end
                end
            end
            return nil
        end

        --- Checks whether an enemy name matches any generic boss keyword.
        --- @param enemyName string|nil
        --- @return boolean
        function Constants.hasBossKeyword(enemyName)
            if type(enemyName) ~= "string" or enemyName == "" then
                return false
            end
            local lowerName = string.lower(enemyName)
            local keywords = Constants.BossConfig.bossKeywords
            for i = 1, #keywords do
                if lowerName:find(keywords[i], 1, true) then
                    return true
                end
            end
            return false
        end

        --------------------------------------------------------------------------------
        -- Unit & Controllable Unit Catalog
        --------------------------------------------------------------------------------

        Constants.UnitCatalog = {
            ["G-Toilet 5.0"] = {
                name = "G-Toilet 5.0",
                isControllable = true,
                role = "controllable",
                chainGroup = nil,
                aliases = { "G-Man 5.0", "GToilet 5.0" },
                skills = {
                    Core = { slot = 1, range = 999, cooldown = 100, coneAngleDeg = 360, priority = 100, isUltimate = true },
                    HeavyPunch = { slot = 2, range = 45, cooldown = 25, coneAngleDeg = 35, priority = 80 },
                    Combo = { slot = 3, range = 35, cooldown = 10, coneAngleDeg = 15, priority = 60 },
                    Laser = { slot = 4, range = 140, cooldown = 0.4, coneAngleDeg = 20, priority = 30 },
                },
            },
            ["Upgraded DJ Toilet Mech"] = {
                name = "Upgraded DJ Toilet Mech",
                isControllable = true,
                role = "controllable",
                chainGroup = nil,
                aliases = { "DJ Toilet Mech", "UDJTM" },
                skills = {
                    SonicBlast = { slot = 1, range = 80, cooldown = 15, coneAngleDeg = 45, priority = 50 },
                    BassDrop = { slot = 2, range = 100, cooldown = 35, coneAngleDeg = 360, priority = 80 },
                },
            },
            ["Upgraded Colossal TV Guy"] = {
                name = "Upgraded Colossal TV Guy",
                isControllable = true,
                role = "controllable",
                chainGroup = nil,
                aliases = { "Astro Upgraded Titan TV Man", "Upgraded Titan TV Man", "UTTVM" },
                skills = {
                    RedScreen = { slot = 1, range = 110, cooldown = 30, coneAngleDeg = 60, priority = 75 },
                    SwordSlash = { slot = 2, range = 45, cooldown = 12, coneAngleDeg = 40, priority = 60 },
                    CoreBeam = { slot = 3, range = 180, cooldown = 45, coneAngleDeg = 20, priority = 90 },
                },
            },
            ["Upgraded Speaker Mech"] = {
                name = "Upgraded Speaker Mech",
                isControllable = true,
                role = "controllable",
                chainGroup = nil,
                aliases = { "Speaker Mech" },
                skills = {
                    Soundwave = { slot = 1, range = 70, cooldown = 14, coneAngleDeg = 50, priority = 70 },
                    Blaster = { slot = 2, range = 120, cooldown = 1.5, coneAngleDeg = 20, priority = 30 },
                },
            },
            ["Ultimate Clockman"] = {
                name = "Ultimate Clockman",
                isControllable = false,
                role = "control",
                chainGroup = "timestop",
                aliases = { "Upgraded Titan Clockman", "UTCM Clock" },
                skills = {
                    TimeStop = { slot = 1, range = 999, cooldown = 90, coneAngleDeg = 360, duration = 10 },
                },
            },
            ["Clock Girl"] = {
                name = "Clock Girl",
                isControllable = false,
                role = "control",
                chainGroup = "slow",
                aliases = { "Clockwoman", "Clock Woman" },
                skills = {
                    TimeSlow = { slot = 1, range = 999, cooldown = 45, coneAngleDeg = 360, duration = 8 },
                },
            },
            ["Dancing Camera"] = {
                name = "Dancing Camera",
                isControllable = false,
                role = "economy",
                chainGroup = nil,
                aliases = { "Dancing Cameraman" },
                skills = {},
            },
            ["Timer Clockman"] = {
                name = "Timer Clockman",
                isControllable = false,
                role = "economy",
                chainGroup = nil,
                aliases = { "Clock Farm" },
                skills = {},
            },
            ["DJ Woman"] = {
                name = "DJ Woman",
                isControllable = false,
                role = "support",
                chainGroup = nil,
                aliases = { "DJ Speakerwoman" },
                skills = {},
            },
            ["Secret Agent"] = {
                name = "Secret Agent",
                isControllable = false,
                role = "support",
                chainGroup = nil,
                aliases = {},
                skills = {},
            },
        }

        --- Looks up a unit entry in UnitCatalog by exact name, alias, or substring.
        --- @param unitName string|nil
        --- @return table|nil
        function Constants.matchUnit(unitName)
            if type(unitName) ~= "string" or unitName == "" then
                return nil
            end
            local direct = Constants.UnitCatalog[unitName]
            if direct then
                return direct
            end
            local lowerName = string.lower(unitName)
            for key, info in pairs(Constants.UnitCatalog) do
                if string.lower(key) == lowerName then
                    return info
                end
                if type(info.aliases) == "table" then
                    for i = 1, #info.aliases do
                        if string.lower(info.aliases[i]) == lowerName then
                            return info
                        end
                    end
                end
            end
            for key, info in pairs(Constants.UnitCatalog) do
                if lowerName:find(string.lower(key), 1, true) then
                    return info
                end
                if type(info.aliases) == "table" then
                    for i = 1, #info.aliases do
                        if lowerName:find(string.lower(info.aliases[i]), 1, true) then
                            return info
                        end
                    end
                end
            end
            return nil
        end

        --------------------------------------------------------------------------------
        -- Instance Tree & Remote Candidate Paths
        --------------------------------------------------------------------------------

        Constants.Paths = {
            TowerContainers = { "Towers", "Units", "PlacedTowers", "FriendlyUnits" },
            EnemyContainers = { "Enemies", "Mobs", "Toilets", "NPCs" },
            MapContainers = { "Map", "CurrentMap", "Arena", "MapModel" },
            HudGuiNames = { "HUD", "MainHUD", "GameHUD", "MatchGui", "MainGui", "TopBar" },
            RemoteFolders = { "Remotes", "Events", "Functions", "Network", "GameRemotes" },
            RemoteCandidates = {
                placeTower = { "PlaceTower", "PlaceUnit", "SpawnTower", "DeployTower" },
                upgradeTower = { "UpgradeTower", "UpgradeUnit", "Upgrade" },
                sellTower = { "SellTower", "SellUnit", "Sell" },
                setTargetPriority = { "ChangeTarget", "SetTarget", "SetTargetPriority", "TargetMode" },
                useAbility = { "UseAbility", "ActivateAbility", "TriggerAbility", "CastSkill" },
                enterUnitControl = { "ControlUnit", "EnterControl", "StartControl", "PossessUnit" },
                exitUnitControl = { "ExitControl", "StopControl", "ReleaseControl", "UnpossessUnit" },
                driveControlledUnit = { "DriveUnit", "ControlAction", "ControlledSkill", "UnitInput" },
                deselectTower = { "DeselectTower", "ClearSelection", "UnselectUnit" },
                skipWave = { "SkipWave", "VoteSkip", "Skip" },
                setGameSpeed = { "SetSpeed", "ChangeSpeed", "ToggleSpeed", "GameSpeed" },
                voteMap = { "VoteMap", "SelectMap" },
                voteDifficulty = { "VoteDifficulty", "SelectDifficulty" },
                replayMatch = { "Replay", "ReplayMatch", "VoteReplay", "PlayAgain" },
                returnToLobby = { "ReturnToLobby", "BackToLobby", "TeleportLobby" },
            },
        }

        return Constants
    end

    -- Module: game/state_scanner
    __MODULES["game/state_scanner"] = function(Import)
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
    end

    -- Module: init
    __MODULES["init"] = function(Import)
        --- Skibi Defense Automation Suite - Entrypoint & Hot-Reload Bootstrapper.
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Env = Import("core/env")
        local Logger = Import("core/logger")
        local EventBus = Import("core/event_bus")
        local Config = Import("core/config")
        local Constants = Import("game/constants")
        local StateScanner = Import("game/state_scanner")
        local ActionBridge = Import("game/action_bridge")
        local SkillScheduler = Import("modules/skill_scheduler")
        local UnitController = Import("modules/unit_controller")
        local MacroEngine = Import("modules/macro_engine")
        local MatchAutomation = Import("modules/match_automation")
        local MainWindow = Import("ui/main_window")

        local App = {}
        App.__index = App

        App.Name = "SkibiDefense"
        App.Version = "1.0.0"

        --- Known Skibi Defense PlaceIds imported from game/constants.
        --- PlaceId 0 represents offline / Roblox Studio testing environments.
        App.SupportedPlaceIds = Constants.SupportedPlaceIds

        --- Checks whether a PlaceId is allowed under current options.
        --- @param placeId number
        --- @param opts table|nil { devMode, strictPlaceCheck }
        --- @return boolean, string
        function App.checkPlaceId(placeId, opts)
            opts = opts or {}
            if opts.devMode then
                return true, "Dev mode enabled (PlaceId check bypassed)"
            end
            if App.SupportedPlaceIds[placeId] ~= nil then
                return true, App.SupportedPlaceIds[placeId]
            end
            if placeId == 0 then
                return true, "Offline / Studio environment (PlaceId 0)"
            end
            if opts.strictPlaceCheck then
                return false, "Unsupported PlaceId: " .. tostring(placeId)
            end
            return true, "Unrecognized PlaceId " .. tostring(placeId) .. " (continuing in compatible mode)"
        end

        --- Creates a new App instance (unloading any previous running instance first).
        --- @param opts table|nil { devMode, strictPlaceCheck, silent, logLevel, profile }
        --- @return table
        function App.bootstrap(opts)
            local genv = Env.GetGlobalEnv()
            local bootOpts = opts or genv.__SKIBI_DEFENSE_BOOT_OPTS or {}

            -- Step 1: Anti-duplicate injection / Hot-reload cleanup
            local previous = Env.GetInstance()
            if type(previous) == "table" and type(previous.unload) == "function" then
                pcall(function()
                    previous:unload()
                end)
            end

            -- Step 2: Re-probe environment capabilities
            Env.ProbeCapabilities()

            -- Step 3: Initialize Logger
            local logger = Logger.new({
                minLevel = bootOpts.logLevel or "INFO",
                maxEntries = bootOpts.maxLogEntries or 200,
                silent = bootOpts.silent == true,
            })

            if Env.FS.isFallback and Env.FS.fallbackWarning then
                logger:warn("Env", Env.FS.fallbackWarning)
            end

            -- Step 4: Initialize EventBus & Janitor
            local eventBus = EventBus.new(logger)

            -- Step 5: Initialize Config & Load Profile
            local config = Config.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
            })

            local initialProfile = bootOpts.profile or Config.DEFAULT_PROFILE
            config:loadProfile(initialProfile)

            -- Sync logger level with config unless overridden by bootOpts
            if not bootOpts.logLevel then
                local cfgLevel = config:get("general.logLevel", "INFO")
                logger:setLevel(cfgLevel)
            end

            -- Keep logger level synced when user updates general.logLevel
            eventBus:on("config:changed", function(evt)
                if evt and evt.path == "general.logLevel" and evt.newValue then
                    logger:setLevel(evt.newValue)
                end
            end)

            local devMode = bootOpts.devMode == true or genv.__SKIBI_DEFENSE_DEV == true or config:get("general.debugMode", false)
            local placeId = Env.GetPlaceId()

            -- Step 6: Initialize Game Layer (Constants, StateScanner, ActionBridge)
            local scanner = StateScanner.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                constants = Constants,
            })

            local bridge = ActionBridge.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                constants = Constants,
                scanner = scanner,
            })

            -- Step 7: Initialize Combat Intelligence Modules (SkillScheduler, UnitController)
            local skillScheduler = SkillScheduler.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                constants = Constants,
                scanner = scanner,
                bridge = bridge,
            })

            local unitController = UnitController.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                constants = Constants,
                scanner = scanner,
                bridge = bridge,
            })

            -- Step 8: Initialize Macro Engine & Match Automation Modules
            local macroEngine = MacroEngine.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                constants = Constants,
                scanner = scanner,
                bridge = bridge,
                unitController = unitController,
            })

            local matchAutomation = MatchAutomation.new({
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                scanner = scanner,
                bridge = bridge,
                skillScheduler = skillScheduler,
                macroEngine = macroEngine,
                unitController = unitController,
            })

            local self = setmetatable({
                Name = App.Name,
                Version = App.Version,
                PlaceId = placeId,
                DevMode = devMode,
                StrictPlaceCheck = bootOpts.strictPlaceCheck == true,
                AutoScan = bootOpts.autoScan ~= false,
                Headless = bootOpts.headless == true,
                State = "initialized",
                Env = Env,
                Logger = logger,
                EventBus = eventBus,
                Config = config,
                Constants = Constants,
                Scanner = scanner,
                Bridge = bridge,
                SkillScheduler = skillScheduler,
                UnitController = unitController,
                MacroEngine = macroEngine,
                MatchAutomation = matchAutomation,
                UI = nil,
            }, App)

            -- Step 9: Initialize Native Adaptive UI Controller
            local ui = MainWindow.new({
                app = self,
                env = Env,
                logger = logger,
                eventBus = eventBus,
                config = config,
                scanner = scanner,
                bridge = bridge,
                skillScheduler = skillScheduler,
                unitController = unitController,
                macroEngine = macroEngine,
                matchAutomation = matchAutomation,
            })
            self.UI = ui

            eventBus:addCleanup(function()
                ui:destroy()
                matchAutomation:destroy()
                macroEngine:destroy()
                skillScheduler:destroy()
                unitController:destroy()
                bridge:destroy()
            end, "combat_macro_automation_ui_and_bridge_cleanup")

            Env.SetInstance(self)
            return self
        end

        --- Starts the App instance after validating PlaceId.
        --- @return boolean, string|nil
        function App:start()
            if self.State == "running" then
                return true, nil
            end
            if self.State == "unloaded" then
                return false, "Cannot start an unloaded App instance"
            end

            local allowed, reason = App.checkPlaceId(self.PlaceId, {
                devMode = self.DevMode,
                strictPlaceCheck = self.StrictPlaceCheck,
            })
            if not allowed then
                self.Logger:error("Init", "Startup aborted: %s", reason)
                self:unload()
                return false, reason
            end

            self.State = "running"

            if self.AutoScan and self.Scanner and self.EventBus then
                local interval = self.Config and self.Config:get("scanner.interval", 0.25) or 0.25
                self.EventBus:startLoop(interval, function()
                    self.Scanner:scan()
                end, "state_scanner_loop")
            end

            if self.SkillScheduler then
                self.SkillScheduler:start()
            end
            if self.UnitController then
                self.UnitController:start()
            end
            if self.MacroEngine then
                self.MacroEngine:start()
            end
            if self.MatchAutomation then
                self.MatchAutomation:start()
            end
            if not self.Headless and self.UI then
                self.UI:mount()
            end

            self.Logger:info("Init", "%s v%s started (%s)", self.Name, self.Version, reason)
            self.EventBus:emit("app:started", {
                version = self.Version,
                placeId = self.PlaceId,
            })
            return true, nil
        end

        --- Cleanly unloads the App instance, disconnecting all connections and stopping all tasks.
        function App:unload()
            if self.State == "unloaded" then
                return
            end
            self.State = "unloaded"

            if self.Logger then
                self.Logger:info("Init", "Unloading %s v%s...", self.Name, self.Version)
            end

            if self.EventBus and not self.EventBus:isDestroyed() then
                self.EventBus:emit("app:unloading", { version = self.Version })
            end

            if self.UI then
                pcall(function()
                    self.UI:destroy()
                end)
            end

            if self.MatchAutomation then
                pcall(function()
                    self.MatchAutomation:destroy()
                end)
            end

            if self.MacroEngine then
                pcall(function()
                    self.MacroEngine:destroy()
                end)
            end

            if self.SkillScheduler then
                pcall(function()
                    self.SkillScheduler:destroy()
                end)
            end

            if self.UnitController then
                pcall(function()
                    self.UnitController:destroy()
                end)
            end

            if self.Bridge then
                pcall(function()
                    self.Bridge:destroy()
                end)
            end

            if self.Config and self.Config:get("general.autoSave", true) then
                pcall(function()
                    self.Config:saveProfile()
                end)
            end

            if self.EventBus then
                self.EventBus:destroy()
            end

            if self.Logger then
                self.Logger:clearSubscribers()
            end

            Env.ClearInstance(self)
        end

        -- Auto-bootstrap and start when executed as the entrypoint
        local instance = App.bootstrap()
        instance:start()

        return instance
    end

    -- Module: modules/macro_engine
    __MODULES["modules/macro_engine"] = function(Import)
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
    end

    -- Module: modules/match_automation
    __MODULES["modules/match_automation"] = function(Import)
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
    end

    -- Module: modules/skill_scheduler
    __MODULES["modules/skill_scheduler"] = function(Import)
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
    end

    -- Module: modules/unit_controller
    __MODULES["modules/unit_controller"] = function(Import)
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
    end

    -- Module: ui/components
    __MODULES["ui/components"] = function(Import)
        --- Lightweight pure-Roblox native dark-theme UI component kit.
        --- Zero external library dependencies; strictly compatible with Lua 5.1 and Roblox Luau.

        local Components = {}

        --------------------------------------------------------------------------------
        -- Safe Roblox Constructor Helpers
        --------------------------------------------------------------------------------

        local function rgb(r, g, b)
            if type(Color3) == "table" or type(Color3) == "userdata" then
                local ok, c = pcall(Color3.fromRGB, r, g, b)
                if ok and c ~= nil then
                    return c
                end
            end
            return { R = r / 255, G = g / 255, B = b / 255 }
        end

        local function udim(scale, offset)
            if type(UDim) == "table" or type(UDim) == "userdata" then
                local ok, u = pcall(UDim.new, scale, offset)
                if ok and u ~= nil then
                    return u
                end
            end
            return { Scale = scale or 0, Offset = offset or 0 }
        end

        local function udim2(sx, ox, sy, oy)
            if type(UDim2) == "table" or type(UDim2) == "userdata" then
                local ok, u = pcall(UDim2.new, sx, ox, sy, oy)
                if ok and u ~= nil then
                    return u
                end
            end
            return {
                X = { Scale = sx or 0, Offset = ox or 0 },
                Y = { Scale = sy or 0, Offset = oy or 0 },
            }
        end

        local function enumValue(groupName, itemName)
            if type(Enum) == "table" or type(Enum) == "userdata" then
                local ok, val = pcall(function()
                    local grp = Enum[groupName]
                    if grp ~= nil then
                        return grp[itemName]
                    end
                    return nil
                end)
                if ok and val ~= nil then
                    return val
                end
            end
            return itemName
        end

        local function safeSet(inst, key, value)
            if inst == nil or value == nil then
                return
            end
            pcall(function()
                inst[key] = value
            end)
        end

        local function safeConnect(signal, fn, trackFn)
            if signal == nil or type(fn) ~= "function" then
                return nil
            end
            local ok, conn = pcall(function()
                return signal:Connect(fn)
            end)
            if ok and conn ~= nil then
                if type(trackFn) == "function" then
                    trackFn(conn)
                end
                return conn
            end
            return nil
        end

        Components.rgb = rgb
        Components.udim = udim
        Components.udim2 = udim2
        Components.enum = enumValue
        Components.safeSet = safeSet
        Components.safeConnect = safeConnect

        --------------------------------------------------------------------------------
        -- Modern Dark Card Theme Palette
        --------------------------------------------------------------------------------

        Components.Theme = {
            bg = rgb(16, 18, 26),
            surface = rgb(24, 27, 38),
            card = rgb(31, 35, 50),
            cardAlt = rgb(38, 43, 62),
            border = rgb(54, 62, 88),
            accent = rgb(88, 130, 255),
            accentDim = rgb(56, 86, 182),
            success = rgb(48, 194, 118),
            warning = rgb(242, 174, 62),
            danger = rgb(228, 78, 84),
            text = rgb(238, 242, 250),
            textMuted = rgb(154, 164, 188),
            inputBg = rgb(18, 21, 31),
            toggleOff = rgb(62, 68, 90),
            pillBg = rgb(22, 26, 38),
        }

        --------------------------------------------------------------------------------
        -- Instance Builders & Layout Primitives
        --------------------------------------------------------------------------------

        function Components.create(className, props, parent)
            if type(Instance) ~= "table" and type(Instance) ~= "userdata" then
                return nil
            end
            local ok, inst = pcall(Instance.new, className)
            if not ok or inst == nil then
                return nil
            end
            if type(props) == "table" then
                for k, v in pairs(props) do
                    if k ~= "Parent" then
                        safeSet(inst, k, v)
                    end
                end
            end
            if parent ~= nil then
                safeSet(inst, "Parent", parent)
            elseif type(props) == "table" and props.Parent ~= nil then
                safeSet(inst, "Parent", props.Parent)
            end
            return inst
        end

        function Components.addCorner(inst, radius)
            return Components.create("UICorner", {
                CornerRadius = udim(0, radius or 8),
            }, inst)
        end

        function Components.addStroke(inst, color, thickness)
            return Components.create("UIStroke", {
                Color = color or Components.Theme.border,
                Thickness = thickness or 1,
            }, inst)
        end

        function Components.addPadding(inst, top, right, bottom, left)
            return Components.create("UIPadding", {
                PaddingTop = udim(0, top or 8),
                PaddingRight = udim(0, right or top or 8),
                PaddingBottom = udim(0, bottom or top or 8),
                PaddingLeft = udim(0, left or right or top or 8),
            }, inst)
        end

        function Components.addListLayout(inst, padding, fillDirection)
            return Components.create("UIListLayout", {
                Padding = udim(0, padding or 6),
                FillDirection = enumValue("FillDirection", fillDirection or "Vertical"),
                SortOrder = enumValue("SortOrder", "LayoutOrder"),
            }, inst)
        end

        function Components.clearChildren(container)
            if container == nil then
                return
            end
            local ok, children = pcall(function()
                return container:GetChildren()
            end)
            if not ok or type(children) ~= "table" then
                return
            end
            for i = 1, #children do
                local child = children[i]
                local cls = ""
                pcall(function()
                    cls = tostring(child.ClassName or "")
                end)
                if cls ~= "UIListLayout" and cls ~= "UIPadding" and cls ~= "UICorner" and cls ~= "UIStroke" then
                    pcall(function()
                        if type(child.Destroy) == "function" then
                            child:Destroy()
                        else
                            child.Parent = nil
                        end
                    end)
                end
            end
        end

        --------------------------------------------------------------------------------
        -- Cards, Status Rows & Controls
        --------------------------------------------------------------------------------

        function Components.createCard(parent, title, opts)
            opts = opts or {}
            local frame = Components.create("Frame", {
                Name = opts.name or "Card",
                Size = udim2(1, 0, 0, opts.height or 0),
                AutomaticSize = enumValue("AutomaticSize", "Y"),
                BackgroundColor3 = opts.bgColor or Components.Theme.card,
                BorderSizePixel = 0,
                LayoutOrder = opts.order or 0,
            }, parent)
            Components.addCorner(frame, 8)
            Components.addStroke(frame, opts.borderColor or Components.Theme.border, 1)
            Components.addPadding(frame, 8, 10, 8, 10)
            Components.addListLayout(frame, 6, "Vertical")

            local titleLabel = nil
            if type(title) == "string" and title ~= "" then
                titleLabel = Components.create("TextLabel", {
                    Name = "CardTitle",
                    Size = udim2(1, 0, 0, 20),
                    BackgroundTransparency = 1,
                    Text = title,
                    TextColor3 = Components.Theme.accent,
                    TextSize = 14,
                    Font = enumValue("Font", "GothamBold"),
                    TextXAlignment = enumValue("TextXAlignment", "Left"),
                    LayoutOrder = 1,
                }, frame)
            end

            local body = Components.create("Frame", {
                Name = "CardBody",
                Size = udim2(1, 0, 0, 0),
                AutomaticSize = enumValue("AutomaticSize", "Y"),
                BackgroundTransparency = 1,
                LayoutOrder = 2,
            }, frame)
            Components.addListLayout(body, 6, "Vertical")

            return {
                frame = frame,
                body = body,
                titleLabel = titleLabel,
            }
        end

        function Components.createStatusRow(parent, label, initialValue, opts)
            opts = opts or {}
            local row = Components.create("Frame", {
                Name = "StatusRow",
                Size = udim2(1, 0, 0, 22),
                BackgroundTransparency = 1,
                LayoutOrder = opts.order or 0,
            }, parent)

            local nameLbl = Components.create("TextLabel", {
                Name = "Label",
                Size = udim2(0.45, 0, 1, 0),
                BackgroundTransparency = 1,
                Text = tostring(label or ""),
                TextColor3 = Components.Theme.textMuted,
                TextSize = 13,
                Font = enumValue("Font", "Gotham"),
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, row)

            local valueLbl = Components.create("TextLabel", {
                Name = "Value",
                Size = udim2(0.55, 0, 1, 0),
                Position = udim2(0.45, 0, 0, 0),
                BackgroundTransparency = 1,
                Text = tostring(initialValue or "-"),
                TextColor3 = opts.valueColor or Components.Theme.text,
                TextSize = 13,
                Font = enumValue("Font", "GothamSemibold"),
                TextXAlignment = enumValue("TextXAlignment", "Right"),
            }, row)

            return {
                frame = row,
                nameLabel = nameLbl,
                valueLabel = valueLbl,
                setValue = function(v)
                    safeSet(valueLbl, "Text", tostring(v))
                end,
                setColor = function(c)
                    safeSet(valueLbl, "TextColor3", c)
                end,
            }
        end

        function Components.createButton(parent, opts)
            opts = opts or {}
            local bg = opts.color or Components.Theme.accent
            local btn = Components.create("TextButton", {
                Name = opts.name or "Button",
                Size = opts.size or udim2(opts.widthScale or 1, opts.widthOffset or 0, 0, opts.height or 30),
                BackgroundColor3 = bg,
                BorderSizePixel = 0,
                Text = tostring(opts.text or "Action"),
                TextColor3 = opts.textColor or Components.Theme.text,
                TextSize = opts.textSize or 13,
                Font = enumValue("Font", "GothamSemibold"),
                AutoButtonColor = true,
                LayoutOrder = opts.order or 0,
            }, parent)
            Components.addCorner(btn, opts.radius or 6)

            local function invoke()
                if type(opts.onClick) == "function" then
                    opts.onClick()
                end
            end

            if btn ~= nil then
                safeConnect(btn.MouseButton1Click, invoke, opts.trackConnection)
            end

            return {
                button = btn,
                setText = function(t)
                    safeSet(btn, "Text", tostring(t))
                end,
                setColor = function(c)
                    safeSet(btn, "BackgroundColor3", c)
                end,
                trigger = invoke,
            }
        end

        function Components.createToggle(parent, opts)
            opts = opts or {}
            local state = (opts.value == true)

            local row = Components.create("Frame", {
                Name = opts.name or "ToggleRow",
                Size = udim2(1, 0, 0, 30),
                BackgroundTransparency = 1,
                LayoutOrder = opts.order or 0,
            }, parent)

            Components.create("TextLabel", {
                Name = "Label",
                Size = udim2(1, -68, 1, 0),
                BackgroundTransparency = 1,
                Text = tostring(opts.label or "Toggle"),
                TextColor3 = Components.Theme.text,
                TextSize = 13,
                Font = enumValue("Font", "Gotham"),
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, row)

            local btn = Components.create("TextButton", {
                Name = "ToggleBtn",
                Size = udim2(0, 60, 0, 24),
                Position = udim2(1, -60, 0.5, -12),
                BackgroundColor3 = state and Components.Theme.success or Components.Theme.toggleOff,
                BorderSizePixel = 0,
                Text = state and "ON" or "OFF",
                TextColor3 = Components.Theme.text,
                TextSize = 12,
                Font = enumValue("Font", "GothamBold"),
            }, row)
            Components.addCorner(btn, 12)

            local function render()
                safeSet(btn, "BackgroundColor3", state and Components.Theme.success or Components.Theme.toggleOff)
                safeSet(btn, "Text", state and "ON" or "OFF")
            end

            local function setValue(newVal, silent)
                local nextState = (newVal == true)
                state = nextState
                render()
                if not silent and type(opts.onChanged) == "function" then
                    opts.onChanged(state)
                end
            end

            local function toggle()
                setValue(not state, false)
            end

            if btn ~= nil then
                safeConnect(btn.MouseButton1Click, toggle, opts.trackConnection)
            end

            return {
                frame = row,
                button = btn,
                getValue = function()
                    return state
                end,
                setValue = setValue,
                trigger = toggle,
            }
        end

        function Components.createCycleSelect(parent, opts)
            opts = opts or {}
            local options = opts.options or {}
            local currentIdx = 1

            local function optionValue(item)
                if type(item) == "table" then
                    return item.value
                end
                return item
            end

            local function optionLabel(item)
                if type(item) == "table" then
                    return tostring(item.label or item.value)
                end
                return tostring(item)
            end

            local function findIndex(val)
                for i = 1, #options do
                    if optionValue(options[i]) == val then
                        return i
                    end
                end
                return 1
            end

            if opts.value ~= nil and #options > 0 then
                currentIdx = findIndex(opts.value)
            end

            local row = Components.create("Frame", {
                Name = opts.name or "SelectRow",
                Size = udim2(1, 0, 0, 30),
                BackgroundTransparency = 1,
                LayoutOrder = opts.order or 0,
            }, parent)

            Components.create("TextLabel", {
                Name = "Label",
                Size = udim2(0.46, 0, 1, 0),
                BackgroundTransparency = 1,
                Text = tostring(opts.label or "Option"),
                TextColor3 = Components.Theme.text,
                TextSize = 13,
                Font = enumValue("Font", "Gotham"),
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, row)

            local btn = Components.create("TextButton", {
                Name = "SelectBtn",
                Size = udim2(0.54, 0, 0, 26),
                Position = udim2(0.46, 0, 0.5, -13),
                BackgroundColor3 = Components.Theme.cardAlt,
                BorderSizePixel = 0,
                Text = #options > 0 and optionLabel(options[currentIdx]) or "-",
                TextColor3 = Components.Theme.text,
                TextSize = 12,
                Font = enumValue("Font", "GothamSemibold"),
            }, row)
            Components.addCorner(btn, 6)
            Components.addStroke(btn, Components.Theme.border, 1)

            local function render()
                if #options == 0 then
                    safeSet(btn, "Text", "-")
                else
                    safeSet(btn, "Text", optionLabel(options[currentIdx]))
                end
            end

            local function selectOption(val, silent)
                if #options == 0 then
                    return nil
                end
                currentIdx = findIndex(val)
                render()
                local chosen = optionValue(options[currentIdx])
                if not silent and type(opts.onChanged) == "function" then
                    opts.onChanged(chosen)
                end
                return chosen
            end

            local function nextOption()
                if #options == 0 then
                    return nil
                end
                currentIdx = (currentIdx % #options) + 1
                render()
                local chosen = optionValue(options[currentIdx])
                if type(opts.onChanged) == "function" then
                    opts.onChanged(chosen)
                end
                return chosen
            end

            if btn ~= nil then
                safeConnect(btn.MouseButton1Click, nextOption, opts.trackConnection)
            end

            return {
                frame = row,
                button = btn,
                getValue = function()
                    if #options == 0 then
                        return nil
                    end
                    return optionValue(options[currentIdx])
                end,
                setValue = selectOption,
                selectOption = selectOption,
                nextOption = nextOption,
                setOptions = function(newOpts, preserveVal)
                    options = newOpts or {}
                    if #options == 0 then
                        currentIdx = 1
                    elseif preserveVal ~= nil then
                        currentIdx = findIndex(preserveVal)
                    else
                        currentIdx = 1
                    end
                    render()
                end,
            }
        end

        function Components.createTextInput(parent, opts)
            opts = opts or {}
            local row = Components.create("Frame", {
                Name = opts.name or "InputRow",
                Size = udim2(1, 0, 0, 30),
                BackgroundTransparency = 1,
                LayoutOrder = opts.order or 0,
            }, parent)

            local hasLabel = type(opts.label) == "string" and opts.label ~= ""
            if hasLabel then
                Components.create("TextLabel", {
                    Name = "Label",
                    Size = udim2(0.42, 0, 1, 0),
                    BackgroundTransparency = 1,
                    Text = opts.label,
                    TextColor3 = Components.Theme.text,
                    TextSize = 13,
                    Font = enumValue("Font", "Gotham"),
                    TextXAlignment = enumValue("TextXAlignment", "Left"),
                }, row)
            end

            local box = Components.create("TextBox", {
                Name = "InputBox",
                Size = hasLabel and udim2(0.58, 0, 0, 26) or udim2(1, 0, 0, 26),
                Position = hasLabel and udim2(0.42, 0, 0.5, -13) or udim2(0, 0, 0.5, -13),
                BackgroundColor3 = Components.Theme.inputBg,
                BorderSizePixel = 0,
                Text = tostring(opts.value ~= nil and opts.value or ""),
                PlaceholderText = tostring(opts.placeholder or ""),
                TextColor3 = Components.Theme.text,
                PlaceholderColor3 = Components.Theme.textMuted,
                TextSize = 12,
                Font = enumValue("Font", "Gotham"),
                ClearTextOnFocus = false,
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, row)
            Components.addCorner(box, 6)
            Components.addStroke(box, Components.Theme.border, 1)

            local currentValue = tostring(opts.value ~= nil and opts.value or "")

            local function commit(rawText, silent)
                local strVal = tostring(rawText ~= nil and rawText or "")
                if opts.numeric then
                    local num = tonumber(strVal)
                    if num ~= nil then
                        currentValue = tostring(num)
                        safeSet(box, "Text", currentValue)
                        if not silent and type(opts.onChanged) == "function" then
                            opts.onChanged(num)
                        end
                        if not silent and type(opts.onSubmit) == "function" then
                            opts.onSubmit(num)
                        end
                        return num
                    end
                    safeSet(box, "Text", currentValue)
                    return tonumber(currentValue)
                end
                currentValue = strVal
                safeSet(box, "Text", currentValue)
                if not silent and type(opts.onChanged) == "function" then
                    opts.onChanged(currentValue)
                end
                if not silent and type(opts.onSubmit) == "function" then
                    opts.onSubmit(currentValue)
                end
                return currentValue
            end

            if box ~= nil then
                safeConnect(box.FocusLost, function()
                    local txt = currentValue
                    pcall(function()
                        txt = box.Text
                    end)
                    commit(txt, false)
                end, opts.trackConnection)
            end

            return {
                frame = row,
                box = box,
                getValue = function()
                    local txt = currentValue
                    if box ~= nil then
                        pcall(function()
                            if type(box.Text) == "string" then
                                txt = box.Text
                            end
                        end)
                    end
                    if opts.numeric then
                        return tonumber(txt)
                    end
                    return txt
                end,
                setValue = function(v, silent)
                    return commit(v, silent ~= false)
                end,
                submit = function(v)
                    if v ~= nil then
                        return commit(v, false)
                    end
                    local txt = currentValue
                    if box ~= nil then
                        pcall(function()
                            txt = box.Text
                        end)
                    end
                    return commit(txt, false)
                end,
            }
        end

        --------------------------------------------------------------------------------
        -- Dual-Input (Mouse + Touch) Drag Helper
        --------------------------------------------------------------------------------

        local function isDragInputType(inputType)
            if inputType == nil then
                return false
            end
            local name = tostring(inputType)
            if type(inputType) == "table" or type(inputType) == "userdata" then
                pcall(function()
                    if inputType.Name then
                        name = tostring(inputType.Name)
                    end
                end)
            end
            return name == "MouseButton1" or name == "Touch" or name == "Enum.UserInputType.MouseButton1" or name == "Enum.UserInputType.Touch"
        end

        local function isMoveInputType(inputType)
            if inputType == nil then
                return false
            end
            local name = tostring(inputType)
            if type(inputType) == "table" or type(inputType) == "userdata" then
                pcall(function()
                    if inputType.Name then
                        name = tostring(inputType.Name)
                    end
                end)
            end
            return name == "MouseMovement" or name == "Touch" or name == "Enum.UserInputType.MouseMovement" or name == "Enum.UserInputType.Touch"
        end

        local function readVec2(pos)
            if type(pos) == "table" or type(pos) == "userdata" then
                local ok, x, y = pcall(function()
                    return pos.X or pos.x or 0, pos.Y or pos.y or 0
                end)
                if ok then
                    return tonumber(x) or 0, tonumber(y) or 0
                end
            end
            return 0, 0
        end

        local function readFrameOffset(frame)
            local ox, oy = 0, 0
            if frame ~= nil then
                pcall(function()
                    if frame.Position and frame.Position.X and frame.Position.Y then
                        ox = tonumber(frame.Position.X.Offset) or 0
                        oy = tonumber(frame.Position.Y.Offset) or 0
                    end
                end)
            end
            return ox, oy
        end

        function Components.attachDrag(handle, targetFrame, opts)
            opts = opts or {}
            local uis = opts.userInputService
            if handle == nil or targetFrame == nil then
                return
            end

            local dragging = false
            local dragStartX, dragStartY = 0, 0
            local startPosX, startPosY = 0, 0
            local movedDist = 0

            safeConnect(handle.InputBegan, function(input)
                if input == nil or not isDragInputType(input.UserInputType) then
                    return
                end
                dragging = true
                movedDist = 0
                dragStartX, dragStartY = readVec2(input.Position)
                startPosX, startPosY = readFrameOffset(targetFrame)
            end, opts.trackConnection)

            if uis ~= nil then
                safeConnect(uis.InputChanged, function(input)
                    if not dragging or input == nil or not isMoveInputType(input.UserInputType) then
                        return
                    end
                    local curX, curY = readVec2(input.Position)
                    local dx = curX - dragStartX
                    local dy = curY - dragStartY
                    movedDist = math.abs(dx) + math.abs(dy)
                    local nextX = math.floor(startPosX + dx + 0.5)
                    local nextY = math.floor(startPosY + dy + 0.5)
                    safeSet(targetFrame, "Position", udim2(0, nextX, 0, nextY))
                end, opts.trackConnection)

                safeConnect(uis.InputEnded, function(input)
                    if not dragging or input == nil or not isDragInputType(input.UserInputType) then
                        return
                    end
                    dragging = false
                    local finalX, finalY = readFrameOffset(targetFrame)
                    if movedDist < 6 and type(opts.onTap) == "function" then
                        opts.onTap()
                    elseif type(opts.onDragEnd) == "function" then
                        opts.onDragEnd(finalX, finalY)
                    end
                end, opts.trackConnection)
            end
        end

        return Components
    end

    -- Module: ui/main_window
    __MODULES["ui/main_window"] = function(Import)
        --- Adaptive PC + Mobile floating dark-card UI with 6 bound tabs & floating pill.
        --- Pure native Roblox GUI (zero external UI library dependencies).
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Components = Import("ui/components")
        local SkillScheduler = Import("modules/skill_scheduler")

        local MainWindow = {}
        MainWindow.__index = MainWindow

        local Theme = Components.Theme
        local udim2 = Components.udim2
        local enumValue = Components.enum
        local safeSet = Components.safeSet
        local safeConnect = Components.safeConnect

        local TAB_DEFS = {
            { id = "general", label = "总览" },
            { id = "unit", label = "可控单位" },
            { id = "skills", label = "技能调度" },
            { id = "macro", label = "宏与运营" },
            { id = "automation", label = "自动刷图" },
            { id = "profiles", label = "配置调试" },
        }

        local function trim(s)
            if type(s) ~= "string" then
                return ""
            end
            return s:match("^%s*(.-)%s*$") or ""
        end

        local function formatCompactNumber(n)
            if type(n) ~= "number" then
                return "0"
            end
            local absN = math.abs(n)
            if absN >= 1e9 then
                return string.format("%.2fB", n / 1e9)
            elseif absN >= 1e6 then
                return string.format("%.2fM", n / 1e6)
            elseif absN >= 1e3 then
                return string.format("%.1fK", n / 1e3)
            end
            return tostring(math.floor(n + 0.5))
        end

        local function keyMatchesName(keyCode, targetName)
            if keyCode == nil or type(targetName) ~= "string" or targetName == "" then
                return false
            end
            local target = string.lower(targetName)
            local actual = string.lower(tostring(keyCode))
            if type(keyCode) == "table" or type(keyCode) == "userdata" then
                pcall(function()
                    if keyCode.Name then
                        actual = string.lower(tostring(keyCode.Name))
                    end
                end)
            end
            return actual == target or actual == ("enum.keycode." .. target)
        end

        local function isKeyboardInput(inputType)
            if inputType == nil then
                return true
            end
            local name = string.lower(tostring(inputType))
            if type(inputType) == "table" or type(inputType) == "userdata" then
                pcall(function()
                    if inputType.Name then
                        name = string.lower(tostring(inputType.Name))
                    end
                end)
            end
            return name == "keyboard" or name == "enum.userinputtype.keyboard"
        end

        function MainWindow.new(deps)
            deps = deps or {}
            local self = setmetatable({
                _app = deps.app,
                _env = deps.env,
                _logger = deps.logger,
                _eventBus = deps.eventBus,
                _config = deps.config,
                _scanner = deps.scanner,
                _bridge = deps.bridge,
                _skillScheduler = deps.skillScheduler,
                _unitController = deps.unitController,
                _macroEngine = deps.macroEngine,
                _matchAutomation = deps.matchAutomation,
                _mounted = false,
                _destroyed = false,
                _visible = true,
                _activeTab = "general",
                _connections = {},
                _eventSubs = {},
                _logUnsub = nil,
                _refreshLoop = nil,
                _screenGui = nil,
                _containerParent = nil,
                _windowFrame = nil,
                _pillFrame = nil,
                _pillLabel = nil,
                _tabButtons = {},
                _tabPages = {},
                _controls = {},
                _statusLabels = {},
                _logLines = {},
                _logContainer = nil,
                _snifferContainer = nil,
                _rulesContainer = nil,
                _towerPickIndex = 0,
                _selectedMacro = "",
                _selectedProfile = "default",
                _statusMessage = "",
            }, MainWindow)

            if self._config then
                self._visible = self._config:get("ui.visible", true) ~= false
                self._activeTab = self._config:get("ui.activeTab", "general") or "general"
                self._selectedProfile = self._config:getActiveProfile() or "default"
                self._selectedMacro = self._config:get("macro.activeMacro", "") or ""
            end

            return self
        end

        function MainWindow:_trackConnection(conn)
            if conn ~= nil then
                self._connections[#self._connections + 1] = conn
            end
            return conn
        end

        function MainWindow:_trackEvent(eventName, fn)
            if self._eventBus and type(self._eventBus.on) == "function" then
                local handle = self._eventBus:on(eventName, fn)
                if handle then
                    self._eventSubs[#self._eventSubs + 1] = handle
                end
                return handle
            end
            return nil
        end

        function MainWindow:_cfgGet(path, defaultVal)
            if self._config then
                return self._config:get(path, defaultVal)
            end
            return defaultVal
        end

        function MainWindow:_cfgSet(path, value)
            if self._config then
                self._config:set(path, value)
            end
        end

        function MainWindow:_setStatus(msg)
            self._statusMessage = tostring(msg or "")
            if self._statusLabels.footerStatus then
                safeSet(self._statusLabels.footerStatus, "Text", self._statusMessage)
            end
        end

        function MainWindow:isMounted()
            return self._mounted == true
        end

        function MainWindow:isVisible()
            return self._visible == true
        end

        function MainWindow:getActiveTab()
            return self._activeTab
        end

        function MainWindow:getScreenGui()
            return self._screenGui
        end

        function MainWindow:getControl(key)
            return self._controls[key]
        end

        function MainWindow:setVisible(visible)
            local nextVisible = (visible == true)
            self._visible = nextVisible
            if self._windowFrame ~= nil then
                safeSet(self._windowFrame, "Visible", nextVisible)
            end
            if self._pillFrame ~= nil then
                safeSet(self._pillFrame, "Visible", not nextVisible)
            end
            if self._config then
                self._config:set("ui.visible", nextVisible, { silent = true })
            end
            return nextVisible
        end

        function MainWindow:toggleVisible()
            return self:setVisible(not self._visible)
        end

        function MainWindow:selectTab(tabId)
            local valid = false
            for i = 1, #TAB_DEFS do
                if TAB_DEFS[i].id == tabId then
                    valid = true
                    break
                end
            end
            if not valid then
                tabId = "general"
            end
            self._activeTab = tabId

            for id, page in pairs(self._tabPages) do
                safeSet(page, "Visible", id == tabId)
            end
            for id, btn in pairs(self._tabButtons) do
                if id == tabId then
                    safeSet(btn, "BackgroundColor3", Theme.accent)
                    safeSet(btn, "TextColor3", Theme.text)
                else
                    safeSet(btn, "BackgroundColor3", Theme.cardAlt)
                    safeSet(btn, "TextColor3", Theme.textMuted)
                end
            end

            if self._config then
                self._config:set("ui.activeTab", tabId, { silent = true })
            end
            self:refresh()
            return tabId
        end

        --------------------------------------------------------------------------------
        -- Tab 1: Dashboard (总览)
        --------------------------------------------------------------------------------

        function MainWindow:_buildDashboardTab(page)
            local track = function(c) self:_trackConnection(c) end

            local bossCard = Components.createCard(page, "Boss 预警", {
                name = "BossAlertCard",
                order = 1,
                borderColor = Theme.warning,
            })
            local bossBanner = Components.create("TextLabel", {
                Name = "BossBanner",
                Size = udim2(1, 0, 0, 24),
                BackgroundTransparency = 1,
                Text = "当前无在场 Boss",
                TextColor3 = Theme.success,
                TextSize = 13,
                Font = enumValue("Font", "GothamBold"),
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, bossCard.body)
            self._statusLabels.bossBanner = bossBanner

            local statCard = Components.createCard(page, "实时战场状态", {
                name = "BattleStatusCard",
                order = 2,
            })
            self._statusLabels.wave = Components.createStatusRow(statCard.body, "波次 / 速度", "W0 | 1x", { order = 1 })
            self._statusLabels.cash = Components.createStatusRow(statCard.body, "金钱 / 积分", "$0 | 0 Cr", { order = 2 })
            self._statusLabels.baseHp = Components.createStatusRow(statCard.body, "基地血量", "100 / 100", { order = 3 })
            self._statusLabels.controlled = Components.createStatusRow(statCard.body, "受控机甲", "无", { order = 4 })
            self._statusLabels.macroSummary = Components.createStatusRow(statCard.body, "宏引擎", "idle (0/0)", { order = 5 })
            self._statusLabels.sessionStats = Components.createStatusRow(statCard.body, "挂机战报", "0 局 (0胜 / 0负)", { order = 6 })

            local quickCard = Components.createCard(page, "五大子系统快捷总开关", {
                name = "QuickTogglesCard",
                order = 3,
            })

            local function bindQuickToggle(key, label, cfgPath, order)
                local ctrl = Components.createToggle(quickCard.body, {
                    name = "Quick_" .. key,
                    label = label,
                    value = self:_cfgGet(cfgPath, false),
                    order = order,
                    trackConnection = track,
                    onChanged = function(val)
                        self:_cfgSet(cfgPath, val)
                        self:_syncControlsFromConfig()
                    end,
                })
                self._controls["dash_" .. key] = ctrl
            end

            bindQuickToggle("unitControl", "可控单位 AI", "unitControl.enabled", 1)
            bindQuickToggle("skillScheduler", "精细技能调度", "skillScheduler.enabled", 2)
            bindQuickToggle("macro", "智能宏与运营", "macro.enabled", 3)
            bindQuickToggle("automation", "全自动刷图挂机", "automation.enabled", 4)
            bindQuickToggle("antiAfk", "Anti-AFK 防掉线", "general.antiAfk", 5)
        end

        --------------------------------------------------------------------------------
        -- Tab 2: Unit AI (可控单位)
        --------------------------------------------------------------------------------

        function MainWindow:_buildUnitTab(page)
            local track = function(c) self:_trackConnection(c) end

            local card = Components.createCard(page, "可控单位自动战斗 AI", {
                name = "UnitAICard",
                order = 1,
            })

            self._controls.unit_enabled = Components.createToggle(card.body, {
                name = "UnitEnabledToggle",
                label = "启用可控单位 AI",
                value = self:_cfgGet("unitControl.enabled", false),
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("unitControl.enabled", val)
                    self:_syncControlsFromConfig()
                end,
            })

            self._controls.unit_pilotMode = Components.createCycleSelect(card.body, {
                name = "PilotModeSelect",
                label = "接管模式 (pilotMode)",
                options = {
                    { value = "boss_only", label = "仅 Boss 接管 (boss_only)" },
                    { value = "auto", label = "全程自动 (auto)" },
                    { value = "manual_assist", label = "手动辅助 (manual_assist)" },
                },
                value = self:_cfgGet("unitControl.pilotMode", "boss_only"),
                order = 2,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("unitControl.pilotMode", val)
                end,
            })

            self._controls.unit_targetMode = Components.createCycleSelect(card.body, {
                name = "TargetModeSelect",
                label = "索敌模式 (targetMode)",
                options = {
                    { value = "boss_first", label = "Boss 优先 (boss_first)" },
                    { value = "flying_first", label = "防空优先 (flying_first)" },
                    { value = "cluster_aoe", label = "聚怪 AOE (cluster_aoe)" },
                    { value = "strongest", label = "最高血量 (strongest)" },
                    { value = "closest_to_base", label = "最靠近基地 (closest_to_base)" },
                    { value = "nearest", label = "最近目标 (nearest)" },
                },
                value = self:_cfgGet("unitControl.targetMode", "boss_first"),
                order = 3,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("unitControl.targetMode", val)
                end,
            })

            self._controls.unit_movementMode = Components.createCycleSelect(card.body, {
                name = "MovementModeSelect",
                label = "走位模式 (movementMode)",
                options = {
                    { value = "stationary", label = "原地架炮 (stationary)" },
                    { value = "leash_chase", label = "锚点追击 (leash_chase)" },
                    { value = "kite", label = "风筝拉扯 (kite)" },
                },
                value = self:_cfgGet("unitControl.movementMode", "stationary"),
                order = 4,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("unitControl.movementMode", val)
                end,
            })

            self._controls.unit_leashRadius = Components.createTextInput(card.body, {
                name = "LeashRadiusInput",
                label = "锚点半径 (leashRadius)",
                value = tostring(self:_cfgGet("unitControl.leashRadius", 80)),
                numeric = true,
                order = 5,
                trackConnection = track,
                onChanged = function(num)
                    self:_cfgSet("unitControl.leashRadius", num)
                end,
            })

            self._controls.unit_aoeRadius = Components.createTextInput(card.body, {
                name = "AoeRadiusInput",
                label = "AOE 半径 (aoeRadius)",
                value = tostring(self:_cfgGet("unitControl.aoeRadius", 120)),
                numeric = true,
                order = 6,
                trackConnection = track,
                onChanged = function(num)
                    self:_cfgSet("unitControl.aoeRadius", num)
                end,
            })

            self._controls.unit_saveUltForBoss = Components.createToggle(card.body, {
                name = "SaveUltToggle",
                label = "为 Boss 保留大招 (saveUltForBoss)",
                value = self:_cfgGet("unitControl.saveUltForBoss", true),
                order = 7,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("unitControl.saveUltForBoss", val)
                end,
            })

            local rescueCard = Components.createCard(page, "操控态防卡救援", {
                name = "UnitRescueCard",
                order = 2,
                borderColor = Theme.danger,
            })

            self._controls.unit_emergencyExit = Components.createButton(rescueCard.body, {
                name = "EmergencyExitBtn",
                text = "紧急退出当前操控（防卡选塔救援）",
                color = Theme.danger,
                order = 1,
                trackConnection = track,
                onClick = function()
                    if self._bridge and type(self._bridge.exitUnitControl) == "function" then
                        local ok, err = self._bridge:exitUnitControl(nil, { bypassThrottle = true })
                        if ok then
                            self:_setStatus("已执行紧急退出操控")
                        else
                            self:_setStatus("退出操控提示: " .. tostring(err))
                        end
                    end
                end,
            })
        end

        --------------------------------------------------------------------------------
        -- Tab 3: Skills (技能调度)
        --------------------------------------------------------------------------------

        function MainWindow:importPresetTemplate(presetId)
            if not self._skillScheduler then
                return 0
            end
            local presets = SkillScheduler.getPresetTemplates()
            local added = 0
            for i = 1, #presets do
                local p = presets[i]
                if presetId == nil or p.id == presetId then
                    self._skillScheduler:addRule(p)
                    added = added + 1
                end
            end
            self:_refreshRulesList()
            self:_setStatus("已导入技能预设模板 (" .. tostring(added) .. " 条)")
            return added
        end

        function MainWindow:pickFieldTowerName()
            if not self._scanner or type(self._scanner.getMyTowers) ~= "function" then
                self:_setStatus("扫描器不可用")
                return nil
            end
            local towers = self._scanner:getMyTowers()
            local unique = {}
            local seen = {}
            for i = 1, #towers do
                local t = towers[i]
                if t and type(t.name) == "string" and t.name ~= "" and not seen[t.name] then
                    seen[t.name] = true
                    unique[#unique + 1] = t.name
                end
            end
            if #unique == 0 then
                self:_setStatus("场上暂无己方塔")
                return nil
            end
            self._towerPickIndex = (self._towerPickIndex % #unique) + 1
            local picked = unique[self._towerPickIndex]
            if self._controls.skill_unitName then
                self._controls.skill_unitName.setValue(picked, true)
            end
            self:_setStatus("已填入场上己方塔: " .. picked)
            return picked
        end

        function MainWindow:createRuleFromBuilder()
            if not self._skillScheduler then
                return nil, "SkillScheduler unavailable"
            end
            local unitName = trim(self._controls.skill_unitName and self._controls.skill_unitName.getValue() or "*")
            if unitName == "" then
                unitName = "*"
            end
            local rawAbility = trim(self._controls.skill_ability and self._controls.skill_ability.getValue() or "1")
            local ability = tonumber(rawAbility) or (rawAbility ~= "" and rawAbility or 1)
            local waves = trim(self._controls.skill_waves and self._controls.skill_waves.getValue() or "")
            local waveDelay = tonumber(self._controls.skill_waveDelay and self._controls.skill_waveDelay.getValue()) or 0
            local reqBoss = self._controls.skill_requireBoss and self._controls.skill_requireBoss.getValue() == true
            local reqInRange = self._controls.skill_requireInRange and self._controls.skill_requireInRange.getValue() == true
            local chainGroup = self._controls.skill_chainGroup and self._controls.skill_chainGroup.getValue() or "none"
            local chainDur = tonumber(self._controls.skill_chainCooldown and self._controls.skill_chainCooldown.getValue()) or 8

            local rule = {
                name = unitName .. " [" .. tostring(ability) .. "]",
                enabled = true,
                unitName = unitName,
                ability = ability,
                conditionLogic = "AND",
                requireBoss = reqBoss,
                requireEnemyInRange = reqInRange,
            }
            if waves ~= "" then
                rule.waves = waves
            end
            if waveDelay > 0 then
                rule.waveDelaySec = waveDelay
            end
            if chainGroup ~= "none" and chainGroup ~= "" then
                rule.chainGroup = chainGroup
                rule.chainStagger = true
                rule.chainDurationSec = chainDur
            end

            local created, err = self._skillScheduler:addRule(rule)
            if created then
                self:_refreshRulesList()
                self:_setStatus("已添加规则: " .. tostring(created.name))
            else
                self:_setStatus("添加规则失败: " .. tostring(err))
            end
            return created, err
        end

        function MainWindow:_refreshRulesList()
            if self._rulesContainer == nil or not self._skillScheduler then
                return
            end
            Components.clearChildren(self._rulesContainer)
            local track = function(c) self:_trackConnection(c) end
            local rules = self._skillScheduler:getRules()
            self._controls.skill_ruleRows = {}

            if #rules == 0 then
                Components.create("TextLabel", {
                    Name = "EmptyRulesLabel",
                    Size = udim2(1, 0, 0, 22),
                    BackgroundTransparency = 1,
                    Text = "暂无规则，可上方一键导入模板或新建。",
                    TextColor3 = Theme.textMuted,
                    TextSize = 12,
                    Font = enumValue("Font", "Gotham"),
                    TextXAlignment = enumValue("TextXAlignment", "Left"),
                }, self._rulesContainer)
                return
            end

            for i = 1, #rules do
                local r = rules[i]
                local row = Components.create("Frame", {
                    Name = "RuleRow_" .. tostring(r.id),
                    Size = udim2(1, 0, 0, 32),
                    BackgroundColor3 = Theme.cardAlt,
                    BorderSizePixel = 0,
                    LayoutOrder = i,
                }, self._rulesContainer)
                Components.addCorner(row, 6)

                local summary = string.format("%s | %s [%s]", tostring(r.name or r.id), tostring(r.unitName or "*"), tostring(r.ability or 1))
                Components.create("TextLabel", {
                    Name = "RuleInfo",
                    Size = udim2(1, -112, 1, 0),
                    Position = udim2(0, 8, 0, 0),
                    BackgroundTransparency = 1,
                    Text = summary,
                    TextColor3 = Theme.text,
                    TextSize = 11,
                    Font = enumValue("Font", "Gotham"),
                    TextXAlignment = enumValue("TextXAlignment", "Left"),
                }, row)

                local toggleBtn = Components.createButton(row, {
                    name = "ToggleRule_" .. tostring(r.id),
                    size = udim2(0, 46, 0, 24),
                    text = r.enabled and "ON" or "OFF",
                    textSize = 11,
                    color = r.enabled and Theme.success or Theme.toggleOff,
                    trackConnection = track,
                    onClick = function()
                        self._skillScheduler:setRuleEnabled(r.id, not r.enabled)
                        self:_refreshRulesList()
                    end,
                })
                safeSet(toggleBtn.button, "Position", udim2(1, -100, 0.5, -12))

                local delBtn = Components.createButton(row, {
                    name = "DeleteRule_" .. tostring(r.id),
                    size = udim2(0, 44, 0, 24),
                    text = "删除",
                    textSize = 11,
                    color = Theme.danger,
                    trackConnection = track,
                    onClick = function()
                        self._skillScheduler:removeRule(r.id)
                        self:_refreshRulesList()
                    end,
                })
                safeSet(delBtn.button, "Position", udim2(1, -48, 0.5, -12))

                self._controls.skill_ruleRows[r.id] = {
                    toggle = toggleBtn,
                    delete = delBtn,
                }
            end
        end

        function MainWindow:_buildSkillsTab(page)
            local track = function(c) self:_trackConnection(c) end

            local masterCard = Components.createCard(page, "技能调度引擎与预设模板", {
                name = "SkillMasterCard",
                order = 1,
            })

            self._controls.skill_enabled = Components.createToggle(masterCard.body, {
                name = "SkillEnabledToggle",
                label = "启用技能调度引擎",
                value = self:_cfgGet("skillScheduler.enabled", false),
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("skillScheduler.enabled", val)
                    self:_syncControlsFromConfig()
                end,
            })

            local presetDefs = {
                { id = "preset_boss_in_range_burst", text = "导入: Boss 进射程爆发" },
                { id = "preset_clockman_timestop_chain", text = "导入: 时停链错峰接力" },
                { id = "preset_high_pressure_waves", text = "导入: 高压波延迟开大" },
                { id = "preset_emergency_base_control", text = "导入: 基地残血保命控制" },
            }
            self._controls.skill_presets = {}
            for i = 1, #presetDefs do
                local def = presetDefs[i]
                self._controls.skill_presets[def.id] = Components.createButton(masterCard.body, {
                    name = "Preset_" .. def.id,
                    text = def.text,
                    color = Theme.accentDim,
                    height = 26,
                    order = i + 1,
                    trackConnection = track,
                    onClick = function()
                        self:importPresetTemplate(def.id)
                    end,
                })
            end

            self._controls.skill_importAllPresets = Components.createButton(masterCard.body, {
                name = "ImportAllPresetsBtn",
                text = "一键导入全部 4 套预设模板",
                color = Theme.accent,
                height = 28,
                order = 10,
                trackConnection = track,
                onClick = function()
                    self:importPresetTemplate(nil)
                end,
            })

            local builderCard = Components.createCard(page, "可视化新建技能规则", {
                name = "SkillBuilderCard",
                order = 2,
            })

            self._controls.skill_unitName = Components.createTextInput(builderCard.body, {
                name = "RuleUnitNameInput",
                label = "单位名称",
                value = "*",
                placeholder = "如 Ultimate Clockman 或 *",
                order = 1,
                trackConnection = track,
            })

            self._controls.skill_pickTower = Components.createButton(builderCard.body, {
                name = "PickFieldTowerBtn",
                text = "从场上己方塔选择（循环填入）",
                color = Theme.cardAlt,
                height = 26,
                order = 2,
                trackConnection = track,
                onClick = function()
                    self:pickFieldTowerName()
                end,
            })

            self._controls.skill_ability = Components.createTextInput(builderCard.body, {
                name = "RuleAbilityInput",
                label = "技能槽位/名称",
                value = "1",
                placeholder = "如 1 或 TimeStop",
                order = 3,
                trackConnection = track,
            })

            self._controls.skill_waves = Components.createTextInput(builderCard.body, {
                name = "RuleWavesInput",
                label = "波次表达式",
                value = "",
                placeholder = "如 15, 20, 25-30",
                order = 4,
                trackConnection = track,
            })

            self._controls.skill_waveDelay = Components.createTextInput(builderCard.body, {
                name = "RuleWaveDelayInput",
                label = "波内延迟(秒)",
                value = "0",
                numeric = true,
                order = 5,
                trackConnection = track,
            })

            self._controls.skill_requireBoss = Components.createToggle(builderCard.body, {
                name = "RuleRequireBossToggle",
                label = "仅在 Boss 在场触发",
                value = false,
                order = 6,
                trackConnection = track,
            })

            self._controls.skill_requireInRange = Components.createToggle(builderCard.body, {
                name = "RuleRequireInRangeToggle",
                label = "需敌人进入射程",
                value = false,
                order = 7,
                trackConnection = track,
            })

            self._controls.skill_chainGroup = Components.createCycleSelect(builderCard.body, {
                name = "RuleChainGroupSelect",
                label = "控制链分组",
                options = {
                    { value = "none", label = "无 (none)" },
                    { value = "timestop", label = "时停链 (timestop)" },
                    { value = "slow", label = "减速链 (slow)" },
                },
                value = "none",
                order = 8,
                trackConnection = track,
            })

            self._controls.skill_chainCooldown = Components.createTextInput(builderCard.body, {
                name = "RuleChainCooldownInput",
                label = "链冷却/持续(秒)",
                value = "8",
                numeric = true,
                order = 9,
                trackConnection = track,
            })

            self._controls.skill_addRule = Components.createButton(builderCard.body, {
                name = "AddSkillRuleBtn",
                text = "+ 添加技能规则",
                color = Theme.success,
                order = 10,
                trackConnection = track,
                onClick = function()
                    self:createRuleFromBuilder()
                end,
            })

            local listCard = Components.createCard(page, "已配置规则列表", {
                name = "SkillRulesListCard",
                order = 3,
            })
            self._rulesContainer = listCard.body
            self:_refreshRulesList()
        end

        --------------------------------------------------------------------------------
        -- Tab 4: Macro & Economy (宏与运营)
        --------------------------------------------------------------------------------

        function MainWindow:_refreshMacroList()
            if not self._macroEngine or not self._controls.macro_select then
                return
            end
            local names = self._macroEngine:listMacros()
            local opts = {}
            for i = 1, #names do
                opts[#opts + 1] = { value = names[i], label = names[i] }
            end
            if #opts == 0 then
                opts[1] = { value = "", label = "(暂无已保存宏)" }
            end
            local current = self._selectedMacro
            if current == "" and #names > 0 then
                current = names[1]
                self._selectedMacro = current
            end
            self._controls.macro_select.setOptions(opts, current)
        end

        function MainWindow:_buildMacroTab(page)
            local track = function(c) self:_trackConnection(c) end

            local recCard = Components.createCard(page, "塔防宏录制与回放", {
                name = "MacroControlCard",
                order = 1,
            })

            self._controls.macro_enabled = Components.createToggle(recCard.body, {
                name = "MacroEnabledToggle",
                label = "启用宏引擎",
                value = self:_cfgGet("macro.enabled", false),
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("macro.enabled", val)
                    self:_syncControlsFromConfig()
                end,
            })

            self._controls.macro_nameInput = Components.createTextInput(recCard.body, {
                name = "MacroNameInput",
                label = "宏名称",
                value = self._selectedMacro ~= "" and self._selectedMacro or "farm_macro",
                placeholder = "输入宏名称",
                order = 2,
                trackConnection = track,
            })

            self._controls.macro_recordToggle = Components.createButton(recCard.body, {
                name = "MacroRecordToggleBtn",
                text = "开始录制",
                color = Theme.warning,
                order = 3,
                trackConnection = track,
                onClick = function()
                    if not self._macroEngine then
                        return
                    end
                    if self._macroEngine:isRecording() then
                        local data, err = self._macroEngine:stopRecording(true)
                        if data then
                            self._selectedMacro = data.name or self._selectedMacro
                            self:_cfgSet("macro.activeMacro", self._selectedMacro)
                            self:_refreshMacroList()
                            self:_setStatus("宏录制已保存: " .. tostring(self._selectedMacro))
                        else
                            self:_setStatus("停止录制失败: " .. tostring(err))
                        end
                    else
                        local name = trim(self._controls.macro_nameInput.getValue() or "")
                        if name == "" then
                            name = "macro_1"
                        end
                        local ok, err = self._macroEngine:startRecording(name)
                        if ok then
                            self._selectedMacro = name
                            self:_setStatus("开始录制宏: " .. name)
                        else
                            self:_setStatus("开始录制失败: " .. tostring(err))
                        end
                    end
                    self:refresh()
                end,
            })

            self._controls.macro_select = Components.createCycleSelect(recCard.body, {
                name = "MacroSelect",
                label = "已有宏列表",
                options = { { value = "", label = "(暂无已保存宏)" } },
                value = self._selectedMacro,
                order = 4,
                trackConnection = track,
                onChanged = function(val)
                    self._selectedMacro = tostring(val or "")
                    self:_cfgSet("macro.activeMacro", self._selectedMacro)
                end,
            })

            self._controls.macro_playBtn = Components.createButton(recCard.body, {
                name = "MacroPlayBtn",
                text = "开始回放",
                color = Theme.success,
                order = 5,
                trackConnection = track,
                onClick = function()
                    if not self._macroEngine then
                        return
                    end
                    local name = self._selectedMacro
                    if name == "" then
                        name = trim(self._controls.macro_nameInput.getValue() or "")
                    end
                    local ok, err = self._macroEngine:startPlayback(name)
                    self:_setStatus(ok and ("回放中: " .. tostring(name)) or ("回放失败: " .. tostring(err)))
                    self:refresh()
                end,
            })

            self._controls.macro_pauseBtn = Components.createButton(recCard.body, {
                name = "MacroPauseBtn",
                text = "暂停 / 恢复回放",
                color = Theme.accentDim,
                order = 6,
                trackConnection = track,
                onClick = function()
                    if not self._macroEngine then
                        return
                    end
                    local st = self._macroEngine:getStatus()
                    if st.state == "paused" then
                        self._macroEngine:resumePlayback()
                        self:_setStatus("已恢复宏回放")
                    elseif st.state == "playing" then
                        self._macroEngine:pausePlayback()
                        self:_setStatus("已暂停宏回放")
                    end
                    self:refresh()
                end,
            })

            self._controls.macro_stopBtn = Components.createButton(recCard.body, {
                name = "MacroStopBtn",
                text = "停止回放",
                color = Theme.danger,
                order = 7,
                trackConnection = track,
                onClick = function()
                    if self._macroEngine then
                        self._macroEngine:stopPlayback()
                        self:_setStatus("已停止宏回放")
                        self:refresh()
                    end
                end,
            })

            self._controls.macro_loop = Components.createToggle(recCard.body, {
                name = "MacroLoopToggle",
                label = "跨局循环回放 (loopMacro)",
                value = self:_cfgGet("macro.loopMacro", true),
                order = 8,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("macro.loopMacro", val)
                end,
            })

            self._controls.macro_speed = Components.createTextInput(recCard.body, {
                name = "MacroSpeedInput",
                label = "回放倍率 (playbackSpeed)",
                value = tostring(self:_cfgGet("macro.playbackSpeed", 1.0)),
                numeric = true,
                order = 9,
                trackConnection = track,
                onChanged = function(num)
                    if num > 0 then
                        self:_cfgSet("macro.playbackSpeed", num)
                    end
                end,
            })

            self._statusLabels.macroDetail = Components.createStatusRow(recCard.body, "回放进度", "idle (0/0)", { order = 10 })

            self._controls.macro_exportBtn = Components.createButton(recCard.body, {
                name = "MacroExportJsonBtn",
                text = "复制宏 JSON 到剪贴板",
                color = Theme.accent,
                order = 11,
                trackConnection = track,
                onClick = function()
                    if not self._macroEngine then
                        return
                    end
                    local name = self._selectedMacro
                    if name == "" then
                        name = trim(self._controls.macro_nameInput.getValue() or "")
                    end
                    local jsonStr, err = self._macroEngine:exportMacroJSON(name)
                    if not jsonStr then
                        self:_setStatus("导出失败: " .. tostring(err))
                        return
                    end
                    if self._env and type(self._env.SetClipboard) == "function" then
                        local okClip, clipErr = self._env.SetClipboard(jsonStr)
                        if okClip then
                            self:_setStatus("已复制宏 JSON 到剪贴板 (" .. name .. ")")
                        else
                            self:_setStatus("剪贴板不可用: " .. tostring(clipErr))
                        end
                    end
                end,
            })

            self._controls.macro_importInput = Components.createTextInput(recCard.body, {
                name = "MacroImportJsonInput",
                label = "导入 JSON",
                value = "",
                placeholder = "粘贴宏 JSON 字符串",
                order = 12,
                trackConnection = track,
            })

            self._controls.macro_importBtn = Components.createButton(recCard.body, {
                name = "MacroImportJsonBtn",
                text = "从 JSON 文本导入宏",
                color = Theme.cardAlt,
                order = 13,
                trackConnection = track,
                onClick = function()
                    if not self._macroEngine then
                        return
                    end
                    local name = trim(self._controls.macro_nameInput.getValue() or "")
                    if name == "" then
                        name = "imported_macro"
                    end
                    local raw = self._controls.macro_importInput.getValue() or ""
                    local ok, res = self._macroEngine:importMacroJSON(name, raw)
                    if ok then
                        self._selectedMacro = name
                        self:_refreshMacroList()
                        self:_setStatus("导入宏成功: " .. name)
                    else
                        self:_setStatus("导入宏失败: " .. tostring(res))
                    end
                end,
            })

            local ecoCard = Components.createCard(page, "智能经济运营", {
                name = "MacroEcoCard",
                order = 2,
            })

            self._controls.eco_autoUpgrade = Components.createToggle(ecoCard.body, {
                name = "EcoAutoUpgradeToggle",
                label = "无宏自动升级 (autoUpgrade)",
                value = self:_cfgGet("macro.autoUpgrade", false),
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("macro.autoUpgrade", val)
                end,
            })

            self._controls.eco_prioritizeEconomy = Components.createToggle(ecoCard.body, {
                name = "EcoPrioritizeToggle",
                label = "农场塔优先 (prioritizeEconomy)",
                value = self:_cfgGet("macro.prioritizeEconomy", true),
                order = 2,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("macro.prioritizeEconomy", val)
                end,
            })

            self._controls.eco_lockDjBtn = Components.createButton(ecoCard.body, {
                name = "LockDJWomanBtn",
                text = "一键锁级: DJ Woman = Lv.1",
                color = Theme.accentDim,
                order = 3,
                trackConnection = track,
                onClick = function()
                    local caps = self:_cfgGet("macro.unitLevelCaps", {}) or {}
                    caps["DJ Woman"] = 1
                    self:_cfgSet("macro.unitLevelCaps", caps)
                    self:_setStatus("已设置单位等级锁: DJ Woman = Lv.1")
                end,
            })

            self._controls.eco_unlockWave = Components.createTextInput(ecoCard.body, {
                name = "EcoUnlockWaveInput",
                label = "解锁锁级波次 (unlockCapsAtWave)",
                value = tostring(self:_cfgGet("macro.unlockCapsAtWave", 0)),
                numeric = true,
                order = 4,
                trackConnection = track,
                onChanged = function(num)
                    self:_cfgSet("macro.unlockCapsAtWave", math.max(0, math.floor(num)))
                end,
            })

            self._controls.eco_sellWave = Components.createTextInput(ecoCard.body, {
                name = "EcoSellWaveInput",
                label = "尾波卖钱塔 (autoSellEconomyWave)",
                value = tostring(self:_cfgGet("macro.autoSellEconomyWave", 0)),
                numeric = true,
                order = 5,
                trackConnection = track,
                onChanged = function(num)
                    self:_cfgSet("macro.autoSellEconomyWave", math.max(0, math.floor(num)))
                end,
            })

            self:_refreshMacroList()
        end

        --------------------------------------------------------------------------------
        -- Tab 5: Auto-Farm (自动刷图)
        --------------------------------------------------------------------------------

        function MainWindow:_buildAutomationTab(page)
            local track = function(c) self:_trackConnection(c) end

            local card = Components.createCard(page, "全自动刷图与挂机保护", {
                name = "AutoFarmCard",
                order = 1,
            })

            self._controls.auto_enabled = Components.createToggle(card.body, {
                name = "AutoEnabledToggle",
                label = "启用自动刷图挂机",
                value = self:_cfgGet("automation.enabled", false),
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.enabled", val)
                    self:_syncControlsFromConfig()
                end,
            })

            self._controls.auto_targetMap = Components.createTextInput(card.body, {
                name = "TargetMapInput",
                label = "目标地图 (targetMap)",
                value = tostring(self:_cfgGet("automation.targetMap", "")),
                placeholder = "留空则不投票",
                order = 2,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.targetMap", val)
                end,
            })

            self._controls.auto_targetDifficulty = Components.createCycleSelect(card.body, {
                name = "TargetDifficultySelect",
                label = "目标难度 (targetDifficulty)",
                options = { "Easy", "Normal", "Hard", "Insane", "Nightmare", "Endless" },
                value = self:_cfgGet("automation.targetDifficulty", "Normal"),
                order = 3,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.targetDifficulty", val)
                end,
            })

            self._controls.auto_skipWave = Components.createToggle(card.body, {
                name = "AutoSkipToggle",
                label = "自动跳波 (autoSkipWave)",
                value = self:_cfgGet("automation.autoSkipWave", false),
                order = 4,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.autoSkipWave", val)
                end,
            })

            self._controls.auto_stopSkipOnBoss = Components.createToggle(card.body, {
                name = "StopSkipOnBossToggle",
                label = "Boss 波自动停跳 (stopSkipOnBoss)",
                value = self:_cfgGet("automation.stopSkipOnBoss", true),
                order = 5,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.stopSkipOnBoss", val)
                end,
            })

            self._controls.auto_noSkipWaves = Components.createTextInput(card.body, {
                name = "NoSkipWavesInput",
                label = "禁跳波次 (noSkipWaves)",
                value = tostring(self:_cfgGet("automation.noSkipWaves", "")),
                placeholder = "如 15, 25-30",
                order = 6,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.noSkipWaves", val)
                end,
            })

            self._controls.auto_targetSpeed = Components.createCycleSelect(card.body, {
                name = "TargetSpeedSelect",
                label = "目标倍速 (targetSpeed)",
                options = {
                    { value = 0, label = "Off" },
                    { value = 1, label = "1x" },
                    { value = 2, label = "2x" },
                    { value = 3, label = "3x" },
                },
                value = self:_cfgGet("automation.targetSpeed", 0),
                order = 7,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.targetSpeed", val)
                end,
            })

            self._controls.auto_replay = Components.createToggle(card.body, {
                name = "AutoReplayToggle",
                label = "结算自动重开 (autoReplay)",
                value = self:_cfgGet("automation.autoReplay", false),
                order = 8,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.autoReplay", val)
                end,
            })

            self._controls.auto_returnLobby = Components.createToggle(card.body, {
                name = "AutoReturnLobbyToggle",
                label = "结算返回大厅 (autoReturnLobby)",
                value = self:_cfgGet("automation.autoReturnLobby", false),
                order = 9,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.autoReturnLobby", val)
                end,
            })

            self._controls.auto_antiAfk = Components.createToggle(card.body, {
                name = "AutoAntiAfkToggle",
                label = "防掉线挂机 (general.antiAfk)",
                value = self:_cfgGet("general.antiAfk", true),
                order = 10,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("general.antiAfk", val)
                    self:_syncControlsFromConfig()
                end,
            })

            self._controls.auto_lowGfx = Components.createToggle(card.body, {
                name = "LowGfxToggle",
                label = "低画质特效压制 (lowGfx)",
                value = self:_cfgGet("automation.lowGfx", false),
                order = 11,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.lowGfx", val)
                    if self._matchAutomation and type(self._matchAutomation.setLowGfx) == "function" then
                        self._matchAutomation:setLowGfx(val)
                    end
                end,
            })

            self._controls.auto_webhookUrl = Components.createTextInput(card.body, {
                name = "WebhookUrlInput",
                label = "Webhook URL",
                value = tostring(self:_cfgGet("automation.webhookUrl", "")),
                placeholder = "https://discord.com/api/webhooks/...",
                order = 12,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("automation.webhookUrl", val)
                end,
            })
        end

        --------------------------------------------------------------------------------
        -- Tab 6: Profiles & Debug (配置与调试)
        --------------------------------------------------------------------------------

        function MainWindow:_refreshProfileList()
            if not self._config or not self._controls.profile_select then
                return
            end
            local profiles = self._config:listProfiles()
            local active = self._config:getActiveProfile() or "default"
            local hasActive = false
            for i = 1, #profiles do
                if profiles[i] == active then
                    hasActive = true
                    break
                end
            end
            if not hasActive then
                profiles[#profiles + 1] = active
                table.sort(profiles)
            end
            local opts = {}
            for i = 1, #profiles do
                opts[#opts + 1] = { value = profiles[i], label = profiles[i] }
            end
            self._selectedProfile = active
            self._controls.profile_select.setOptions(opts, active)
        end

        function MainWindow:refreshSnifferPanel()
            if self._snifferContainer == nil or not self._bridge then
                return 0
            end
            Components.clearChildren(self._snifferContainer)
            local track = function(c) self:_trackConnection(c) end
            local logs = self._bridge:getSnifferLogs()
            self._controls.sniffer_rows = {}

            if #logs == 0 then
                Components.create("TextLabel", {
                    Name = "EmptySnifferLabel",
                    Size = udim2(1, 0, 0, 20),
                    BackgroundTransparency = 1,
                    Text = "暂无抓包记录（开启后点击刷新）",
                    TextColor3 = Theme.textMuted,
                    TextSize = 11,
                    Font = enumValue("Font", "Gotham"),
                    TextXAlignment = enumValue("TextXAlignment", "Left"),
                }, self._snifferContainer)
                return 0
            end

            local startIdx = math.max(1, #logs - 14)
            local order = 1
            for i = #logs, startIdx, -1 do
                local entry = logs[i]
                local argsText = ""
                if type(entry.args) == "table" and #entry.args > 0 then
                    local parts = {}
                    for j = 1, #entry.args do
                        parts[#parts + 1] = tostring(entry.args[j])
                    end
                    argsText = " (" .. table.concat(parts, ", ") .. ")"
                end
                local line = string.format("[%s] %s%s", tostring(entry.method or "Fire"), tostring(entry.path or entry.name), argsText)
                local btn = Components.createButton(self._snifferContainer, {
                    name = "SnifferItem_" .. tostring(order),
                    text = line,
                    color = Theme.cardAlt,
                    height = 24,
                    textSize = 11,
                    order = order,
                    trackConnection = track,
                    onClick = function()
                        if self._env and type(self._env.SetClipboard) == "function" then
                            local ok, err = self._env.SetClipboard(tostring(entry.path or entry.name))
                            self:_setStatus(ok and ("已复制路径: " .. tostring(entry.path)) or ("复制失败: " .. tostring(err)))
                        end
                    end,
                })
                self._controls.sniffer_rows[order] = btn
                order = order + 1
            end
            return #logs
        end

        function MainWindow:_renderLogs()
            if self._logContainer == nil then
                return
            end
            Components.clearChildren(self._logContainer)
            local total = #self._logLines
            local startIdx = math.max(1, total - 19)
            local order = 1
            for i = startIdx, total do
                local item = self._logLines[i]
                local color = Theme.textMuted
                if item.level == "ERROR" then
                    color = Theme.danger
                elseif item.level == "WARN" then
                    color = Theme.warning
                elseif item.level == "INFO" then
                    color = Theme.text
                end
                Components.create("TextLabel", {
                    Name = "LogLine_" .. tostring(order),
                    Size = udim2(1, 0, 0, 18),
                    BackgroundTransparency = 1,
                    Text = item.text,
                    TextColor3 = color,
                    TextSize = 11,
                    Font = enumValue("Font", "Code"),
                    TextXAlignment = enumValue("TextXAlignment", "Left"),
                    LayoutOrder = order,
                }, self._logContainer)
                order = order + 1
            end
        end

        function MainWindow:_buildProfilesTab(page)
            local track = function(c) self:_trackConnection(c) end

            local profCard = Components.createCard(page, "Profile 配置存档管理", {
                name = "ProfileCard",
                order = 1,
            })

            self._controls.profile_select = Components.createCycleSelect(profCard.body, {
                name = "ProfileSelect",
                label = "切换配置方案",
                options = { { value = "default", label = "default" } },
                value = self._selectedProfile,
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    if self._config and type(val) == "string" and val ~= "" then
                        self._config:loadProfile(val)
                        self._selectedProfile = val
                        self:_syncControlsFromConfig()
                        self:_refreshRulesList()
                        self:_setStatus("已切换配置方案: " .. val)
                    end
                end,
            })

            self._controls.profile_newName = Components.createTextInput(profCard.body, {
                name = "NewProfileNameInput",
                label = "新方案名称",
                value = "",
                placeholder = "如 endless_farm",
                order = 2,
                trackConnection = track,
            })

            self._controls.profile_saveAsBtn = Components.createButton(profCard.body, {
                name = "SaveAsProfileBtn",
                text = "保存为新方案 / 覆写",
                color = Theme.accent,
                order = 3,
                trackConnection = track,
                onClick = function()
                    if not self._config then
                        return
                    end
                    local name = trim(self._controls.profile_newName.getValue() or "")
                    if name == "" then
                        name = self._config:getActiveProfile()
                    end
                    local ok, err = self._config:saveProfile(name)
                    if ok then
                        self:_refreshProfileList()
                        self:_setStatus("已保存方案: " .. tostring(name))
                    else
                        self:_setStatus("保存方案失败: " .. tostring(err))
                    end
                end,
            })

            self._controls.profile_saveCurrentBtn = Components.createButton(profCard.body, {
                name = "SaveCurrentProfileBtn",
                text = "保存当前方案",
                color = Theme.success,
                order = 4,
                trackConnection = track,
                onClick = function()
                    if self._config then
                        local ok, err = self._config:saveProfile()
                        self:_setStatus(ok and "已保存当前方案" or ("保存失败: " .. tostring(err)))
                    end
                end,
            })

            self._controls.profile_deleteBtn = Components.createButton(profCard.body, {
                name = "DeleteProfileBtn",
                text = "删除当前自定义方案",
                color = Theme.danger,
                order = 5,
                trackConnection = track,
                onClick = function()
                    if not self._config then
                        return
                    end
                    local active = self._config:getActiveProfile()
                    local ok, err = self._config:deleteProfile(active)
                    if ok then
                        self:_refreshProfileList()
                        self:_syncControlsFromConfig()
                        self:_setStatus("已删除方案: " .. tostring(active))
                    else
                        self:_setStatus("删除失败: " .. tostring(err))
                    end
                end,
            })

            local sniffCard = Components.createCard(page, "Remote Sniffer 抓包调试器", {
                name = "SnifferCard",
                order = 2,
            })

            self._controls.sniffer_toggleBtn = Components.createButton(sniffCard.body, {
                name = "SnifferToggleBtn",
                text = "开启 Remote Sniffer",
                color = Theme.warning,
                order = 1,
                trackConnection = track,
                onClick = function()
                    if not self._bridge then
                        return
                    end
                    if self._bridge:isSnifferActive() then
                        self._bridge:stopSniffer()
                        self._controls.sniffer_toggleBtn.setText("开启 Remote Sniffer")
                        self:_setStatus("已停止 Remote Sniffer")
                    else
                        local ok, res = self._bridge:startSniffer(100)
                        if ok then
                            self._controls.sniffer_toggleBtn.setText("停止 Remote Sniffer")
                            self:_setStatus("Remote Sniffer 运行中")
                        else
                            self:_setStatus("开启 Sniffer 失败: " .. tostring(res))
                        end
                    end
                end,
            })

            self._controls.sniffer_refreshBtn = Components.createButton(sniffCard.body, {
                name = "SnifferRefreshBtn",
                text = "刷新抓包记录（点击条目复制路径）",
                color = Theme.accentDim,
                order = 2,
                trackConnection = track,
                onClick = function()
                    local cnt = self:refreshSnifferPanel()
                    self:_setStatus("已刷新抓包记录 (" .. tostring(cnt) .. " 条)")
                end,
            })

            self._controls.sniffer_clearBtn = Components.createButton(sniffCard.body, {
                name = "SnifferClearBtn",
                text = "清空抓包记录",
                color = Theme.cardAlt,
                order = 3,
                trackConnection = track,
                onClick = function()
                    if self._bridge then
                        self._bridge:clearSnifferLogs()
                        self:refreshSnifferPanel()
                        self:_setStatus("已清空抓包记录")
                    end
                end,
            })

            local sniffList = Components.create("Frame", {
                Name = "SnifferList",
                Size = udim2(1, 0, 0, 0),
                AutomaticSize = enumValue("AutomaticSize", "Y"),
                BackgroundTransparency = 1,
                LayoutOrder = 4,
            }, sniffCard.body)
            Components.addListLayout(sniffList, 4, "Vertical")
            self._snifferContainer = sniffList

            local logCard = Components.createCard(page, "实时运行日志与安全卸载", {
                name = "LogAndUnloadCard",
                order = 3,
            })

            self._controls.log_levelSelect = Components.createCycleSelect(logCard.body, {
                name = "LogLevelSelect",
                label = "日志级别 (general.logLevel)",
                options = { "DEBUG", "INFO", "WARN", "ERROR" },
                value = self:_cfgGet("general.logLevel", "INFO"),
                order = 1,
                trackConnection = track,
                onChanged = function(val)
                    self:_cfgSet("general.logLevel", val)
                    if self._logger then
                        self._logger:setLevel(val)
                    end
                end,
            })

            local logFrame = Components.create("Frame", {
                Name = "LogList",
                Size = udim2(1, 0, 0, 110),
                BackgroundColor3 = Theme.inputBg,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                LayoutOrder = 2,
            }, logCard.body)
            Components.addCorner(logFrame, 6)
            Components.addPadding(logFrame, 4, 6, 4, 6)
            Components.addListLayout(logFrame, 2, "Vertical")
            self._logContainer = logFrame

            self._controls.unloadBtn = Components.createButton(logCard.body, {
                name = "UnloadScriptBtn",
                text = "完全卸载脚本（Unload）",
                color = Theme.danger,
                height = 34,
                order = 3,
                trackConnection = track,
                onClick = function()
                    if self._app and type(self._app.unload) == "function" then
                        self._app:unload()
                    else
                        self:destroy()
                    end
                end,
            })

            self:_refreshProfileList()
            self:refreshSnifferPanel()
        end

        --------------------------------------------------------------------------------
        -- Config Sync & Live Refresh
        --------------------------------------------------------------------------------

        function MainWindow:_syncControlsFromConfig()
            if not self._config then
                return
            end
            local function syncVal(ctrlKey, cfgPath, defaultVal)
                local ctrl = self._controls[ctrlKey]
                if ctrl and type(ctrl.setValue) == "function" then
                    ctrl.setValue(self:_cfgGet(cfgPath, defaultVal), true)
                end
            end

            syncVal("dash_unitControl", "unitControl.enabled", false)
            syncVal("dash_skillScheduler", "skillScheduler.enabled", false)
            syncVal("dash_macro", "macro.enabled", false)
            syncVal("dash_automation", "automation.enabled", false)
            syncVal("dash_antiAfk", "general.antiAfk", true)

            syncVal("unit_enabled", "unitControl.enabled", false)
            syncVal("unit_pilotMode", "unitControl.pilotMode", "boss_only")
            syncVal("unit_targetMode", "unitControl.targetMode", "boss_first")
            syncVal("unit_movementMode", "unitControl.movementMode", "stationary")
            syncVal("unit_leashRadius", "unitControl.leashRadius", 80)
            syncVal("unit_aoeRadius", "unitControl.aoeRadius", 120)
            syncVal("unit_saveUltForBoss", "unitControl.saveUltForBoss", true)

            syncVal("skill_enabled", "skillScheduler.enabled", false)

            syncVal("macro_enabled", "macro.enabled", false)
            syncVal("macro_loop", "macro.loopMacro", true)
            syncVal("macro_speed", "macro.playbackSpeed", 1.0)
            syncVal("eco_autoUpgrade", "macro.autoUpgrade", false)
            syncVal("eco_prioritizeEconomy", "macro.prioritizeEconomy", true)
            syncVal("eco_unlockWave", "macro.unlockCapsAtWave", 0)
            syncVal("eco_sellWave", "macro.autoSellEconomyWave", 0)

            syncVal("auto_enabled", "automation.enabled", false)
            syncVal("auto_targetMap", "automation.targetMap", "")
            syncVal("auto_targetDifficulty", "automation.targetDifficulty", "Normal")
            syncVal("auto_skipWave", "automation.autoSkipWave", false)
            syncVal("auto_stopSkipOnBoss", "automation.stopSkipOnBoss", true)
            syncVal("auto_noSkipWaves", "automation.noSkipWaves", "")
            syncVal("auto_targetSpeed", "automation.targetSpeed", 0)
            syncVal("auto_replay", "automation.autoReplay", false)
            syncVal("auto_returnLobby", "automation.autoReturnLobby", false)
            syncVal("auto_antiAfk", "general.antiAfk", true)
            syncVal("auto_lowGfx", "automation.lowGfx", false)
            syncVal("auto_webhookUrl", "automation.webhookUrl", "")

            syncVal("log_levelSelect", "general.logLevel", "INFO")
        end

        function MainWindow:refresh()
            if not self._mounted or self._destroyed then
                return
            end

            local snap = self._scanner and self._scanner:getSnapshot() or nil
            local wave = snap and (snap.wave or 0) or 0
            local maxWave = snap and (snap.maxWave or 0) or 0
            local speed = snap and (snap.gameSpeed or 1) or 1
            local cash = snap and (snap.cash or 0) or 0
            local credits = snap and (snap.credits or 0) or 0
            local baseHp = snap and (snap.baseHp or 0) or 0
            local maxBaseHp = snap and (snap.maxBaseHp or 0) or 0
            local bosses = snap and snap.activeBosses or {}

            if self._pillLabel ~= nil then
                local bossFlag = (#bosses > 0) and " | BOSS" or ""
                safeSet(self._pillLabel, "Text", string.format("SD | W%d%s", wave, bossFlag))
            end

            if self._statusLabels.bossBanner ~= nil then
                if #bosses > 0 then
                    local b = bosses[1]
                    local bText = string.format("Boss 在场: %s (%s/%s)", tostring(b.name or "Boss"), formatCompactNumber(b.hp or 0), formatCompactNumber(b.maxHp or 0))
                    safeSet(self._statusLabels.bossBanner, "Text", bText)
                    safeSet(self._statusLabels.bossBanner, "TextColor3", Theme.danger)
                else
                    safeSet(self._statusLabels.bossBanner, "Text", "当前无在场 Boss")
                    safeSet(self._statusLabels.bossBanner, "TextColor3", Theme.success)
                end
            end

            if self._statusLabels.wave then
                local wStr = maxWave > 0 and string.format("W%d/%d | %sx", wave, maxWave, tostring(speed)) or string.format("W%d | %sx", wave, tostring(speed))
                self._statusLabels.wave.setValue(wStr)
            end
            if self._statusLabels.cash then
                self._statusLabels.cash.setValue(string.format("$%s | %s Cr", formatCompactNumber(cash), formatCompactNumber(credits)))
            end
            if self._statusLabels.baseHp then
                self._statusLabels.baseHp.setValue(string.format("%s / %s", formatCompactNumber(baseHp), formatCompactNumber(maxBaseHp)))
            end

            if self._statusLabels.controlled then
                local ctrl = self._scanner and self._scanner:getControlledTower() or nil
                self._statusLabels.controlled.setValue(ctrl and tostring(ctrl.name or ctrl.id) or "无")
            end

            if self._macroEngine then
                local st = self._macroEngine:getStatus()
                local macroText = string.format("%s (%d/%d)", tostring(st.state or "idle"), st.currentStep or 0, st.totalSteps or 0)
                if st.isRecording then
                    macroText = string.format("REC %s (%d步)", tostring(st.recordingName or ""), st.recordedSteps or 0)
                elseif st.waitReason and st.waitReason ~= "" then
                    macroText = macroText .. " [" .. tostring(st.waitReason) .. "]"
                end
                if self._statusLabels.macroSummary then
                    self._statusLabels.macroSummary.setValue(macroText)
                end
                if self._statusLabels.macroDetail then
                    self._statusLabels.macroDetail.setValue(macroText)
                end
                if self._controls.macro_recordToggle then
                    self._controls.macro_recordToggle.setText(st.isRecording and "停止并保存录制" or "开始录制")
                end
            end

            if self._matchAutomation and self._statusLabels.sessionStats then
                local s = self._matchAutomation:getSessionStats()
                self._statusLabels.sessionStats.setValue(string.format("%d 局 (%d胜 / %d负) +%s Cr", s.matchesPlayed or 0, s.wins or 0, s.losses or 0, formatCompactNumber(s.totalCreditsGained or 0)))
            end
        end

        --------------------------------------------------------------------------------
        -- Mount & Destroy
        --------------------------------------------------------------------------------

        function MainWindow:mount()
            if self._destroyed then
                return false, "MainWindow already destroyed"
            end
            if self._mounted then
                return true, nil
            end

            local parent = self._env and self._env.GetSecureGuiParent() or nil
            if parent == nil then
                if self._logger then
                    self._logger:warn("UI", "No secure GUI parent available; skipping UI mount.")
                end
                return false, "no gui parent available"
            end

            local screenGui = Components.create("ScreenGui", {
                Name = "SkibiDefenseUI",
                ResetOnSpawn = false,
                ZIndexBehavior = enumValue("ZIndexBehavior", "Sibling"),
                IgnoreGuiInset = true,
            }, parent)
            if screenGui == nil then
                return false, "Instance.new(ScreenGui) unavailable"
            end

            self._screenGui = screenGui
            self._containerParent = parent

            local uis = self._env and self._env.GetService("UserInputService") or nil
            local track = function(c) self:_trackConnection(c) end

            local winPos = self:_cfgGet("ui.windowPosition", { x = 80, y = 80 }) or { x = 80, y = 80 }
            local pillPos = self:_cfgGet("ui.pillPosition", { x = 24, y = 160 }) or { x = 24, y = 160 }

            local win = Components.create("Frame", {
                Name = "MainWindow",
                Size = udim2(0, 560, 0, 420),
                Position = udim2(0, winPos.x or 80, 0, winPos.y or 80),
                BackgroundColor3 = Theme.bg,
                BorderSizePixel = 0,
                Visible = self._visible,
                Active = true,
            }, screenGui)
            Components.addCorner(win, 10)
            Components.addStroke(win, Theme.border, 1)
            self._windowFrame = win

            local titleBar = Components.create("Frame", {
                Name = "TitleBar",
                Size = udim2(1, 0, 0, 38),
                BackgroundColor3 = Theme.surface,
                BorderSizePixel = 0,
                Active = true,
            }, win)
            Components.addCorner(titleBar, 10)

            local ver = self._app and self._app.Version or "1.0.0"
            Components.create("TextLabel", {
                Name = "TitleText",
                Size = udim2(1, -110, 1, 0),
                Position = udim2(0, 12, 0, 0),
                BackgroundTransparency = 1,
                Text = "Skibi Defense v" .. tostring(ver),
                TextColor3 = Theme.text,
                TextSize = 15,
                Font = enumValue("Font", "GothamBold"),
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, titleBar)

            local minBtn = Components.createButton(titleBar, {
                name = "MinimizeBtn",
                size = udim2(0, 72, 0, 24),
                text = "最小化",
                textSize = 12,
                color = Theme.cardAlt,
                trackConnection = track,
                onClick = function()
                    self:setVisible(false)
                end,
            })
            safeSet(minBtn.button, "Position", udim2(1, -82, 0.5, -12))
            self._controls.minimizeBtn = minBtn

            Components.attachDrag(titleBar, win, {
                userInputService = uis,
                trackConnection = track,
                onDragEnd = function(x, y)
                    self:_cfgSet("ui.windowPosition", { x = x, y = y })
                end,
            })

            local sidebar = Components.create("Frame", {
                Name = "Sidebar",
                Size = udim2(0, 124, 1, -64),
                Position = udim2(0, 8, 0, 44),
                BackgroundColor3 = Theme.surface,
                BorderSizePixel = 0,
            }, win)
            Components.addCorner(sidebar, 8)
            Components.addPadding(sidebar, 6, 6, 6, 6)
            Components.addListLayout(sidebar, 6, "Vertical")

            local contentHost = Components.create("Frame", {
                Name = "ContentHost",
                Size = udim2(1, -148, 1, -64),
                Position = udim2(0, 140, 0, 44),
                BackgroundTransparency = 1,
            }, win)

            for i = 1, #TAB_DEFS do
                local def = TAB_DEFS[i]
                local tabBtn = Components.create("TextButton", {
                    Name = "TabBtn_" .. def.id,
                    Size = udim2(1, 0, 0, 32),
                    BackgroundColor3 = Theme.cardAlt,
                    BorderSizePixel = 0,
                    Text = def.label,
                    TextColor3 = Theme.textMuted,
                    TextSize = 13,
                    Font = enumValue("Font", "GothamSemibold"),
                    LayoutOrder = i,
                }, sidebar)
                Components.addCorner(tabBtn, 6)
                safeConnect(tabBtn.MouseButton1Click, function()
                    self:selectTab(def.id)
                end, track)
                self._tabButtons[def.id] = tabBtn

                local page = Components.create("ScrollingFrame", {
                    Name = "TabPage_" .. def.id,
                    Size = udim2(1, 0, 1, 0),
                    BackgroundTransparency = 1,
                    BorderSizePixel = 0,
                    ScrollBarThickness = 4,
                    AutomaticCanvasSize = enumValue("AutomaticSize", "Y"),
                    Visible = false,
                }, contentHost)
                Components.addPadding(page, 2, 4, 8, 2)
                Components.addListLayout(page, 8, "Vertical")
                self._tabPages[def.id] = page
            end

            local footerStatus = Components.create("TextLabel", {
                Name = "FooterStatus",
                Size = udim2(1, -16, 0, 18),
                Position = udim2(0, 10, 1, -20),
                BackgroundTransparency = 1,
                Text = "就绪 | 快捷键 RightShift 显隐",
                TextColor3 = Theme.textMuted,
                TextSize = 11,
                Font = enumValue("Font", "Gotham"),
                TextXAlignment = enumValue("TextXAlignment", "Left"),
            }, win)
            self._statusLabels.footerStatus = footerStatus

            self:_buildDashboardTab(self._tabPages.general)
            self:_buildUnitTab(self._tabPages.unit)
            self:_buildSkillsTab(self._tabPages.skills)
            self:_buildMacroTab(self._tabPages.macro)
            self:_buildAutomationTab(self._tabPages.automation)
            self:_buildProfilesTab(self._tabPages.profiles)

            local pill = Components.create("TextButton", {
                Name = "FloatingPill",
                Size = udim2(0, 118, 0, 34),
                Position = udim2(0, pillPos.x or 24, 0, pillPos.y or 160),
                BackgroundColor3 = Theme.pillBg,
                BorderSizePixel = 0,
                Text = "SD | W0",
                TextColor3 = Theme.text,
                TextSize = 12,
                Font = enumValue("Font", "GothamBold"),
                Visible = not self._visible,
                Active = true,
            }, screenGui)
            Components.addCorner(pill, 17)
            Components.addStroke(pill, Theme.accent, 1)
            self._pillFrame = pill
            self._pillLabel = pill

            safeConnect(pill.MouseButton1Click, function()
                self:setVisible(true)
            end, track)

            Components.attachDrag(pill, pill, {
                userInputService = uis,
                trackConnection = track,
                onTap = function()
                    self:setVisible(true)
                end,
                onDragEnd = function(x, y)
                    self:_cfgSet("ui.pillPosition", { x = x, y = y })
                end,
            })

            if uis ~= nil then
                safeConnect(uis.InputBegan, function(input, gameProcessedEvent)
                    if self._destroyed or gameProcessedEvent == true then
                        return
                    end
                    if type(uis.GetFocusedTextBox) == "function" then
                        local okFocus, focused = pcall(function()
                            return uis:GetFocusedTextBox()
                        end)
                        if okFocus and focused ~= nil then
                            return
                        end
                    end
                    if input == nil or not isKeyboardInput(input.UserInputType) then
                        return
                    end
                    local toggleKey = self:_cfgGet("ui.toggleKey", "RightShift")
                    if keyMatchesName(input.KeyCode, toggleKey) then
                        self:toggleVisible()
                    end
                end, track)
            end

            if self._logger and type(self._logger.subscribe) == "function" then
                local existing = self._logger:getEntries({ limit = 20 })
                for i = 1, #existing do
                    local e = existing[i]
                    self._logLines[#self._logLines + 1] = {
                        level = e.level,
                        text = string.format("[%s][%s] %s", tostring(e.level or "INFO"), tostring(e.tag or "App"), tostring(e.message or "")),
                    }
                end
                self:_renderLogs()
                self._logUnsub = self._logger:subscribe(function(entry)
                    if self._destroyed then
                        return
                    end
                    self._logLines[#self._logLines + 1] = {
                        level = entry.level,
                        text = string.format("[%s][%s] %s", tostring(entry.level or "INFO"), tostring(entry.tag or "App"), tostring(entry.message or "")),
                    }
                    if #self._logLines > 60 then
                        table.remove(self._logLines, 1)
                    end
                    self:_renderLogs()
                end)
            end

            self:_trackEvent("config:loaded", function()
                self:_syncControlsFromConfig()
                self:_refreshProfileList()
                self:_refreshRulesList()
            end)

            if self._eventBus and type(self._eventBus.startLoop) == "function" then
                self._refreshLoop = self._eventBus:startLoop(0.5, function()
                    self:refresh()
                end, "ui_refresh_loop")
            end

            self._mounted = true
            self:selectTab(self._activeTab)
            self:setVisible(self._visible)
            self:refresh()

            if self._logger then
                self._logger:info("UI", "MainWindow mounted to %s.", tostring(parent.Name or "SecureGui"))
            end
            return true, nil
        end

        function MainWindow:destroy()
            if self._destroyed then
                return
            end
            self._destroyed = true
            self._mounted = false

            if self._refreshLoop and type(self._refreshLoop.stop) == "function" then
                pcall(function()
                    self._refreshLoop:stop()
                end)
            end
            self._refreshLoop = nil

            if type(self._logUnsub) == "function" then
                pcall(self._logUnsub)
            end
            self._logUnsub = nil

            for i = 1, #self._eventSubs do
                local sub = self._eventSubs[i]
                if sub and type(sub.Disconnect) == "function" then
                    pcall(function()
                        sub:Disconnect()
                    end)
                end
            end
            self._eventSubs = {}

            for i = 1, #self._connections do
                local conn = self._connections[i]
                if conn and type(conn.Disconnect) == "function" then
                    pcall(function()
                        conn:Disconnect()
                    end)
                end
            end
            self._connections = {}

            if self._screenGui ~= nil then
                local gui = self._screenGui
                self._screenGui = nil
                pcall(function()
                    if type(gui.Destroy) == "function" then
                        gui:Destroy()
                    else
                        gui.Parent = nil
                    end
                end)
            end

            self._windowFrame = nil
            self._pillFrame = nil
            self._pillLabel = nil
            self._containerParent = nil
        end

        return MainWindow
    end
    return Import("init")
end

return __SKIBI_DEFENSE_BUNDLE__()
