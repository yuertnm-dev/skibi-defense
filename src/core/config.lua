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
