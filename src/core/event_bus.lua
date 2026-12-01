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
