--- Lightweight offline Roblox mock environment for Lua 5.1 / Luau unit tests.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local MockRoblox = {}

local unpackFn = table.unpack or unpack

--------------------------------------------------------------------------------
-- Mock Signal & Connection (RBXScriptSignal / RBXScriptConnection)
--------------------------------------------------------------------------------

local function createSignal()
    local signal = {
        _listeners = {},
        _nextId = 1,
    }

    function signal:Connect(fn)
        local id = self._nextId
        self._nextId = id + 1
        local conn = {
            Connected = true,
            _fn = fn,
        }
        function conn:Disconnect()
            if conn.Connected then
                conn.Connected = false
                signal._listeners[id] = nil
            end
        end
        self._listeners[id] = conn
        return conn
    end

    function signal:Fire(...)
        local snapshot = {}
        for _, conn in pairs(self._listeners) do
            if conn.Connected then
                snapshot[#snapshot + 1] = conn
            end
        end
        for i = 1, #snapshot do
            if snapshot[i].Connected then
                snapshot[i]._fn(...)
            end
        end
    end

    function signal:GetConnectionCount()
        local count = 0
        for _, conn in pairs(self._listeners) do
            if conn.Connected then
                count = count + 1
            end
        end
        return count
    end

    return signal
end

MockRoblox.createSignal = createSignal

--------------------------------------------------------------------------------
-- Mock Task Scheduler (Deterministic Stepping)
--------------------------------------------------------------------------------

local function createTaskScheduler()
    local scheduler = {
        _now = 0,
        _sleeping = {}, -- { { co = thread, wakeAt = number, cancelled = false } }
        _cancelled = {},
    }

    local function resumeCoroutine(co, ...)
        if scheduler._cancelled[co] then
            return
        end
        if coroutine.status(co) == "dead" then
            return
        end
        local ok, err = coroutine.resume(co, ...)
        if not ok then
            error(err, 0)
        end
    end

    local taskLib = {}

    function taskLib.spawn(fn, ...)
        local co = coroutine.create(fn)
        resumeCoroutine(co, ...)
        return co
    end

    function taskLib.defer(fn, ...)
        local args = { n = select("#", ...), ... }
        local co = coroutine.create(function()
            fn(unpackFn(args, 1, args.n))
        end)
        scheduler._sleeping[#scheduler._sleeping + 1] = {
            co = co,
            wakeAt = scheduler._now,
            cancelled = false,
        }
        return co
    end

    function taskLib.delay(sec, fn, ...)
        local args = { n = select("#", ...), ... }
        local co = coroutine.create(function()
            fn(unpackFn(args, 1, args.n))
        end)
        scheduler._sleeping[#scheduler._sleeping + 1] = {
            co = co,
            wakeAt = scheduler._now + (sec or 0),
            cancelled = false,
        }
        return co
    end

    function taskLib.wait(sec)
        local co = coroutine.running()
        if not co then
            return sec or 0
        end
        local duration = sec or 0
        scheduler._sleeping[#scheduler._sleeping + 1] = {
            co = co,
            wakeAt = scheduler._now + duration,
            cancelled = false,
        }
        return coroutine.yield()
    end

    function taskLib.cancel(co)
        if co ~= nil then
            scheduler._cancelled[co] = true
            for i = 1, #scheduler._sleeping do
                if scheduler._sleeping[i].co == co then
                    scheduler._sleeping[i].cancelled = true
                end
            end
        end
    end

    function scheduler:step(dt)
        self._now = self._now + (dt or 0)
        local due = {}
        local remaining = {}
        for i = 1, #self._sleeping do
            local item = self._sleeping[i]
            if not item.cancelled and not self._cancelled[item.co] then
                if item.wakeAt <= self._now then
                    due[#due + 1] = item
                else
                    remaining[#remaining + 1] = item
                end
            end
        end
        self._sleeping = remaining
        for i = 1, #due do
            local item = due[i]
            if not item.cancelled and not self._cancelled[item.co] then
                resumeCoroutine(item.co, dt or 0)
            end
        end
    end

    function scheduler:pendingCount()
        local c = 0
        for i = 1, #self._sleeping do
            local item = self._sleeping[i]
            if not item.cancelled and not self._cancelled[item.co] then
                c = c + 1
            end
        end
        return c
    end

    return taskLib, scheduler
end

--------------------------------------------------------------------------------
-- Mock Executor Filesystem
--------------------------------------------------------------------------------

local function createExecutorFS()
    local folders = {}
    local files = {}

    local function norm(p)
        return tostring(p):gsub("\\", "/"):gsub("^/+", ""):gsub("/+$", "")
    end

    local api = {}
    api._folders = folders
    api._files = files

    api.isfolder = function(p)
        return folders[norm(p)] == true
    end

    api.makefolder = function(p)
        folders[norm(p)] = true
    end

    api.isfile = function(p)
        return files[norm(p)] ~= nil
    end

    api.readfile = function(p)
        local key = norm(p)
        if files[key] == nil then
            error("File does not exist: " .. key, 0)
        end
        return files[key]
    end

    api.writefile = function(p, content)
        files[norm(p)] = tostring(content)
    end

    api.delfile = function(p)
        local key = norm(p)
        if files[key] == nil then
            error("File does not exist: " .. key, 0)
        end
        files[key] = nil
    end

    api.listfiles = function(p)
        local prefix = norm(p) .. "/"
        local plen = #prefix
        local out = {}
        for k, _ in pairs(files) do
            if k:sub(1, plen) == prefix then
                local rest = k:sub(plen + 1)
                if not rest:find("/", 1, true) then
                    out[#out + 1] = k
                end
            end
        end
        table.sort(out)
        return out
    end

    return api
end

--------------------------------------------------------------------------------
-- Environment Install / Reset & Source Import Loader
--------------------------------------------------------------------------------

local MANAGED_GLOBALS = {
    "game",
    "task",
    "getgenv",
    "isfolder",
    "makefolder",
    "isfile",
    "readfile",
    "writefile",
    "delfile",
    "listfiles",
    "firesignal",
    "hookmetamethod",
    "Import",
}

local savedGlobals = nil

--- Installs a clean mock Roblox environment into _G.
--- @param opts table|nil { placeId, withExecutorFS, withHttpService, withVirtualInput, withFiresignal }
--- @return table context { genv, scheduler, fs, game }
function MockRoblox.install(opts)
    opts = opts or {}

    if not savedGlobals then
        savedGlobals = {}
        for i = 1, #MANAGED_GLOBALS do
            local k = MANAGED_GLOBALS[i]
            savedGlobals[k] = _G[k]
        end
    end

    -- Reset managed globals first
    for i = 1, #MANAGED_GLOBALS do
        _G[MANAGED_GLOBALS[i]] = nil
    end

    local genv = {}
    _G.getgenv = function()
        return genv
    end

    local taskLib, scheduler = createTaskScheduler()
    _G.task = taskLib

    local services = {}
    if opts.withVirtualInput ~= false then
        services.VirtualInputManager = { Name = "VirtualInputManager" }
        services.VirtualUser = { Name = "VirtualUser" }
    end
    if opts.withHttpService then
        services.HttpService = opts.httpServiceMock
    end

    local mockGame = {
        PlaceId = opts.placeId ~= nil and opts.placeId or 15444929588,
    }
    function mockGame:GetService(name)
        return services[name]
    end
    _G.game = mockGame

    local fsApi = nil
    if opts.withExecutorFS then
        fsApi = createExecutorFS()
        _G.isfolder = fsApi.isfolder
        _G.makefolder = fsApi.makefolder
        _G.isfile = fsApi.isfile
        _G.readfile = fsApi.readfile
        _G.writefile = fsApi.writefile
        _G.delfile = fsApi.delfile
        _G.listfiles = fsApi.listfiles
    end

    if opts.withFiresignal then
        _G.firesignal = function() end
    end

    return {
        genv = genv,
        scheduler = scheduler,
        fs = fsApi,
        game = mockGame,
    }
end

--- Restores original globals.
function MockRoblox.reset()
    if savedGlobals then
        for i = 1, #MANAGED_GLOBALS do
            local k = MANAGED_GLOBALS[i]
            _G[k] = savedGlobals[k]
        end
        savedGlobals = nil
    end
end

--- Creates a fresh Import(name) loader pointing to srcRoot (default "src").
--- @param srcRoot string|nil
--- @return function
function MockRoblox.createImport(srcRoot)
    local root = (srcRoot or "src"):gsub("/+$", "")
    local cache = {}
    local loading = {}
    local nilSentinel = {}

    local function Import(name)
        local key = tostring(name):gsub("\\", "/"):gsub("^%./", ""):gsub("^src/", ""):gsub("%.lua$", "")
        local cached = cache[key]
        if cached ~= nil then
            if cached == nilSentinel then
                return nil
            end
            return cached
        end
        if loading[key] then
            error("Circular dependency detected while importing '" .. key .. "'", 0)
        end
        local path = root .. "/" .. key .. ".lua"
        local chunk, loadErr = loadfile(path)
        if not chunk then
            error("Failed to load module '" .. key .. "' from '" .. path .. "': " .. tostring(loadErr), 0)
        end
        loading[key] = true
        local ok, res = pcall(chunk)
        loading[key] = nil
        if not ok then
            error(res, 0)
        end
        if res == nil then
            cache[key] = nilSentinel
            return nil
        end
        cache[key] = res
        return res
    end

    _G.Import = Import
    return Import
end

return MockRoblox
