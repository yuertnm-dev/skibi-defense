--- Automated offline unit test suite for Skibi Defense (Round #1).
--- Compatible with Lua 5.1, LuaJIT, and Roblox Luau.

local MockRoblox = dofile("tests/mock_roblox.lua")

--------------------------------------------------------------------------------
-- Minimal Test Harness & Assertions
--------------------------------------------------------------------------------

local totalTests = 0
local passedTests = 0
local failedTests = 0
local failures = {}

local function deepEqual(a, b)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for k, v in pairs(a) do
        if not deepEqual(v, b[k]) then
            return false
        end
    end
    for k, _ in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

local function assertTrue(cond, msg)
    if not cond then
        error("assertTrue failed: " .. tostring(msg or "expected true"), 2)
    end
end

local function assertFalse(cond, msg)
    if cond then
        error("assertFalse failed: " .. tostring(msg or "expected false"), 2)
    end
end

local function assertEqual(actual, expected, msg)
    if actual ~= expected then
        error(
            string.format(
                "assertEqual failed (%s): expected %s, got %s",
                tostring(msg or ""),
                tostring(expected),
                tostring(actual)
            ),
            2
        )
    end
end

local function assertDeepEqual(actual, expected, msg)
    if not deepEqual(actual, expected) then
        error("assertDeepEqual failed: " .. tostring(msg or "tables differ"), 2)
    end
end

local function assertNotNil(val, msg)
    if val == nil then
        error("assertNotNil failed: " .. tostring(msg or "expected non-nil"), 2)
    end
end

local function assertNil(val, msg)
    if val ~= nil then
        error("assertNil failed (" .. tostring(msg or "") .. "): got " .. tostring(val), 2)
    end
end

local function runTest(name, fn)
    totalTests = totalTests + 1
    local ok, err = pcall(fn)
    MockRoblox.reset()
    if ok then
        passedTests = passedTests + 1
        print("[PASS] " .. name)
    else
        failedTests = failedTests + 1
        failures[#failures + 1] = { name = name, err = tostring(err) }
        print("[FAIL] " .. name .. " -> " .. tostring(err))
    end
end

--------------------------------------------------------------------------------
-- Suite 1: core/env (Memory FS Fallback, Executor FS, Capabilities, Pure JSON)
--------------------------------------------------------------------------------

runTest("env: memory filesystem fallback CRUD & path traversal protection", function()
    MockRoblox.install({ withExecutorFS = false })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")

    assertFalse(Env.Capabilities.filesystem, "filesystem capability should be false")
    assertTrue(Env.FS.isFallback, "FS should be in memory fallback mode")
    assertNotNil(Env.FS.fallbackWarning, "fallbackWarning should be populated")

    Env.FS.resetMemory()
    assertTrue(Env.FS.isFolder(""), "root folder should exist")
    assertTrue(Env.FS.makeFolder("profiles"), "makeFolder should succeed")
    assertTrue(Env.FS.isFolder("profiles"), "profiles folder should exist")

    local okWrite, errWrite = Env.FS.writeFile("profiles/test.json", '{"hello":"world"}')
    assertTrue(okWrite, "writeFile should succeed: " .. tostring(errWrite))
    assertTrue(Env.FS.isFile("profiles/test.json"), "isFile should be true")

    local content, errRead = Env.FS.readFile("profiles/test.json")
    assertNil(errRead, "readFile should have no error")
    assertEqual(content, '{"hello":"world"}', "readFile content match")

    local listed = Env.FS.listFiles("profiles")
    assertEqual(#listed, 1, "listFiles should find 1 file")
    assertEqual(listed[1], "SkibiDefense/profiles/test.json", "listFiles path match")

    local okDel = Env.FS.deleteFile("profiles/test.json")
    assertTrue(okDel, "deleteFile should succeed")
    assertFalse(Env.FS.isFile("profiles/test.json"), "file should be removed after delete")

    -- Path traversal rejection
    local badOk, badErr = Env.FS.writeFile("../escape.txt", "nope")
    assertFalse(badOk, "path traversal should fail")
    assertNotNil(badErr, "path traversal should return error")
end)

runTest("env: delegates to executor filesystem when available", function()
    local ctx = MockRoblox.install({ withExecutorFS = true, withFiresignal = true })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")

    assertTrue(Env.Capabilities.filesystem, "filesystem capability should be true")
    assertTrue(Env.Capabilities.firesignal, "firesignal capability should be true")
    assertTrue(Env.Capabilities.virtualInputManager, "VirtualInputManager capability should be true")
    assertFalse(Env.FS.isFallback, "FS should not be in fallback mode")

    assertTrue(Env.FS.writeFile("notes/a.txt", "abc"), "write via executor FS")
    assertEqual(ctx.fs._files["SkibiDefense/notes/a.txt"], "abc", "stored in mock executor FS")
    local data = Env.FS.readFile("notes/a.txt")
    assertEqual(data, "abc", "read back from executor FS")
end)

runTest("env: pure Lua JSON encode/decode round-trip & malformed error handling", function()
    MockRoblox.install({ withExecutorFS = false })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")

    local payload = {
        name = 'Skibi "Defense"\nLine2\\Path\tTab',
        version = 1.5,
        negative = -42,
        enabled = true,
        disabled = false,
        emptyObj = {},
        tags = { "boss", "macro", "auto" },
        nested = {
            x = 10,
            y = 20,
            flags = { true, false, 3 },
        },
    }

    local encoded, encErr = Env.JSON.encodePure(payload)
    assertNil(encErr, "encodePure error")
    assertNotNil(encoded, "encoded string")

    local decoded, decErr = Env.JSON.decodePure(encoded)
    assertNil(decErr, "decodePure error")
    assertDeepEqual(decoded, payload, "JSON round-trip equality")

    -- Unicode escape decode check (\u0041 = 'A', \u4e2d = '中')
    local uDecoded, uErr = Env.JSON.decodePure('{"a":"\\u0041","zh":"\\u4e2d"}')
    assertNil(uErr, "unicode decode error")
    assertEqual(uDecoded.a, "A", "ASCII unicode escape")
    assertEqual(uDecoded.zh, "中", "CJK UTF-8 unicode escape")

    -- Malformed JSON must return nil + error string (not crash)
    local badVal, badErr = Env.JSON.decodePure('{"broken": [1, 2, }')
    assertNil(badVal, "malformed JSON returns nil")
    assertNotNil(badErr, "malformed JSON returns error message")
end)

--------------------------------------------------------------------------------
-- Suite 2: core/logger (Level Filtering, Ring Buffer Trimming, Subscribers)
--------------------------------------------------------------------------------

runTest("logger: level filtering, ring buffer capacity & subscriber isolation", function()
    MockRoblox.install()
    local Import = MockRoblox.createImport("src")
    local Logger = Import("core/logger")

    local logger = Logger.new({
        minLevel = "INFO",
        maxEntries = 5,
        silent = true,
    })

    local received = {}
    local unsub = logger:subscribe(function(entry)
        received[#received + 1] = entry.message
    end)

    -- Faulty subscriber must not break logging
    logger:subscribe(function()
        error("broken UI subscriber")
    end)

    -- DEBUG should be filtered out at INFO level
    assertNil(logger:debug("Test", "ignored debug"), "DEBUG filtered out")
    assertEqual(logger:getCount(), 0, "buffer still empty")

    -- Push 8 entries into capacity-5 ring buffer
    for i = 1, 8 do
        logger:info("Test", "msg-%d", i)
    end

    assertEqual(logger:getCount(), 5, "ring buffer capped at maxEntries=5")
    local entries = logger:getEntries()
    assertEqual(#entries, 5, "getEntries returns 5 entries")
    assertEqual(entries[1].message, "msg-4", "oldest retained entry is msg-4")
    assertEqual(entries[5].message, "msg-8", "newest entry is msg-8")
    assertEqual(#received, 8, "subscriber received all 8 accepted logs")

    -- Unsubscribe and raise level to WARN
    unsub()
    logger:setLevel("WARN")
    assertNil(logger:info("Test", "filtered info"), "INFO filtered at WARN level")
    logger:warn("Test", "warn-1")
    logger:error("Test", "err-1")
    assertEqual(#received, 8, "unsubscribed listener should not receive new entries")

    local errorsOnly = logger:getEntries({ minLevel = "ERROR" })
    assertEqual(#errorsOnly, 1, "minLevel filter works")
    assertEqual(errorsOnly[1].message, "err-1", "filtered error message")
end)

--------------------------------------------------------------------------------
-- Suite 3: core/event_bus (Pub/Sub + Janitor Connection & Loop Cleanup)
--------------------------------------------------------------------------------

runTest("event_bus: on, once, off, emit & safe mutation during emit", function()
    MockRoblox.install()
    local Import = MockRoblox.createImport("src")
    local EventBus = Import("core/event_bus")

    local bus = EventBus.new()
    local calls = {}

    local h1 = bus:on("wave:start", function(wave)
        calls[#calls + 1] = "on1:" .. tostring(wave)
    end)
    bus:once("wave:start", function(wave)
        calls[#calls + 1] = "once:" .. tostring(wave)
    end)
    local fn2 = function(wave)
        calls[#calls + 1] = "on2:" .. tostring(wave)
    end
    bus:on("wave:start", fn2)

    assertEqual(bus:listenerCount("wave:start"), 3, "3 listeners registered")

    bus:emit("wave:start", 1)
    assertDeepEqual(calls, { "on1:1", "once:1", "on2:1" }, "first emit order")
    assertEqual(bus:listenerCount("wave:start"), 2, "once listener auto-removed")

    bus:off("wave:start", fn2)
    bus:emit("wave:start", 2)
    assertDeepEqual(calls, { "on1:1", "once:1", "on2:1", "on1:2" }, "second emit after off")

    h1:Disconnect()
    assertEqual(bus:listenerCount("wave:start"), 0, "all listeners disconnected")
end)

runTest("event_bus: destroy disconnects Roblox connections, stops loops & runs LIFO cleanups", function()
    local ctx = MockRoblox.install()
    local Import = MockRoblox.createImport("src")
    local EventBus = Import("core/event_bus")

    local bus = EventBus.new()
    local signal = MockRoblox.createSignal()
    local signalHits = 0
    local conn = signal:Connect(function()
        signalHits = signalHits + 1
    end)
    bus:addConnection(conn, "mock_signal")

    local cleanupOrder = {}
    bus:addCleanup(function()
        cleanupOrder[#cleanupOrder + 1] = "first"
    end)
    bus:addCleanup(function()
        cleanupOrder[#cleanupOrder + 1] = "second"
    end)

    local loopTicks = 0
    local loopCtrl = bus:startLoop(1.0, function()
        loopTicks = loopTicks + 1
    end, "heartbeat_loop")

    -- Initial spawn ran tick 1 and yielded on wait(1.0)
    assertEqual(loopTicks, 1, "loop ran initial tick")
    ctx.scheduler:step(1.0)
    assertEqual(loopTicks, 2, "loop ran second tick after 1.0s")

    signal:Fire()
    assertEqual(signalHits, 1, "signal hit before destroy")
    assertEqual(signal:GetConnectionCount(), 1, "1 active connection before destroy")

    bus:destroy()
    assertTrue(bus:isDestroyed(), "bus marked destroyed")
    assertFalse(conn.Connected, "Roblox connection disconnected")
    assertEqual(signal:GetConnectionCount(), 0, "0 active connections after destroy")
    assertFalse(loopCtrl.isRunning(), "loop controller stopped")
    assertDeepEqual(cleanupOrder, { "second", "first" }, "LIFO cleanup order")

    -- Advancing scheduler and firing signal after destroy must do nothing
    ctx.scheduler:step(5.0)
    signal:Fire()
    assertEqual(loopTicks, 2, "loop did not tick after destroy")
    assertEqual(signalHits, 1, "signal did not fire after destroy")

    -- Idempotent destroy
    bus:destroy()
    assertDeepEqual(cleanupOrder, { "second", "first" }, "destroy is idempotent")
end)

--------------------------------------------------------------------------------
-- Suite 4: core/config (Deep Merge, Path Get/Set, Profiles, Corrupt JSON Recovery)
--------------------------------------------------------------------------------

runTest("config: deep merge, dot-path get/set, profile persistence & corrupt JSON recovery", function()
    MockRoblox.install({ withExecutorFS = false })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local Logger = Import("core/logger")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")

    Env.FS.resetMemory()
    local logger = Logger.new({ minLevel = "DEBUG", silent = true })
    local bus = EventBus.new(logger)
    local cfg = Config.new({ env = Env, logger = logger, eventBus = bus })

    -- Verify all reserved namespaces exist in default schema
    local defaults = cfg:getDefaults()
    assertNotNil(defaults.general, "general namespace")
    assertNotNil(defaults.unitControl, "unitControl namespace")
    assertNotNil(defaults.skillScheduler, "skillScheduler namespace")
    assertNotNil(defaults.macro, "macro namespace")
    assertNotNil(defaults.automation, "automation namespace")
    assertNotNil(defaults.ui, "ui namespace")

    -- Simulate an older partial profile missing new fields (e.g. ui.windowPosition.y)
    Env.FS.writeFile("profiles/legacy.json", '{"general":{"logLevel":"DEBUG"},"ui":{"windowPosition":{"x":250}}}')
    local okLoad, info = cfg:loadProfile("legacy")
    assertTrue(okLoad, "loadProfile legacy succeeded")
    assertFalse(info.recovered, "valid legacy JSON should not trigger recovery")
    assertEqual(cfg:get("general.logLevel"), "DEBUG", "override preserved")
    assertEqual(cfg:get("ui.windowPosition.x"), 250, "nested override preserved")
    assertEqual(cfg:get("ui.windowPosition.y"), 80, "missing nested default filled by deepMerge")
    assertEqual(cfg:get("automation.targetDifficulty"), "Normal", "missing namespace default filled")

    -- Test set() + config:changed event
    local changedEvents = {}
    bus:on("config:changed", function(evt)
        changedEvents[#changedEvents + 1] = evt
    end)

    assertTrue(cfg:set("unitControl.maxDistance", 180), "set nested value")
    assertEqual(cfg:get("unitControl.maxDistance"), 180, "get updated value")
    assertEqual(#changedEvents, 1, "config:changed emitted")
    assertEqual(changedEvents[1].oldValue, 120, "oldValue recorded")
    assertEqual(changedEvents[1].newValue, 180, "newValue recorded")

    -- Save as custom profile, list, reload, delete
    assertTrue(cfg:saveProfile("boss_farm"), "saveProfile boss_farm")
    local profiles = cfg:listProfiles()
    assertDeepEqual(profiles, { "boss_farm", "legacy" }, "listProfiles sorted")

    -- Default profile cannot be deleted
    local delDefOk = cfg:deleteProfile("default")
    assertFalse(delDefOk, "default profile delete blocked")

    assertTrue(cfg:deleteProfile("boss_farm"), "delete custom profile")
    assertDeepEqual(cfg:listProfiles(), { "legacy" }, "boss_farm removed")

    -- Corrupted JSON fault-tolerant recovery
    local recoveredEvents = 0
    bus:on("config:recovered", function()
        recoveredEvents = recoveredEvents + 1
    end)
    Env.FS.writeFile("profiles/broken.json", "{not valid json!!!")
    local okBroken, brokenInfo = cfg:loadProfile("broken")
    assertTrue(okBroken, "corrupt JSON recovered gracefully without crashing")
    assertTrue(brokenInfo.recovered, "recovered flag set to true")
    assertEqual(recoveredEvents, 1, "config:recovered event emitted")
    assertEqual(cfg:get("general.logLevel"), "INFO", "restored default logLevel")
    assertEqual(cfg:get("ui.windowPosition.x"), 80, "restored default windowPosition.x")
end)

--------------------------------------------------------------------------------
-- Suite 5: Bundled Single-File dist/skibi_defense.lua & Hot-Reload Unload
--------------------------------------------------------------------------------

runTest("dist/skibi_defense.lua: standalone load, startup & re-execute auto-unload", function()
    local ctx = MockRoblox.install({
        placeId = 15444929588,
        withExecutorFS = false,
    })
    -- Suppress console output during test
    ctx.genv.__SKIBI_DEFENSE_BOOT_OPTS = { silent = true }

    -- Load and execute the bundled single-file artifact (no Import global set!)
    assertNil(_G.Import, "Import global must not exist for standalone bundle test")
    local chunk1, err1 = loadfile("dist/skibi_defense.lua")
    assertNotNil(chunk1, "dist/skibi_defense.lua must load cleanly: " .. tostring(err1))

    local app1 = chunk1()
    assertNotNil(app1, "bundle returns App instance")
    assertEqual(app1.Version, "0.1.0", "App.Version is 0.1.0")
    assertEqual(app1.State, "running", "App #1 is running")
    assertEqual(ctx.genv.__SKIBI_DEFENSE_INSTANCE, app1, "App #1 mounted on getgenv()")

    -- Attach a mock signal connection and background loop to App #1
    local signal = MockRoblox.createSignal()
    local conn = signal:Connect(function() end)
    app1.EventBus:addConnection(conn, "test_conn")

    local cleanupRan = false
    app1.EventBus:addCleanup(function()
        cleanupRan = true
    end)

    local loopTicks = 0
    local loopCtrl = app1.EventBus:startLoop(0.5, function()
        loopTicks = loopTicks + 1
    end, "test_loop")
    assertEqual(loopTicks, 1, "App #1 loop started")

    -- Re-execute dist/skibi_defense.lua (simulating user re-running script in executor)
    local chunk2, err2 = loadfile("dist/skibi_defense.lua")
    assertNotNil(chunk2, "second loadfile succeeded: " .. tostring(err2))
    local app2 = chunk2()

    assertNotNil(app2, "App #2 created")
    assertTrue(app2 ~= app1, "App #2 is a fresh instance")
    assertEqual(app1.State, "unloaded", "App #1 automatically unloaded on re-execute")
    assertFalse(conn.Connected, "App #1 connection disconnected")
    assertTrue(cleanupRan, "App #1 cleanup executed")
    assertFalse(loopCtrl.isRunning(), "App #1 loop stopped")
    assertEqual(app2.State, "running", "App #2 is running")
    assertEqual(ctx.genv.__SKIBI_DEFENSE_INSTANCE, app2, "getgenv() now points to App #2")

    -- Verify App #1 loop does not tick anymore
    ctx.scheduler:step(2.0)
    assertEqual(loopTicks, 1, "no orphan ticks from App #1 loop")

    -- Clean unload of App #2
    app2:unload()
    assertEqual(app2.State, "unloaded", "App #2 unloaded")
    assertNil(ctx.genv.__SKIBI_DEFENSE_INSTANCE, "global instance slot cleared")
end)


runTest("init: PlaceId strict check rejects unknown place unless devMode enabled", function()
    local ctx = MockRoblox.install({ placeId = 999999999, withExecutorFS = false })
    ctx.genv.__SKIBI_DEFENSE_BOOT_OPTS = {
        silent = true,
        strictPlaceCheck = true,
        devMode = false,
    }
    local chunk1 = assert(loadfile("dist/skibi_defense.lua"))
    local app1 = chunk1()
    assertEqual(app1.State, "unloaded", "strictPlaceCheck aborts and unloads on unknown PlaceId")
    assertNil(ctx.genv.__SKIBI_DEFENSE_INSTANCE, "global slot cleared after strict rejection")

    ctx.genv.__SKIBI_DEFENSE_BOOT_OPTS = {
        silent = true,
        strictPlaceCheck = true,
        devMode = true,
    }
    local chunk2 = assert(loadfile("dist/skibi_defense.lua"))
    local app2 = chunk2()
    assertEqual(app2.State, "running", "devMode bypasses strict PlaceId check")
    app2:unload()
end)

--------------------------------------------------------------------------------
-- Summary
--------------------------------------------------------------------------------

print("")
print(string.format("Test Summary: %d/%d passed, %d failed", passedTests, totalTests, failedTests))
if failedTests > 0 then
    for i = 1, #failures do
        print(string.format("  - %s: %s", failures[i].name, failures[i].err))
    end
    os.exit(1)
end
