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
