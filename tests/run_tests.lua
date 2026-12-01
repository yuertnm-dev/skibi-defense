--- Automated offline unit test suite for Skibi Defense (Round #1 + Round #2).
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

local function assertNear(actual, expected, eps, msg)
    eps = eps or 1e-6
    if type(actual) ~= "number" or math.abs(actual - expected) > eps then
        error(
            string.format(
                "assertNear failed (%s): expected %s (+-%s), got %s",
                tostring(msg or ""),
                tostring(expected),
                tostring(eps),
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
-- Round #1 Suites: Core Modules (env, logger, event_bus, config)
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

    local uDecoded, uErr = Env.JSON.decodePure('{"a":"\\u0041","zh":"\\u4e2d"}')
    assertNil(uErr, "unicode decode error")
    assertEqual(uDecoded.a, "A", "ASCII unicode escape")
    assertEqual(uDecoded.zh, "中", "CJK UTF-8 unicode escape")

    local badVal, badErr = Env.JSON.decodePure('{"broken": [1, 2, }')
    assertNil(badVal, "malformed JSON returns nil")
    assertNotNil(badErr, "malformed JSON returns error message")
end)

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

    logger:subscribe(function()
        error("broken UI subscriber")
    end)

    assertNil(logger:debug("Test", "ignored debug"), "DEBUG filtered out")
    assertEqual(logger:getCount(), 0, "buffer still empty")

    for i = 1, 8 do
        logger:info("Test", "msg-%d", i)
    end

    assertEqual(logger:getCount(), 5, "ring buffer capped at maxEntries=5")
    local entries = logger:getEntries()
    assertEqual(#entries, 5, "getEntries returns 5 entries")
    assertEqual(entries[1].message, "msg-4", "oldest retained entry is msg-4")
    assertEqual(entries[5].message, "msg-8", "newest entry is msg-8")
    assertEqual(#received, 8, "subscriber received all 8 accepted logs")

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

    ctx.scheduler:step(5.0)
    signal:Fire()
    assertEqual(loopTicks, 2, "loop did not tick after destroy")
    assertEqual(signalHits, 1, "signal did not fire after destroy")

    bus:destroy()
    assertDeepEqual(cleanupOrder, { "second", "first" }, "destroy is idempotent")
end)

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

    local defaults = cfg:getDefaults()
    assertNotNil(defaults.general, "general namespace")
    assertNotNil(defaults.unitControl, "unitControl namespace")
    assertNotNil(defaults.skillScheduler, "skillScheduler namespace")
    assertNotNil(defaults.macro, "macro namespace")
    assertNotNil(defaults.automation, "automation namespace")
    assertNotNil(defaults.ui, "ui namespace")
    assertNotNil(defaults.scanner, "scanner namespace")
    assertNotNil(defaults.bridge, "bridge namespace")

    Env.FS.writeFile("profiles/legacy.json", '{"general":{"logLevel":"DEBUG"},"ui":{"windowPosition":{"x":250}}}')
    local okLoad, info = cfg:loadProfile("legacy")
    assertTrue(okLoad, "loadProfile legacy succeeded")
    assertFalse(info.recovered, "valid legacy JSON should not trigger recovery")
    assertEqual(cfg:get("general.logLevel"), "DEBUG", "override preserved")
    assertEqual(cfg:get("ui.windowPosition.x"), 250, "nested override preserved")
    assertEqual(cfg:get("ui.windowPosition.y"), 80, "missing nested default filled by deepMerge")
    assertEqual(cfg:get("scanner.interval"), 0.25, "missing scanner default filled")
    assertEqual(cfg:get("bridge.actionCooldown"), 0.08, "missing bridge default filled")

    local changedEvents = {}
    bus:on("config:changed", function(evt)
        changedEvents[#changedEvents + 1] = evt
    end)

    assertTrue(cfg:set("unitControl.maxDistance", 180), "set nested value")
    assertEqual(cfg:get("unitControl.maxDistance"), 180, "get updated value")
    assertEqual(#changedEvents, 1, "config:changed emitted")
    assertEqual(changedEvents[1].oldValue, 120, "oldValue recorded")
    assertEqual(changedEvents[1].newValue, 180, "newValue recorded")

    assertTrue(cfg:saveProfile("boss_farm"), "saveProfile boss_farm")
    local profiles = cfg:listProfiles()
    assertDeepEqual(profiles, { "boss_farm", "legacy" }, "listProfiles sorted")

    local delDefOk = cfg:deleteProfile("default")
    assertFalse(delDefOk, "default profile delete blocked")

    assertTrue(cfg:deleteProfile("boss_farm"), "delete custom profile")
    assertDeepEqual(cfg:listProfiles(), { "legacy" }, "boss_farm removed")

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
end)

--------------------------------------------------------------------------------
-- Round #2 Suites: Game Constants, StateScanner, ActionBridge, Remote Sniffer
--------------------------------------------------------------------------------

runTest("constants: target priority normalization & Q-key cycle steps", function()
    MockRoblox.install()
    local Import = MockRoblox.createImport("src")
    local Constants = Import("game/constants")

    assertEqual(Constants.normalizeTargetPriority("  strongest "), "Strongest", "case-insensitive normalize")
    assertNil(Constants.normalizeTargetPriority("InvalidMode"), "invalid priority returns nil")

    -- Cycle: First(1) -> Last(2) -> Strongest(3) -> Weakest(4) -> Closest(5)
    assertEqual(Constants.getPriorityCycleSteps("First", "Strongest"), 2, "First -> Strongest = 2")
    assertEqual(Constants.getPriorityCycleSteps("Closest", "First"), 1, "Closest -> First wraps = 1")
    assertEqual(Constants.getPriorityCycleSteps("Weakest", "Last"), 3, "Weakest -> Last wraps = 3")
    assertEqual(Constants.getPriorityCycleSteps("First", "first"), 0, "same priority = 0")

    local boss = Constants.matchBoss("CORRUPTED JUGGERNAUT")
    assertNotNil(boss, "matches alias CORRUPTED JUGGERNAUT")
    assertTrue(boss.isBoss, "catalog marks isBoss")

    local unit = Constants.matchUnit("G-Toilet 5.0")
    assertNotNil(unit, "matches G-Toilet 5.0")
    assertTrue(unit.isControllable, "G-Toilet 5.0 is controllable")
    assertEqual(unit.skills.HeavyPunch.coneAngleDeg, 35, "HeavyPunch cone angle = 35")
    assertEqual(unit.skills.Combo.coneAngleDeg, 15, "Combo cone angle = 15")
end)

runTest("scanner: parseNumberText & parseFractionText edge cases", function()
    MockRoblox.install()
    local Import = MockRoblox.createImport("src")
    local StateScanner = Import("game/state_scanner")

    assertEqual(StateScanner.parseNumberText("$1,250"), 1250, "$1,250")
    assertNear(StateScanner.parseNumberText("$1.5M"), 1500000, 1e-3, "$1.5M")
    assertNear(StateScanner.parseNumberText("$3.25B"), 3250000000, 1e-1, "$3.25B")
    assertNear(StateScanner.parseNumberText("205K"), 205000, 1e-3, "205K")
    assertNear(StateScanner.parseNumberText("2.5T"), 2500000000000, 1, "2.5T")
    assertEqual(StateScanner.parseNumberText("-420"), -420, "negative number")
    assertEqual(StateScanner.parseNumberText("Wave 15/30"), 15, "Wave 15/30 extracts 15")

    local wCur, wMax = StateScanner.parseFractionText("Wave 15/30")
    assertEqual(wCur, 15, "fraction wave current")
    assertEqual(wMax, 30, "fraction wave max")

    assertNil(StateScanner.parseNumberText(""), "empty string -> nil")
    assertNil(StateScanner.parseNumberText("NotANumber"), "non-numeric -> nil")
    assertNil(StateScanner.parseNumberText(nil), "nil -> nil")
end)

runTest("scanner: snapshot extraction, multi-signal boss/flying detection & diff event dedup", function()
    local ctx = MockRoblox.install({ playerName = "PlayerOne" })
    local Import = MockRoblox.createImport("src")
    local EventBus = Import("core/event_bus")
    local StateScanner = Import("game/state_scanner")

    -- Build Mock Workspace + HUD
    local hud = ctx.createInstance("ScreenGui", "HUD")
    hud:AddChild(ctx.createInstance("TextLabel", "WaveLabel", { Text = "Wave 12/30" }))
    hud:AddChild(ctx.createInstance("TextLabel", "CashLabel", { Text = "$1.5M" }))
    hud:AddChild(ctx.createInstance("TextLabel", "BaseHPLabel", { Text = "850/1000" }))
    ctx.playerGui:AddChild(hud)

    local mapFolder = ctx.createInstance("Folder", "Map")
    mapFolder:AddChild(ctx.createInstance("Part", "MapAnchor", { Position = MockRoblox.Vector3.new(10, 0, -20) }))
    ctx.workspace:AddChild(mapFolder)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local gToilet = ctx.createInstance("Model", "G-Toilet 5.0", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    gToilet:SetAttribute("Id", "tower_g5")
    gToilet:SetAttribute("Owner", "PlayerOne")
    gToilet:SetAttribute("Level", 4)
    gToilet:SetAttribute("TargetPriority", "Strongest")
    towersFolder:AddChild(gToilet)

    local clockman = ctx.createInstance("Model", "Ultimate Clockman", { Position = MockRoblox.Vector3.new(5, 0, 0) })
    clockman:SetAttribute("Id", "tower_clock")
    clockman:SetAttribute("Owner", "PlayerOne")
    towersFolder:AddChild(clockman)
    ctx.workspace:AddChild(towersFolder)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    local normalMob = ctx.createInstance("Model", "Normal Toilet", { Position = MockRoblox.Vector3.new(20, 0, 0) })
    normalMob:SetAttribute("Id", "mob_1")
    normalMob:SetAttribute("HP", 5000)
    normalMob:SetAttribute("MaxHP", 5000)
    enemiesFolder:AddChild(normalMob)

    -- Boss #1: catalog name + flying
    local sciBoss = ctx.createInstance("Model", "Scientist Boss Toilet", { Position = MockRoblox.Vector3.new(30, 20, 0) })
    sciBoss:SetAttribute("Id", "boss_sci")
    sciBoss:SetAttribute("HP", 20000000)
    sciBoss:SetAttribute("MaxHP", 20000000)
    enemiesFolder:AddChild(sciBoss)

    -- Boss #2: unknown name but high HP threshold (>= 50M) + high altitude flying
    local mysteryHpBoss = ctx.createInstance("Model", "Unnamed Entity", { Position = MockRoblox.Vector3.new(40, 18, 0) })
    mysteryHpBoss:SetAttribute("Id", "boss_hp")
    mysteryHpBoss:SetAttribute("HP", 80000000)
    mysteryHpBoss:SetAttribute("MaxHP", 80000000)
    enemiesFolder:AddChild(mysteryHpBoss)
    ctx.workspace:AddChild(enemiesFolder)

    local simTime = 100
    local bus = EventBus.new()
    local events = { wave = 0, bossSpawn = 0, bossDefeat = 0, stunned = 0 }
    bus:on("game:wave_changed", function() events.wave = events.wave + 1 end)
    bus:on("game:boss_spawned", function() events.bossSpawn = events.bossSpawn + 1 end)
    bus:on("game:boss_defeated", function() events.bossDefeat = events.bossDefeat + 1 end)
    bus:on("game:tower_stunned", function() events.stunned = events.stunned + 1 end)

    local scanner = StateScanner.new({
        eventBus = bus,
        clock = function() return simTime end,
    })

    -- Scan 1
    local snap1 = scanner:scan()
    assertTrue(snap1.inMatch, "inMatch true")
    assertEqual(snap1.wave, 12, "wave parsed from HUD")
    assertEqual(snap1.maxWave, 30, "maxWave parsed from HUD")
    assertNear(snap1.cash, 1500000, 1, "cash parsed from $1.5M")
    assertEqual(snap1.baseHp, 850, "baseHp parsed")
    assertEqual(snap1.maxBaseHp, 1000, "maxBaseHp parsed")
    assertEqual(#snap1.towers, 2, "2 towers scanned")
    assertEqual(#snap1.enemies, 3, "3 enemies scanned")
    assertEqual(#snap1.activeBosses, 2, "2 bosses detected (catalog + HP threshold)")
    assertEqual(events.bossSpawn, 2, "2 boss_spawned events emitted")
    assertEqual(events.wave, 0, "initial scan does not emit wave_changed")

    local controllables = scanner:getControllableTowers()
    assertEqual(#controllables, 1, "1 controllable tower found")
    assertEqual(controllables[1].name, "G-Toilet 5.0", "controllable is G-Toilet 5.0")

    local anchor = scanner:getMapAnchor()
    assertEqual(anchor.position.x, 10, "map anchor x=10")
    assertEqual(anchor.position.z, -20, "map anchor z=-20")

    -- Scan 2 with NO state change -> ZERO duplicate events!
    simTime = 105
    local snap2 = scanner:scan()
    assertEqual(snap2.waveElapsed, 5, "waveElapsed tracked accurately")
    assertEqual(events.bossSpawn, 2, "no duplicate boss_spawned")
    assertEqual(events.wave, 0, "no duplicate wave_changed")

    -- Scan 3: advance wave, kill sciBoss, stun clockman
    simTime = 110
    hud:FindFirstChild("WaveLabel").Text = "Wave 13/30"
    enemiesFolder:RemoveChild(sciBoss)
    clockman:SetAttribute("IsStunned", true)
    local snap3 = scanner:scan()
    assertEqual(snap3.wave, 13, "wave updated to 13")
    assertEqual(snap3.waveElapsed, 0, "waveElapsed reset on wave change")
    assertEqual(events.wave, 1, "wave_changed emitted once")
    assertEqual(events.bossDefeat, 1, "boss_defeated emitted once")
    assertEqual(events.stunned, 1, "tower_stunned emitted once")
end)

runTest("scanner: getEnemiesInRange spherical distance & 15/35 degree cone filtering", function()
    local ctx = MockRoblox.install()
    local Import = MockRoblox.createImport("src")
    local StateScanner = Import("game/state_scanner")

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    local function addEnemy(id, x, y, z)
        local m = ctx.createInstance("Model", id, { Position = MockRoblox.Vector3.new(x, y, z) })
        m:SetAttribute("Id", id)
        m:SetAttribute("HP", 100)
        enemiesFolder:AddChild(m)
    end

    -- Origin (0,0,0), forward +X (1,0,0)
    addEnemy("dead_ahead", 20, 0, 0)         -- angle = 0 deg, dist = 20
    addEnemy("angle_6deg", 20, 0, 2.1)       -- atan(2.1/20) ~= 6.0 deg (inside 15 deg full cone -> half 7.5)
    addEnemy("angle_14deg", 20, 0, 5.0)      -- atan(5/20) ~= 14.0 deg (outside 15 deg, inside 35 deg -> half 17.5)
    addEnemy("angle_30deg", 20, 0, 11.55)    -- atan(11.55/20) ~= 30 deg (outside 35 deg)
    addEnemy("behind", -15, 0, 0)            -- angle = 180 deg, dist = 15
    addEnemy("too_far", 60, 0, 0)            -- dist = 60 (outside range 40)
    ctx.workspace:AddChild(enemiesFolder)

    local scanner = StateScanner.new()
    scanner:scan()

    local origin = MockRoblox.Vector3.new(0, 0, 0)
    local forward = MockRoblox.Vector3.new(1, 0, 0)

    local sphere40 = scanner:getEnemiesInRange(origin, 40)
    assertEqual(#sphere40, 5, "spherical range 40 matches 5 enemies")

    local cone35 = scanner:getEnemiesInRange(origin, 40, forward, 35)
    assertEqual(#cone35, 3, "35-degree full cone matches dead_ahead + 6deg + 14deg")

    local cone15 = scanner:getEnemiesInRange(origin, 40, forward, 15)
    assertEqual(#cone15, 2, "15-degree full cone matches dead_ahead + 6deg only")
end)

runTest("bridge: remote-first, VirtualInputManager fallback with Q steps & action throttle", function()
    local ctx = MockRoblox.install({ withVirtualInput = true })
    local Import = MockRoblox.createImport("src")
    local ActionBridge = Import("game/action_bridge")

    -- Add UpgradeTower RemoteEvent ONLY (no SetTargetPriority remote -> forces fallback)
    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local upgradeRemote = ctx.createRemoteEvent("UpgradeTower")
    remotesFolder:AddChild(upgradeRemote)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local simClock = 10.0
    local bridge = ActionBridge.new({
        clock = function() return simClock end,
    })
    bridge:setActionCooldown(0.1)

    -- 1. Remote-first upgrade
    local okUpg, upgRes = bridge:upgradeTower("tower_1")
    assertTrue(okUpg, "upgradeTower via remote succeeded")
    assertEqual(upgRes.channel, "remote_event", "used remote_event channel")
    assertEqual(#upgradeRemote.calls, 1, "UpgradeTower:FireServer called once")

    -- 2. Throttle protection (calling immediately within 0.1s must be rejected)
    local okThrottled, throttleErr = bridge:upgradeTower("tower_1")
    assertFalse(okThrottled, "rapid second call throttled")
    assertNotNil(throttleErr, "throttle error returned")

    -- 3. Advance clock past cooldown -> fallback Q-key target priority (First -> Weakest = 3 presses)
    simClock = 10.2
    local towerMock = { id = "tower_1", targetPriority = "First" }
    local okPrio, prioRes = bridge:setTargetPriority(towerMock, "Weakest")
    assertTrue(okPrio, "setTargetPriority fallback succeeded")
    assertEqual(prioRes.channel, "input_fallback", "used input_fallback")
    assertEqual(prioRes.steps, 3, "First -> Weakest requires 3 Q presses")
    assertEqual(towerMock.targetPriority, "Weakest", "tower priority updated")

    -- VirtualInputManager received 3 keydown + 3 keyup = 6 events for "Q"
    local qDownCount = 0
    for i = 1, #ctx.inputLog.keys do
        if ctx.inputLog.keys[i].key == "Q" and ctx.inputLog.keys[i].isDown then
            qDownCount = qDownCount + 1
        end
    end
    assertEqual(qDownCount, 3, "VirtualInputManager recorded exactly 3 Q key presses")
end)

runTest("bridge: controllable unit Control State Guard & stuck-selection deselect", function()
    local ctx = MockRoblox.install({ withVirtualInput = true })
    local Import = MockRoblox.createImport("src")
    local ActionBridge = Import("game/action_bridge")

    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local enterRemote = ctx.createRemoteEvent("ControlUnit")
    local exitRemote = ctx.createRemoteEvent("ExitControl")
    remotesFolder:AddChild(enterRemote)
    remotesFolder:AddChild(exitRemote)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local simClock = 20.0
    local bridge = ActionBridge.new({
        clock = function() return simClock end,
    })
    bridge:setActionCooldown(0.05)

    local unitA = { id = "unit_A", isControlled = false }
    local unitB = { id = "unit_B", isControlled = false }

    local ok1, res1 = bridge:enterUnitControl(unitA)
    assertTrue(ok1, "entered unitA")
    assertFalse(res1.exitedPrevious, "no previous unit to exit")
    assertTrue(unitA.isControlled, "unitA marked controlled")

    -- Switching directly to unitB must auto-exit unitA first + apply deselect guard
    simClock = 21.0
    local ok2, res2 = bridge:enterUnitControl(unitB)
    assertTrue(ok2, "switched to unitB")
    assertTrue(res2.exitedPrevious, "Control State Guard auto-exited unitA")
    assertEqual(res2.previousId, "unit_A", "previousId is unit_A")
    assertFalse(unitA.isControlled, "unitA no longer controlled")
    assertTrue(unitB.isControlled, "unitB now controlled")
    assertEqual(#exitRemote.calls, 1, "ExitControl fired for unitA")
    assertEqual(#enterRemote.calls, 2, "ControlUnit fired for unitA then unitB")

    -- Check that Escape deselect fallback was sent on exit
    local escPressed = false
    for i = 1, #ctx.inputLog.keys do
        if ctx.inputLog.keys[i].key == "Escape" and ctx.inputLog.keys[i].isDown then
            escPressed = true
        end
    end
    assertTrue(escPressed, "Escape deselect guard sent after exitUnitControl")
end)

runTest("bridge: Remote Sniffer Lite captures calls & restores original __namecall cleanly", function()
    local ctx = MockRoblox.install({ withHookMetamethod = true })
    local Import = MockRoblox.createImport("src")
    local ActionBridge = Import("game/action_bridge")

    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local placeRem = ctx.createRemoteEvent("PlaceTower")
    local skipRem = ctx.createRemoteFunction("SkipWave")
    remotesFolder:AddChild(placeRem)
    remotesFolder:AddChild(skipRem)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local bridge = ActionBridge.new()
    assertEqual(ctx.hookState.currentNamecall, ctx.hookState.originalNamecall, "initially unhooked")

    local okStart = bridge:startSniffer(10)
    assertTrue(okStart, "sniffer started")
    assertTrue(bridge:isSnifferActive(), "sniffer active")
    assertTrue(ctx.hookState.currentNamecall ~= ctx.hookState.originalNamecall, "metamethod hooked")

    placeRem:FireServer("G-Toilet 5.0", { x = 1, y = 2, z = 3 })
    skipRem:InvokeServer(true)

    local logs = bridge:getSnifferLogs()
    assertEqual(#logs, 2, "captured 2 remote calls")
    assertEqual(logs[1].name, "PlaceTower", "captured PlaceTower")
    assertEqual(logs[1].method, "FireServer", "captured FireServer")
    assertEqual(logs[2].name, "SkipWave", "captured SkipWave")
    assertEqual(logs[2].method, "InvokeServer", "captured InvokeServer")

    -- Stop sniffer and verify EXACT original function pointer restored
    bridge:stopSniffer()
    assertFalse(bridge:isSnifferActive(), "sniffer stopped")
    assertEqual(ctx.hookState.currentNamecall, ctx.hookState.originalNamecall, "original __namecall 100% restored")
end)

--------------------------------------------------------------------------------
-- Bundle Integration Tests (dist/skibi_defense.lua v0.2.0)
--------------------------------------------------------------------------------

runTest("dist/skibi_defense.lua: v0.2.0 standalone load, scanner loop, sniffer restore & re-execute auto-unload", function()
    local ctx = MockRoblox.install({
        placeId = 14279693118,
        withExecutorFS = false,
        withHookMetamethod = true,
    })
    ctx.genv.__SKIBI_DEFENSE_BOOT_OPTS = { silent = true }

    assertNil(_G.Import, "Import global must not exist for standalone bundle test")
    local chunk1, err1 = loadfile("dist/skibi_defense.lua")
    assertNotNil(chunk1, "dist/skibi_defense.lua must load cleanly: " .. tostring(err1))

    local app1 = chunk1()
    assertNotNil(app1, "bundle returns App instance")
    assertEqual(app1.Version, "0.2.0", "App.Version is 0.2.0")
    assertEqual(app1.State, "running", "App #1 is running")
    assertNotNil(app1.Constants, "App.Constants exposed")
    assertNotNil(app1.Scanner, "App.Scanner exposed")
    assertNotNil(app1.Bridge, "App.Bridge exposed")
    assertEqual(ctx.genv.__SKIBI_DEFENSE_INSTANCE, app1, "App #1 mounted on getgenv()")

    -- Start sniffer on App #1 and attach connection/loop
    assertTrue(app1.Bridge:startSniffer(20), "sniffer started on App #1")
    assertTrue(ctx.hookState.currentNamecall ~= ctx.hookState.originalNamecall, "hook active on App #1")

    local signal = MockRoblox.createSignal()
    local conn = signal:Connect(function() end)
    app1.EventBus:addConnection(conn, "test_conn")

    local cleanupRan = false
    app1.EventBus:addCleanup(function()
        cleanupRan = true
    end)

    -- Re-execute dist/skibi_defense.lua (hot-reload)
    local chunk2, err2 = loadfile("dist/skibi_defense.lua")
    assertNotNil(chunk2, "second loadfile succeeded: " .. tostring(err2))
    local app2 = chunk2()

    assertNotNil(app2, "App #2 created")
    assertTrue(app2 ~= app1, "App #2 is a fresh instance")
    assertEqual(app1.State, "unloaded", "App #1 automatically unloaded on re-execute")
    assertFalse(conn.Connected, "App #1 connection disconnected")
    assertTrue(cleanupRan, "App #1 cleanup executed")
    assertFalse(app1.Bridge:isSnifferActive(), "App #1 sniffer stopped")
    assertEqual(ctx.hookState.currentNamecall, ctx.hookState.originalNamecall, "original __namecall restored on hot-reload")
    assertEqual(app2.State, "running", "App #2 is running")
    assertEqual(ctx.genv.__SKIBI_DEFENSE_INSTANCE, app2, "getgenv() now points to App #2")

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
