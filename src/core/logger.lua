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
