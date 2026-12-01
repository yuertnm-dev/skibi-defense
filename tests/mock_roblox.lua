--- Lightweight offline Roblox mock environment for Lua 5.1 / Luau unit tests.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local MockRoblox = {}

local unpackFn = table.unpack or unpack

--------------------------------------------------------------------------------
-- Mock Vector3 & CFrame
--------------------------------------------------------------------------------

local Vector3MT = {}
Vector3MT.__index = function(self, key)
    if key == "Magnitude" then
        return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
    elseif key == "Unit" then
        local mag = math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
        if mag <= 1e-9 then
            return MockRoblox.Vector3.new(0, 0, 0)
        end
        return MockRoblox.Vector3.new(self.X / mag, self.Y / mag, self.Z / mag)
    elseif key == "Dot" then
        return function(a, b)
            return a.X * b.X + a.Y * b.Y + a.Z * b.Z
        end
    end
    return rawget(self, key)
end
Vector3MT.__sub = function(a, b)
    return MockRoblox.Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
Vector3MT.__add = function(a, b)
    return MockRoblox.Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end

MockRoblox.Vector3 = {}
function MockRoblox.Vector3.new(x, y, z)
    return setmetatable({
        X = x or 0,
        Y = y or 0,
        Z = z or 0,
    }, Vector3MT)
end

MockRoblox.CFrame = {}
function MockRoblox.CFrame.new(x, y, z)
    local pos = MockRoblox.Vector3.new(x or 0, y or 0, z or 0)
    return {
        Position = pos,
        X = pos.X,
        Y = pos.Y,
        Z = pos.Z,
    }
end

MockRoblox.Color3 = {
    fromRGB = function(r, g, b)
        return { R = (r or 0) / 255, G = (g or 0) / 255, B = (b or 0) / 255 }
    end,
    new = function(r, g, b)
        return { R = r or 0, G = g or 0, B = b or 0 }
    end,
}

MockRoblox.UDim = {
    new = function(scale, offset)
        return { Scale = scale or 0, Offset = offset or 0 }
    end,
}

MockRoblox.UDim2 = {
    new = function(sx, ox, sy, oy)
        return {
            X = { Scale = sx or 0, Offset = ox or 0 },
            Y = { Scale = sy or 0, Offset = oy or 0 },
        }
    end,
}

local function createEnumGroup(groupName)
    return setmetatable({}, {
        __index = function(tbl, itemName)
            local item = { Name = itemName, EnumType = groupName }
            setmetatable(item, {
                __tostring = function()
                    return "Enum." .. groupName .. "." .. itemName
                end,
            })
            rawset(tbl, itemName, item)
            return item
        end,
    })
end

MockRoblox.Enum = setmetatable({}, {
    __index = function(tbl, groupName)
        local grp = createEnumGroup(groupName)
        rawset(tbl, groupName, grp)
        return grp
    end,
})

--------------------------------------------------------------------------------
-- Mock Instance Tree
--------------------------------------------------------------------------------

local createSignal

local GUI_CLASSES = {
    ScreenGui = true,
    Frame = true,
    ScrollingFrame = true,
    TextButton = true,
    TextLabel = true,
    TextBox = true,
    UIListLayout = true,
    UICorner = true,
    UIStroke = true,
    UIPadding = true,
}

local function createInstance(className, name, props)
    local parentRef = nil
    local inst = {
        ClassName = className or "Folder",
        Name = name or (className or "Instance"),
        _children = {},
        _attributes = {},
        _destroyed = false,
    }

    if GUI_CLASSES[inst.ClassName] then
        inst.Visible = true
        inst.Text = ""
        inst.Position = MockRoblox.UDim2.new(0, 0, 0, 0)
        inst.Size = MockRoblox.UDim2.new(0, 0, 0, 0)
        inst.InputBegan = createSignal()
        inst.InputChanged = createSignal()
        inst.InputEnded = createSignal()
        if inst.ClassName == "TextButton" then
            inst.MouseButton1Click = createSignal()
        elseif inst.ClassName == "TextBox" then
            inst.FocusLost = createSignal()
        end
    end

    local function detachFromParent()
        if parentRef ~= nil and type(parentRef._children) == "table" then
            for i = 1, #parentRef._children do
                if parentRef._children[i] == inst then
                    table.remove(parentRef._children, i)
                    break
                end
            end
        end
        parentRef = nil
    end

    local function setParent(newParent)
        if newParent == parentRef then
            return
        end
        detachFromParent()
        parentRef = newParent
        if newParent ~= nil and type(newParent._children) == "table" then
            newParent._children[#newParent._children + 1] = inst
        end
    end

    setmetatable(inst, {
        __index = function(_, key)
            if key == "Parent" then
                return parentRef
            end
            return nil
        end,
        __newindex = function(tbl, key, value)
            if key == "Parent" then
                setParent(value)
                return
            end
            rawset(tbl, key, value)
        end,
    })

    if type(props) == "table" then
        for k, v in pairs(props) do
            inst[k] = v
        end
    end

    function inst:AddChild(child)
        child.Parent = self
        return child
    end

    function inst:RemoveChild(child)
        for i = 1, #self._children do
            if self._children[i] == child then
                child.Parent = nil
                return true
            end
        end
        return false
    end

    function inst:Destroy()
        if self._destroyed then
            return
        end
        self._destroyed = true
        local kids = self:GetChildren()
        for i = 1, #kids do
            if type(kids[i].Destroy) == "function" then
                kids[i]:Destroy()
            else
                kids[i].Parent = nil
            end
        end
        self.Parent = nil
    end

    function inst:GetChildren()
        local copy = {}
        for i = 1, #self._children do
            copy[i] = self._children[i]
        end
        return copy
    end

    function inst:GetDescendants()
        local out = {}
        local function collect(node)
            for i = 1, #node._children do
                local c = node._children[i]
                out[#out + 1] = c
                collect(c)
            end
        end
        collect(self)
        return out
    end

    function inst:FindFirstChild(targetName, recursive)
        for i = 1, #self._children do
            local c = self._children[i]
            if c.Name == targetName then
                return c
            end
        end
        if recursive then
            for i = 1, #self._children do
                local found = self._children[i]:FindFirstChild(targetName, true)
                if found then
                    return found
                end
            end
        end
        return nil
    end

    function inst:SetAttribute(k, v)
        self._attributes[k] = v
    end

    function inst:GetAttribute(k)
        return self._attributes[k]
    end

    function inst:GetFullName()
        local parts = {}
        local cur = self
        while cur ~= nil do
            table.insert(parts, 1, cur.Name)
            cur = cur.Parent
        end
        return table.concat(parts, ".")
    end

    function inst:GetPivot()
        if self.CFrame then
            return self.CFrame
        end
        if self.Position then
            return MockRoblox.CFrame.new(self.Position.X or self.Position.x or 0, self.Position.Y or self.Position.y or 0, self.Position.Z or self.Position.z or 0)
        end
        return MockRoblox.CFrame.new(0, 0, 0)
    end

    return inst
end

MockRoblox.createInstance = createInstance

--------------------------------------------------------------------------------
-- Mock Signal & Connection (RBXScriptSignal / RBXScriptConnection)
--------------------------------------------------------------------------------

createSignal = function()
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
        _sleeping = {},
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

    api.isfolder = function(p) return folders[norm(p)] == true end
    api.makefolder = function(p) folders[norm(p)] = true end
    api.isfile = function(p) return files[norm(p)] ~= nil end
    api.readfile = function(p)
        local key = norm(p)
        if files[key] == nil then
            error("File does not exist: " .. key, 0)
        end
        return files[key]
    end
    api.writefile = function(p, content) files[norm(p)] = tostring(content) end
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
    "gethui",
    "setclipboard",
    "toclipboard",
    "isfolder",
    "makefolder",
    "isfile",
    "readfile",
    "writefile",
    "delfile",
    "listfiles",
    "firesignal",
    "hookmetamethod",
    "getnamecallmethod",
    "request",
    "http_request",
    "syn",
    "fluxus",
    "Vector3",
    "CFrame",
    "Color3",
    "UDim",
    "UDim2",
    "Enum",
    "Instance",
    "Import",
}

local savedGlobals = nil

function MockRoblox.install(opts)
    opts = opts or {}

    if not savedGlobals then
        savedGlobals = {}
        for i = 1, #MANAGED_GLOBALS do
            local k = MANAGED_GLOBALS[i]
            savedGlobals[k] = _G[k]
        end
    end

    for i = 1, #MANAGED_GLOBALS do
        _G[MANAGED_GLOBALS[i]] = nil
    end

    _G.Vector3 = MockRoblox.Vector3
    _G.CFrame = MockRoblox.CFrame
    _G.Color3 = MockRoblox.Color3
    _G.UDim = MockRoblox.UDim
    _G.UDim2 = MockRoblox.UDim2
    _G.Enum = MockRoblox.Enum
    _G.Instance = {
        new = function(className, parent)
            local obj = createInstance(className, className)
            if parent ~= nil then
                obj.Parent = parent
            end
            return obj
        end,
    }

    local genv = {}
    _G.getgenv = function()
        return genv
    end

    local taskLib, scheduler = createTaskScheduler()
    _G.task = taskLib

    -- Namecall hook simulation for Remote Sniffer tests
    local currentMethod = nil
    local originalNamecall = function(target, ...)
        if currentMethod == "FireServer" and type(target._rawFireServer) == "function" then
            return target._rawFireServer(target, ...)
        elseif currentMethod == "InvokeServer" and type(target._rawInvokeServer) == "function" then
            return target._rawInvokeServer(target, ...)
        end
        return nil
    end
    local hookState = {
        originalNamecall = originalNamecall,
        currentNamecall = originalNamecall,
    }

    local function createRemoteEvent(name)
        local rem = createInstance("RemoteEvent", name)
        rem.calls = {}
        rem._rawFireServer = function(self, ...)
            self.calls[#self.calls + 1] = { n = select("#", ...), ... }
        end
        function rem:FireServer(...)
            local prev = currentMethod
            currentMethod = "FireServer"
            local ok, res = pcall(hookState.currentNamecall, self, ...)
            currentMethod = prev
            if not ok then
                error(res, 0)
            end
            return res
        end
        return rem
    end

    local function createRemoteFunction(name, handler)
        local rem = createInstance("RemoteFunction", name)
        rem.calls = {}
        rem._rawInvokeServer = function(self, ...)
            self.calls[#self.calls + 1] = { n = select("#", ...), ... }
            if type(handler) == "function" then
                return handler(...)
            end
            return true
        end
        function rem:InvokeServer(...)
            local prev = currentMethod
            currentMethod = "InvokeServer"
            local ok, res = pcall(hookState.currentNamecall, self, ...)
            currentMethod = prev
            if not ok then
                error(res, 0)
            end
            return res
        end
        return rem
    end

    -- Services: Workspace, ReplicatedStorage, Players, VirtualInputManager, VirtualUser
    local workspace = createInstance("Workspace", "Workspace")
    local replicatedStorage = createInstance("ReplicatedStorage", "ReplicatedStorage")
    local players = createInstance("Players", "Players")
    local localPlayer = createInstance("Player", opts.playerName or "LocalTester", {
        UserId = opts.userId or 1001,
        Idled = createSignal(),
    })
    local playerGui = createInstance("PlayerGui", "PlayerGui")
    localPlayer:AddChild(playerGui)
    localPlayer.PlayerGui = playerGui
    players.LocalPlayer = localPlayer

    local inputLog = {
        keys = {},
        clicks = {},
        antiAfk = {},
    }
    local httpRequests = {}
    local clipboardHistory = {}
    local focusedTextBox = nil
    local userInputService = {
        Name = "UserInputService",
        InputBegan = createSignal(),
        InputChanged = createSignal(),
        InputEnded = createSignal(),
        GetFocusedTextBox = function()
            return focusedTextBox
        end,
        SetFocusedTextBox = function(_, tb)
            focusedTextBox = tb
        end,
    }
    local coreGui = nil
    if opts.withCoreGui then
        coreGui = createInstance("CoreGui", "CoreGui")
    end
    local huiContainer = nil
    if opts.withGethui then
        huiContainer = createInstance("Folder", "HiddenUI")
        _G.gethui = function()
            return huiContainer
        end
    end
    if opts.withClipboard then
        local clipFn = function(txt)
            clipboardHistory[#clipboardHistory + 1] = tostring(txt)
        end
        if opts.clipboardProvider == "toclipboard" then
            _G.toclipboard = clipFn
        else
            _G.setclipboard = clipFn
        end
    end

    local services = {
        Workspace = workspace,
        ReplicatedStorage = replicatedStorage,
        Players = players,
        UserInputService = userInputService,
        CoreGui = coreGui,
    }

    if opts.withVirtualInput ~= false then
        services.VirtualInputManager = {
            Name = "VirtualInputManager",
            SendKeyEvent = function(_, isDown, keyCode, _isRepeated, _target)
                local keyStr = (type(keyCode) == "table" and keyCode.Name ~= nil) and tostring(keyCode.Name) or tostring(keyCode)
                inputLog.keys[#inputLog.keys + 1] = { isDown = isDown, key = keyStr }
            end,
            SendMouseButtonEvent = function(_, x, y, btn, isDown)
                inputLog.clicks[#inputLog.clicks + 1] = { x = x, y = y, button = btn, isDown = isDown }
            end,
        }
        services.VirtualUser = {
            Name = "VirtualUser",
            CaptureController = function()
                inputLog.antiAfk[#inputLog.antiAfk + 1] = { action = "CaptureController" }
            end,
            ClickButton2 = function(_, pos)
                inputLog.antiAfk[#inputLog.antiAfk + 1] = { action = "ClickButton2", pos = pos }
            end,
        }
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
        _G.firesignal = function(sig)
            if sig and type(sig.Fire) == "function" then
                sig:Fire()
            end
        end
    end

    if opts.withHookMetamethod then
        _G.getnamecallmethod = function()
            return currentMethod
        end
        _G.hookmetamethod = function(_obj, metamethod, newFn)
            if metamethod ~= "__namecall" then
                error("Mock hookmetamethod only supports __namecall", 0)
            end
            local prev = hookState.currentNamecall
            hookState.currentNamecall = newFn
            return prev
        end
    end

    if opts.withHttpRequest then
        local handler = opts.httpRequestHandler
        local reqFn = function(req)
            httpRequests[#httpRequests + 1] = req
            if type(handler) == "function" then
                return handler(req)
            end
            return { StatusCode = 200, Success = true, Body = "ok" }
        end
        local provider = opts.httpRequestProvider or "request"
        if provider == "request" then
            _G.request = reqFn
        elseif provider == "http_request" then
            _G.http_request = reqFn
        elseif provider == "syn" then
            _G.syn = { request = reqFn }
        elseif provider == "fluxus" then
            _G.fluxus = { request = reqFn }
        end
    end

    return {
        genv = genv,
        scheduler = scheduler,
        fs = fsApi,
        game = mockGame,
        workspace = workspace,
        replicatedStorage = replicatedStorage,
        players = players,
        localPlayer = localPlayer,
        playerGui = playerGui,
        coreGui = coreGui,
        huiContainer = huiContainer,
        userInputService = userInputService,
        clipboardHistory = clipboardHistory,
        inputLog = inputLog,
        httpRequests = httpRequests,
        hookState = hookState,
        createInstance = createInstance,
        createRemoteEvent = createRemoteEvent,
        createRemoteFunction = createRemoteFunction,
    }
end

function MockRoblox.reset()
    if savedGlobals then
        for i = 1, #MANAGED_GLOBALS do
            local k = MANAGED_GLOBALS[i]
            _G[k] = savedGlobals[k]
        end
        savedGlobals = nil
    end
end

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
