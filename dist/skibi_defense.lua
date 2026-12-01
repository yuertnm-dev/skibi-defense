--[[
    Skibi Defense Automation Suite (Bundled Single-File Distribution)
    AUTO-GENERATED FILE - DO NOT EDIT DIRECTLY.
    Edit modular sources under src/ and rebuild with: python3 tools/bundle.py
    Version: 0.1.0
    Entry: init
    Modules: 5
    Source-SHA256: c669037ef803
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
            },
            skillScheduler = {
                enabled = false,
                tickInterval = 0.25,
                rules = {},
            },
            macro = {
                enabled = false,
                activeMacro = "",
                recordMode = false,
                playbackSpeed = 1.0,
                autoRetryOnFail = true,
            },
            automation = {
                enabled = false,
                autoReady = false,
                autoSkipWave = false,
                autoReplay = false,
                autoReturnLobby = false,
                targetMap = "",
                targetDifficulty = "Normal",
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
                filesystem = hasFs,
                httpService = hasHttpJson,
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

    -- Module: init
    __MODULES["init"] = function(Import)
        --- Skibi Defense Automation Suite - Entrypoint & Hot-Reload Bootstrapper.
        --- Strictly compatible with Lua 5.1 and Roblox Luau.

        local Env = Import("core/env")
        local Logger = Import("core/logger")
        local EventBus = Import("core/event_bus")
        local Config = Import("core/config")

        local App = {}
        App.__index = App

        App.Name = "SkibiDefense"
        App.Version = "0.1.0"

        --- Known Skibi Defense PlaceIds (Lobby / Match sub-places can be extended here).
        --- PlaceId 0 represents offline / Roblox Studio testing environments.
        App.SupportedPlaceIds = {
            [15444929588] = "Skibi Defense Lobby",
            [15860930970] = "Skibi Defense Match",
        }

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

            local self = setmetatable({
                Name = App.Name,
                Version = App.Version,
                PlaceId = placeId,
                DevMode = devMode,
                StrictPlaceCheck = bootOpts.strictPlaceCheck == true,
                State = "initialized",
                Env = Env,
                Logger = logger,
                EventBus = eventBus,
                Config = config,
            }, App)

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
    return Import("init")
end

return __SKIBI_DEFENSE_BUNDLE__()
