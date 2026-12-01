--- Automated offline unit test suite for Skibi Defense (Round #1 + Round #2 + Round #3).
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
-- Round #3 Tests: SkillScheduler & UnitController
--------------------------------------------------------------------------------

runTest("scheduler: parseWaveSpec, rule CRUD/config sync, presets, waveDelaySec & oncePerWave", function()
    local ctx = MockRoblox.install({ playerName = "PlayerOne" })
    local Import = MockRoblox.createImport("src")
    local Config = Import("core/config")
    local EventBus = Import("core/event_bus")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local SkillScheduler = Import("modules/skill_scheduler")

    -- Wave spec parsing
    local ws = SkillScheduler.parseWaveSpec("10, 15, 20-25, 30")
    assertTrue(ws[10] and ws[15] and ws[20] and ws[22] and ws[25] and ws[30], "string expression parsed")
    assertNil(ws[11], "11 not in set")
    assertNil(ws[26], "26 not in set")

    local wsArr = SkillScheduler.parseWaveSpec({ 5, 10, 15 })
    assertTrue(wsArr[5] and wsArr[10] and wsArr[15], "array wave spec parsed")

    local templates = SkillScheduler.getPresetTemplates()
    assertTrue(#templates >= 4, "at least 4 built-in preset templates")

    -- Setup remotes & battlefield
    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local useAbRem = ctx.createRemoteEvent("UseAbility")
    remotesFolder:AddChild(useAbRem)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    local waveVal = ctx.createInstance("IntValue", "Wave", { Value = 20 })
    matchInfo:AddChild(waveVal)
    matchInfo:AddChild(ctx.createInstance("IntValue", "BaseHP", { Value = 1000 }))
    matchInfo:AddChild(ctx.createInstance("IntValue", "MaxBaseHP", { Value = 1000 }))
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local tvUnit = ctx.createInstance("Model", "Upgraded Colossal TV Guy", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    tvUnit:SetAttribute("Id", "tv_1")
    tvUnit:SetAttribute("Owner", "PlayerOne")
    tvUnit:SetAttribute("Level", 5)
    towersFolder:AddChild(tvUnit)
    ctx.workspace:AddChild(towersFolder)

    local simTime = 100
    local clockFn = function() return simTime end
    local bus = EventBus.new()
    local cfg = Config.new({ eventBus = bus })
    cfg:set("skillScheduler.enabled", true)

    local scanner = StateScanner.new({ eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)

    local scheduler = SkillScheduler.new({
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        clock = clockFn,
    })

    local castEvents = {}
    bus:on("scheduler:skill_cast", function(evt)
        castEvents[#castEvents + 1] = evt
    end)

    -- Rule CRUD + Config sync
    local added = scheduler:addRule({
        id = "wave_burst",
        unitName = "Upgraded Colossal TV Guy",
        ability = "RedScreen",
        waves = "10, 15, 20-25",
        waveDelaySec = 3,
        oncePerWave = true,
        cooldownSec = 1,
    })
    assertEqual(added.id, "wave_burst", "rule added")
    assertEqual(#cfg:get("skillScheduler.rules"), 1, "rule synced to config")

    assertTrue(scheduler:updateRule("wave_burst", { priority = 50 }), "rule updated")
    assertEqual(scheduler:getRules()[1].priority, 50, "priority updated")

    -- Wave 20 at t=100 (waveElapsed = 0 < 3) -> should NOT fire
    scanner:scan()
    local r1 = scheduler:tick()
    assertEqual(#r1.casts, 0, "blocked by waveDelaySec=3 at elapsed=0")

    -- Wave 20 at t=103.5 (waveElapsed = 3.5 >= 3) -> should fire once
    simTime = 103.5
    scanner:scan()
    local r2 = scheduler:tick()
    assertEqual(#r2.casts, 1, "fired after waveDelaySec elapsed")
    assertEqual(#castEvents, 1, "scheduler:skill_cast event emitted")
    assertEqual(#useAbRem.calls, 1, "UseAbility remote invoked")

    -- Wave 20 at t=106 (cooldown expired, but oncePerWave=true) -> must NOT fire again
    simTime = 106
    scanner:scan()
    local r3 = scheduler:tick()
    assertEqual(#r3.casts, 0, "blocked by oncePerWave on same wave 20")

    -- Advance to wave 21, elapsed 3.1s -> fires again
    waveVal.Value = 21
    simTime = 110
    scanner:scan()
    assertEqual(#scheduler:tick().casts, 0, "wave 21 elapsed=0 blocked by waveDelaySec")
    simTime = 113.1
    scanner:scan()
    assertEqual(#scheduler:tick().casts, 1, "wave 21 fired after 3.1s delay")

    -- Disable & remove
    assertTrue(scheduler:setRuleEnabled("wave_burst", false), "rule disabled")
    assertTrue(scheduler:removeRule("wave_burst"), "rule removed")
    assertEqual(#scheduler:getRules(), 0, "rules empty")
end)

runTest("scheduler: boss multi-condition (boss/HP/shield/inRange) & emergency base HP OR trigger", function()
    local ctx = MockRoblox.install({ playerName = "PlayerOne" })
    local Import = MockRoblox.createImport("src")
    local Config = Import("core/config")
    local EventBus = Import("core/event_bus")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local SkillScheduler = Import("modules/skill_scheduler")

    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local useAbRem = ctx.createRemoteEvent("UseAbility")
    remotesFolder:AddChild(useAbRem)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:AddChild(ctx.createInstance("IntValue", "Wave", { Value = 25 }))
    local baseHpVal = ctx.createInstance("IntValue", "BaseHP", { Value = 900 })
    matchInfo:AddChild(baseHpVal)
    matchInfo:AddChild(ctx.createInstance("IntValue", "MaxBaseHP", { Value = 1000 }))
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local g5 = ctx.createInstance("Model", "G-Toilet 5.0", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    g5:SetAttribute("Id", "g5_1")
    g5:SetAttribute("Owner", "PlayerOne")
    towersFolder:AddChild(g5)

    local clockGirl = ctx.createInstance("Model", "Clock Girl", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    clockGirl:SetAttribute("Id", "cg_1")
    clockGirl:SetAttribute("Owner", "PlayerOne")
    towersFolder:AddChild(clockGirl)
    ctx.workspace:AddChild(towersFolder)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    local boss = ctx.createInstance("Model", "A Familiar Face", { Position = MockRoblox.Vector3.new(200, 0, 0) })
    boss:SetAttribute("Id", "boss_ff")
    boss:SetAttribute("HP", 60000000)
    boss:SetAttribute("MaxHP", 100000000) -- 60% HP
    boss:SetAttribute("Shield", 0)
    boss:SetAttribute("PathProgress", 0.3)
    enemiesFolder:AddChild(boss)
    ctx.workspace:AddChild(enemiesFolder)

    local simTime = 10
    local clockFn = function() return simTime end
    local bus = EventBus.new()
    local cfg = Config.new({ eventBus = bus })
    cfg:set("skillScheduler.enabled", true)

    local scanner = StateScanner.new({ eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)

    local scheduler = SkillScheduler.new({
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        clock = clockFn,
    })

    scheduler:addRule({
        id = "boss_shield_combo",
        unitName = "G-Toilet 5.0",
        ability = "HeavyPunch",
        conditionLogic = "AND",
        requireBoss = true,
        bossNames = { "Familiar Face" },
        bossHpPercentMin = 20,
        bossHpPercentMax = 80,
        requireBossShield = true,
        requireEnemyInRange = true,
        rangeOverride = 60,
        cooldownSec = 25,
    })

    scheduler:addRule({
        id = "emergency_slow",
        unitName = "Clock Girl",
        ability = "TimeSlow",
        conditionLogic = "OR",
        emergencyBaseHpPercent = 25,
        minPathProgress = 0.9,
        cooldownSec = 45,
    })

    -- Boss out of range (200 > 60) and shield=0 -> neither rule fires
    scanner:scan()
    assertEqual(#scheduler:tick().casts, 0, "no cast when boss out of range & unshielded")

    -- Boss moves in range (40 <= 60) but shield still 0 -> blocked
    boss.Position = MockRoblox.Vector3.new(40, 0, 0)
    scanner:scan()
    assertEqual(#scheduler:tick().casts, 0, "blocked when boss shield is 0")

    -- Boss activates shield=5000000 while HP=60% (in 20-80%) and in range -> fires!
    boss:SetAttribute("Shield", 5000000)
    scanner:scan()
    local rBoss = scheduler:tick()
    assertEqual(#rBoss.casts, 1, "boss multi-condition rule fired")
    assertEqual(rBoss.casts[1].ruleId, "boss_shield_combo", "boss_shield_combo cast")

    -- Emergency base HP drops to 20% (<= 25%) -> OR rule fires immediately
    baseHpVal.Value = 200
    scanner:scan()
    local rEmerg = scheduler:tick()
    assertEqual(#rEmerg.casts, 1, "emergency base HP rule fired")
    assertEqual(rEmerg.casts[1].ruleId, "emergency_slow", "emergency_slow cast")
end)

runTest("scheduler: chainGroup anti-overlap stagger (2x Ultimate Clockman) & stunned skip", function()
    local ctx = MockRoblox.install({ playerName = "PlayerOne" })
    local Import = MockRoblox.createImport("src")
    local Config = Import("core/config")
    local EventBus = Import("core/event_bus")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local SkillScheduler = Import("modules/skill_scheduler")

    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local useAbRem = ctx.createRemoteEvent("UseAbility")
    remotesFolder:AddChild(useAbRem)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:AddChild(ctx.createInstance("IntValue", "Wave", { Value = 30 }))
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local cm1 = ctx.createInstance("Model", "Ultimate Clockman", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    cm1:SetAttribute("Id", "cm_1")
    cm1:SetAttribute("Owner", "PlayerOne")
    cm1:SetAttribute("IsStunned", true) -- Stunned initially!
    towersFolder:AddChild(cm1)

    local cm2 = ctx.createInstance("Model", "Ultimate Clockman", { Position = MockRoblox.Vector3.new(10, 0, 0) })
    cm2:SetAttribute("Id", "cm_2")
    cm2:SetAttribute("Owner", "PlayerOne")
    towersFolder:AddChild(cm2)
    ctx.workspace:AddChild(towersFolder)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    local boss = ctx.createInstance("Model", "Scientist Boss Toilet", { Position = MockRoblox.Vector3.new(25, 20, 0) })
    boss:SetAttribute("Id", "boss_1")
    boss:SetAttribute("HP", 100000000)
    boss:SetAttribute("MaxHP", 100000000)
    enemiesFolder:AddChild(boss)
    ctx.workspace:AddChild(enemiesFolder)

    local simTime = 50
    local clockFn = function() return simTime end
    local bus = EventBus.new()
    local cfg = Config.new({ eventBus = bus })
    cfg:set("skillScheduler.enabled", true)

    local scanner = StateScanner.new({ eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)

    local scheduler = SkillScheduler.new({
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        clock = clockFn,
    })

    scheduler:addRule({
        id = "ts_chain",
        unitName = "Ultimate Clockman",
        ability = "TimeStop",
        requireBoss = true,
        chainGroup = "timestop",
        chainDurationSec = 10,
        chainBufferSec = 0.3,
        cooldownSec = 90,
    })

    -- t=50: cm_1 is stunned -> skipped; cm_2 casts TimeStop and locks timestop until 50 + 9.7 = 59.7
    scanner:scan()
    local r1 = scheduler:tick()
    assertEqual(#r1.casts, 1, "only 1 TimeStop cast in tick")
    assertEqual(r1.casts[1].towerId, "cm_2", "stunned cm_1 skipped, cm_2 cast")
    assertNotNil(scheduler:getChainLock("timestop"), "timestop chain lock active")

    -- t=55: cm_1 recovers from stun, but chain lock active (55 < 59.7) -> must NOT overlap!
    cm1:SetAttribute("IsStunned", false)
    simTime = 55
    scanner:scan()
    local r2 = scheduler:tick()
    assertEqual(#r2.casts, 0, "cm_1 queued while timestop chain lock active")

    -- t=59.8: chain lock expired -> cm_1 seamlessly relays TimeStop!
    simTime = 59.8
    scanner:scan()
    local r3 = scheduler:tick()
    assertEqual(#r3.casts, 1, "cm_1 relayed TimeStop after chain lock expired")
    assertEqual(r3.casts[1].towerId, "cm_1", "cm_1 took over relay")
    assertEqual(#useAbRem.calls, 2, "total 2 staggered TimeStop casts")
end)

runTest("unit_controller: boss_only auto enter/exit lifecycle & withControlSuspended yield/resume", function()
    local ctx = MockRoblox.install({ playerName = "PlayerOne" })
    local Import = MockRoblox.createImport("src")
    local Config = Import("core/config")
    local EventBus = Import("core/event_bus")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local UnitController = Import("modules/unit_controller")

    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local enterRem = ctx.createRemoteEvent("EnterControl")
    local exitRem = ctx.createRemoteEvent("ExitControl")
    local driveRem = ctx.createRemoteEvent("DriveUnit")
    local placeRem = ctx.createRemoteEvent("PlaceTower")
    local deselectRem = ctx.createRemoteEvent("DeselectTower")
    remotesFolder:AddChild(enterRem)
    remotesFolder:AddChild(exitRem)
    remotesFolder:AddChild(driveRem)
    remotesFolder:AddChild(placeRem)
    remotesFolder:AddChild(deselectRem)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:AddChild(ctx.createInstance("IntValue", "Wave", { Value = 18 }))
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local g5 = ctx.createInstance("Model", "G-Toilet 5.0", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    g5:SetAttribute("Id", "g5_pilot")
    g5:SetAttribute("Owner", "PlayerOne")
    g5:SetAttribute("IsControlled", false)
    towersFolder:AddChild(g5)
    ctx.workspace:AddChild(towersFolder)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    local mob = ctx.createInstance("Model", "Normal Toilet", { Position = MockRoblox.Vector3.new(30, 0, 0) })
    mob:SetAttribute("Id", "mob_1")
    mob:SetAttribute("HP", 1000)
    mob:SetAttribute("MaxHP", 1000)
    enemiesFolder:AddChild(mob)
    ctx.workspace:AddChild(enemiesFolder)

    -- Mirror control remote calls onto mock tower attribute
    local simTime = 10
    local clockFn = function() return simTime end
    local bus = EventBus.new()
    local cfg = Config.new({ eventBus = bus })
    cfg:set("unitControl.enabled", true)
    cfg:set("unitControl.pilotMode", "boss_only")

    local scanner = StateScanner.new({ eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)

    local ctrl = UnitController.new({
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        clock = clockFn,
    })

    local pilotEvents = {}
    bus:on("controller:pilot_changed", function(evt)
        pilotEvents[#pilotEvents + 1] = evt
    end)

    -- No boss present -> boss_only stays idle
    scanner:scan()
    local t1 = ctrl:tick()
    assertEqual(t1.action, "waiting_for_boss", "stays idle without boss in boss_only mode")
    assertFalse(ctrl:isAutoPiloting(), "not auto-piloting")
    assertEqual(#enterRem.calls, 0, "EnterControl not called")

    -- Boss spawns -> immediately enters control
    local boss = ctx.createInstance("Model", "Scientist Boss Toilet", { Position = MockRoblox.Vector3.new(30, 20, 0) })
    boss:SetAttribute("Id", "boss_sci")
    boss:SetAttribute("HP", 50000000)
    boss:SetAttribute("MaxHP", 50000000)
    enemiesFolder:AddChild(boss)

    scanner:scan()
    local t2 = ctrl:tick()
    assertTrue(ctrl:isAutoPiloting(), "auto-piloting entered when boss spawned")
    assertEqual(#enterRem.calls, 1, "EnterControl fired")
    assertTrue(t2.action == "skill_used" or t2.action == "aligning_cone" or t2.action == "aiming", "engaged boss immediately")
    g5:SetAttribute("IsControlled", true)

    -- Seamless yield via withControlSuspended (e.g. macro places a tower)
    local insideControlledState = nil
    local okYield, yieldRes = ctrl:withControlSuspended(function()
        insideControlledState = ctrl:isAutoPiloting()
        bridge:placeTower(1, { x = 10, y = 0, z = 10 }, 0)
        return "placed_ok"
    end)
    assertTrue(okYield, "withControlSuspended succeeded")
    assertEqual(yieldRes, "placed_ok", "fn return value forwarded")
    assertFalse(insideControlledState, "control exited during suspended callback")
    assertEqual(#exitRem.calls, 1, "ExitControl called on suspend")
    assertEqual(#placeRem.calls, 1, "PlaceTower executed cleanly while suspended")
    assertTrue(ctrl:isAutoPiloting(), "control smoothly resumed after callback while boss alive")
    assertEqual(#enterRem.calls, 2, "EnterControl re-invoked on resume")

    -- Boss defeated -> automatically exits control
    boss:SetAttribute("HP", 0)
    g5:SetAttribute("IsControlled", true)
    scanner:scan()
    local t3 = ctrl:tick()
    assertEqual(t3.action, "exited", "exited control after boss defeated")
    assertFalse(ctrl:isAutoPiloting(), "auto-piloting false after boss cleared")
    assertEqual(#exitRem.calls, 2, "ExitControl called on boss clear")
    assertTrue(#pilotEvents >= 4, "pilot_changed events emitted for enter/suspend/resume/exit")
end)

runTest("unit_controller: cluster_aoe/flying_first/boss_first targeting, 15deg cone gate, saveUltForBoss & leash", function()
    local ctx = MockRoblox.install({ playerName = "PlayerOne" })
    local Import = MockRoblox.createImport("src")
    local Config = Import("core/config")
    local EventBus = Import("core/event_bus")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local UnitController = Import("modules/unit_controller")

    local remotesFolder = ctx.createInstance("Folder", "Remotes")
    local enterRem = ctx.createRemoteEvent("EnterControl")
    local exitRem = ctx.createRemoteEvent("ExitControl")
    local driveRem = ctx.createRemoteEvent("DriveUnit")
    remotesFolder:AddChild(enterRem)
    remotesFolder:AddChild(exitRem)
    remotesFolder:AddChild(driveRem)
    ctx.replicatedStorage:AddChild(remotesFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:AddChild(ctx.createInstance("IntValue", "Wave", { Value = 15 }))
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local g5 = ctx.createInstance("Model", "G-Toilet 5.0", { Position = MockRoblox.Vector3.new(0, 0, 0) })
    g5:SetAttribute("Id", "g5_combat")
    g5:SetAttribute("Owner", "PlayerOne")
    g5:SetAttribute("IsControlled", true)
    towersFolder:AddChild(g5)
    ctx.workspace:AddChild(towersFolder)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    -- Isolated high-progress ground mob at (0, 0, 25)
    local soloMob = ctx.createInstance("Model", "Fast Toilet", { Position = MockRoblox.Vector3.new(0, 0, 25) })
    soloMob:SetAttribute("Id", "e_solo")
    soloMob:SetAttribute("HP", 10000)
    soloMob:SetAttribute("MaxHP", 10000)
    soloMob:SetAttribute("PathProgress", 0.9)
    enemiesFolder:AddChild(soloMob)

    -- Cluster of 3 mobs around (100, 0, 0)
    for i = 1, 3 do
        local cMob = ctx.createInstance("Model", "Cluster Mob " .. tostring(i), {
            Position = MockRoblox.Vector3.new(100 + i * 2, 0, 0),
        })
        cMob:SetAttribute("Id", "e_cluster_" .. tostring(i))
        cMob:SetAttribute("HP", 5000)
        cMob:SetAttribute("MaxHP", 5000)
        cMob:SetAttribute("PathProgress", 0.4)
        enemiesFolder:AddChild(cMob)
    end

    -- Flying non-boss mob at (0, 25, 30)
    local flyer = ctx.createInstance("Model", "Jetpack Toilet", { Position = MockRoblox.Vector3.new(0, 25, 30) })
    flyer:SetAttribute("Id", "e_fly")
    flyer:SetAttribute("HP", 8000)
    flyer:SetAttribute("MaxHP", 8000)
    flyer:SetAttribute("IsFlying", true)
    flyer:SetAttribute("PathProgress", 0.5)
    enemiesFolder:AddChild(flyer)
    ctx.workspace:AddChild(enemiesFolder)

    local simTime = 100
    local clockFn = function() return simTime end
    local bus = EventBus.new()
    local cfg = Config.new({ eventBus = bus })
    cfg:set("unitControl.enabled", true)
    cfg:set("unitControl.pilotMode", "manual_assist")
    cfg:set("unitControl.aoeRadius", 20)
    cfg:set("unitControl.saveUltForBoss", true)
    cfg:set("unitControl.ultCooldownThreshold", 60)

    local scanner = StateScanner.new({ eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)

    local ctrl = UnitController.new({
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        clock = clockFn,
    })

    local snap = scanner:scan()
    local tower = scanner:getControlledTower()
    assertNotNil(tower, "controlled tower found")

    -- 1. Targeting strategy checks (clear lock between strategy checks)
    ctrl:clearLockedTarget()
    local tgtCluster, metaCluster = ctrl:acquireTarget(tower, snap, "cluster_aoe")
    assertTrue(tgtCluster.id:find("e_cluster_", 1, true) ~= nil, "cluster_aoe picks 3-mob cluster center")
    assertEqual(metaCluster.clusterCount, 3, "cluster count is 3")

    ctrl:clearLockedTarget()
    local tgtFly = ctrl:acquireTarget(tower, snap, "flying_first")
    assertEqual(tgtFly.id, "e_fly", "flying_first prioritizes flying enemy")

    -- Add a Boss and test boss_first
    local boss = ctx.createInstance("Model", "Astro Juggernaut", { Position = MockRoblox.Vector3.new(0, 0, 30) })
    boss:SetAttribute("Id", "boss_jug")
    boss:SetAttribute("HP", 90000000)
    boss:SetAttribute("MaxHP", 90000000)
    enemiesFolder:AddChild(boss)
    snap = scanner:scan()

    ctrl:clearLockedTarget()
    local tgtBoss = ctrl:acquireTarget(tower, snap, "boss_first")
    assertEqual(tgtBoss.id, "boss_jug", "boss_first prioritizes Boss")

    -- 2. Narrow cone gate (15 deg Combo) + saveUltForBoss test:
    -- Remove boss so saveUltForBoss holds Core (100s CD >= 60s), and keep only soloMob at (0, 0, 25)
    enemiesFolder:RemoveChild(boss)
    enemiesFolder:RemoveChild(flyer)
    for _, ch in ipairs(enemiesFolder:GetChildren()) do
        if ch.Name:find("Cluster Mob", 1, true) then
            enemiesFolder:RemoveChild(ch)
        end
    end

    -- Put HeavyPunch & Laser on cooldown via Abilities folder so only Core (saved!) and Combo (15 deg, range 35) are ready
    local abFolder = ctx.createInstance("Folder", "Abilities")
    local hpAb = ctx.createInstance("Folder", "HeavyPunch")
    hpAb:SetAttribute("Slot", 2)
    hpAb:SetAttribute("Cooldown", 25)
    hpAb:SetAttribute("Remaining", 20)
    hpAb:SetAttribute("Ready", false)
    abFolder:AddChild(hpAb)
    local laserAb = ctx.createInstance("Folder", "Laser")
    laserAb:SetAttribute("Slot", 4)
    laserAb:SetAttribute("Cooldown", 0.4)
    laserAb:SetAttribute("Remaining", 0.3)
    laserAb:SetAttribute("Ready", false)
    abFolder:AddChild(laserAb)
    g5:AddChild(abFolder)

    -- Face +X (1, 0, 0) while target is at +Z (0, 0, 25) -> 90 deg off (> 7.5 deg half-cone of 15 deg Combo)
    ctrl:clearLockedTarget()
    ctrl:setFacing("g5_combat", { x = 1, y = 0, z = 0 })
    cfg:set("unitControl.targetMode", "first")

    scanner:scan()
    local tickAlign = ctrl:tick()
    assertEqual(tickAlign.action, "aligning_cone", "narrow 15deg Combo gated while 90deg off-axis; Core saved for Boss")
    assertEqual(tickAlign.blockedSkill, "Combo", "Combo was the cone-gated skill")
    assertEqual(#driveRem.calls, 1, "DriveUnit called once to turn/align")
    assertNil(driveRem.calls[1][2].skillSlot, "no skillSlot pressed during alignment turn")

    -- Next tick: unit is now aligned toward +Z -> Combo fires!
    local tickFire = ctrl:tick()
    assertEqual(tickFire.action, "skill_used", "Combo fired once aligned within 15deg cone")
    assertEqual(tickFire.skillName, "Combo", "Combo skill used")
    assertEqual(driveRem.calls[2][2].skillSlot, 3, "Combo slot 3 sent")

    -- Now spawn a Boss -> saveUltForBoss releases Core (360 deg omnidirectional, slot 1)!
    enemiesFolder:AddChild(boss)
    cfg:set("unitControl.targetMode", "boss_first")
    ctrl:setFacing("g5_combat", { x = 1, y = 0, z = 0 }) -- even 90deg off, Core is 360deg!
    scanner:scan()
    local tickUlt = ctrl:tick()
    assertEqual(tickUlt.action, "skill_used", "Core unleashed immediately when Boss appears")
    assertEqual(tickUlt.skillName, "Core", "Core ultimate used on Boss")

    -- 3. Leash positioning test: anchor at (0,0,0), leashRadius=20, unit at (25,0,0) -> returns toward anchor
    cfg:set("unitControl.movementMode", "leash_chase")
    cfg:set("unitControl.leashRadius", 20)
    ctrl:setAnchor("g5_combat", { x = 0, y = 0, z = 0 })
    g5.Position = MockRoblox.Vector3.new(25, 0, 0)
    scanner:scan()
    local moveBack = ctrl:computeMoveDirection(scanner:getControlledTower(), boss, 35, "leash_chase")
    assertTrue(moveBack.x < -0.5, "leash_chase pulls unit back toward anchor when beyond leashRadius")

    -- 4. Stun pause check
    g5:SetAttribute("IsStunned", true)
    scanner:scan()
    local tickStun = ctrl:tick()
    assertEqual(tickStun.action, "stunned_pause", "pauses driving while controlled unit is stunned")
end)

--------------------------------------------------------------------------------
-- Round #4: Macro Engine, Smart Economy & Match Automation Tests
--------------------------------------------------------------------------------

runTest("MacroEngine: snapshot-diff recording (place/upgrade/target/sell), map anchor relPos & JSON persistence", function()
    local ctx = MockRoblox.install({ withExecutorFS = true })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local MacroEngine = Import("modules/macro_engine")

    Env.ProbeCapabilities()
    local bus = EventBus.new()
    local cfg = Config.new({ env = Env, eventBus = bus })
    local clockVal = 100
    local clockFn = function() return clockVal end

    -- Map anchor at (100, 10, 200)
    local mapFolder = ctx.createInstance("Folder", "Map")
    local anchorPart = ctx.createInstance("Part", "MapAnchor", { Position = MockRoblox.Vector3.new(100, 10, 200) })
    mapFolder:AddChild(anchorPart)
    ctx.workspace:AddChild(mapFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:SetAttribute("Wave", 1)
    matchInfo:SetAttribute("Cash", 2000)
    matchInfo:SetAttribute("MatchResult", "ongoing")
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    ctx.workspace:AddChild(towersFolder)

    local scanner = StateScanner.new({ env = Env, eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    local macro = MacroEngine.new({
        env = Env,
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        clock = clockFn,
    })

    scanner:scan()
    local okStart = macro:startRecording("farm_run_1")
    assertTrue(okStart, "startRecording succeeded")
    assertTrue(macro:isRecording(), "engine is recording")

    -- Place a Dancing Camera at world (115, 10, 225) -> relPos (15, 0, 25)
    local dc = ctx.createInstance("Model", "Dancing Camera", { Position = MockRoblox.Vector3.new(115, 10, 225) })
    dc:SetAttribute("Id", "dc_rec_1")
    dc:SetAttribute("Owner", "LocalTester")
    dc:SetAttribute("Level", 1)
    dc:SetAttribute("UpgradeCost", 500)
    dc:SetAttribute("TargetPriority", "First")
    towersFolder:AddChild(dc)

    scanner:scan()
    local r1 = macro:tick()
    assertEqual(r1.captured, 1, "captured 1 place step")

    -- Upgrade to level 2 and switch priority to Strongest on Wave 2
    matchInfo:SetAttribute("Wave", 2)
    dc:SetAttribute("Level", 2)
    dc:SetAttribute("TargetPriority", "Strongest")
    scanner:scan()
    local r2 = macro:tick()
    assertEqual(r2.captured, 2, "captured upgrade + target steps")

    -- Explicit ability step
    local abStep = macro:recordStep({ action = "ability", towerId = "dc_rec_1", ability = 1 })
    assertEqual(abStep.towerTag, "T1", "explicit recordStep resolves towerTag from towerId")

    -- Sell tower on Wave 3
    matchInfo:SetAttribute("Wave", 3)
    towersFolder:RemoveChild(dc)
    scanner:scan()
    local r3 = macro:tick()
    assertEqual(r3.captured, 1, "captured sell step")

    local savedData, saveErr = macro:stopRecording(true)
    assertNil(saveErr, "stopRecording saved without error")
    assertEqual(#savedData.steps, 5, "5 total steps recorded (place, upgrade, target, ability, sell)")
    assertEqual(savedData.steps[1].action, "place", "step 1 is place")
    assertEqual(savedData.steps[1].towerTag, "T1", "step 1 assigned tag T1")
    assertTrue(math.abs(savedData.steps[1].relPos.dx - 15) <= 1e-6, "relPos.dx normalized to 15")
    assertTrue(math.abs(savedData.steps[1].relPos.dy - 0) <= 1e-6, "relPos.dy normalized to 0")
    assertTrue(math.abs(savedData.steps[1].relPos.dz - 25) <= 1e-6, "relPos.dz normalized to 25")
    assertEqual(savedData.steps[2].action, "upgrade", "step 2 is upgrade")
    assertEqual(savedData.steps[2].towerTag, "T1", "step 2 linked to T1")
    assertEqual(savedData.steps[2].cost, 500, "step 2 captured previous upgradeCost")
    assertEqual(savedData.steps[3].action, "target", "step 3 is target")
    assertEqual(savedData.steps[3].targetPriority, "Strongest", "step 3 targetPriority is Strongest")
    assertEqual(savedData.steps[5].action, "sell", "step 5 is sell")

    -- Persistence: list, load, export, import, delete
    local list1 = macro:listMacros()
    assertEqual(#list1, 1, "listMacros returns 1 macro")
    assertEqual(list1[1], "farm_run_1", "macro name matches")

    local exported, expErr = macro:exportMacroJSON("farm_run_1")
    assertNil(expErr, "exportMacroJSON succeeded")
    assertNotNil(exported, "exported JSON non-nil")

    local okImp = macro:importMacroJSON("farm_copy", exported)
    assertTrue(okImp, "importMacroJSON succeeded")
    local loadedCopy = macro:loadMacro("farm_copy")
    assertEqual(#loadedCopy.steps, 5, "imported copy preserves all 5 steps")

    local okDel = macro:deleteMacro("farm_copy")
    assertTrue(okDel, "deleteMacro succeeded")
    assertEqual(#macro:listMacros(), 1, "listMacros back to 1 after delete")
end)

runTest("MacroEngine: wave+cash dual-gating, towerTag cross-match mapping & UnitController seamless yield", function()
    local ctx = MockRoblox.install({ withExecutorFS = false })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local UnitController = Import("modules/unit_controller")
    local MacroEngine = Import("modules/macro_engine")

    local bus = EventBus.new()
    local cfg = Config.new({ env = Env, eventBus = bus })
    cfg:set("unitControl.enabled", true, { noSave = true })
    cfg:set("unitControl.pilotMode", "boss_only", { noSave = true })

    local clockVal = 10
    local clockFn = function() return clockVal end

    -- Shifted map anchor at (500, 0, -300) to test anchor restoration
    local mapFolder = ctx.createInstance("Folder", "Map")
    local anchorPart = ctx.createInstance("Part", "MapAnchor", { Position = MockRoblox.Vector3.new(500, 0, -300) })
    mapFolder:AddChild(anchorPart)
    ctx.workspace:AddChild(mapFolder)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:SetAttribute("Wave", 1)
    matchInfo:SetAttribute("Cash", 200)
    matchInfo:SetAttribute("MatchResult", "ongoing")
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local g5 = ctx.createInstance("Model", "G-Toilet 5.0", { Position = MockRoblox.Vector3.new(500, 0, -300) })
    g5:SetAttribute("Id", "g5_pilot")
    g5:SetAttribute("Owner", "LocalTester")
    g5:SetAttribute("IsControllable", true)
    g5:SetAttribute("IsControlled", false)
    towersFolder:AddChild(g5)
    ctx.workspace:AddChild(towersFolder)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    local boss = ctx.createInstance("Model", "G-Toilet", { Position = MockRoblox.Vector3.new(520, 0, -300) })
    boss:SetAttribute("Id", "boss_1")
    boss:SetAttribute("HP", 100000000)
    boss:SetAttribute("MaxHP", 100000000)
    enemiesFolder:AddChild(boss)
    ctx.workspace:AddChild(enemiesFolder)

    local remotes = ctx.createInstance("Folder", "Remotes")
    local callSequence = {}
    local placeRem = ctx.createRemoteFunction("PlaceTower", function(unitName, worldPos)
        callSequence[#callSequence + 1] = "place"
        -- Spawn new tower with a brand-new runtime ID!
        local spawned = ctx.createInstance("Model", tostring(unitName), {
            Position = MockRoblox.Vector3.new(worldPos.x, worldPos.y, worldPos.z),
        })
        spawned:SetAttribute("Id", "runtime_new_99")
        spawned:SetAttribute("Owner", "LocalTester")
        spawned:SetAttribute("Level", 1)
        spawned:SetAttribute("UpgradeCost", 800)
        towersFolder:AddChild(spawned)
        return true
    end)
    local upgradeRem = ctx.createRemoteFunction("UpgradeTower", function(target)
        callSequence[#callSequence + 1] = "upgrade:" .. tostring(target and target:GetAttribute("Id"))
        if target then
            target:SetAttribute("Level", (target:GetAttribute("Level") or 1) + 1)
        end
        return true
    end)
    local exitRem = ctx.createRemoteFunction("ExitControl", function()
        callSequence[#callSequence + 1] = "exit_control"
        g5:SetAttribute("IsControlled", false)
        return true
    end)
    local enterRem = ctx.createRemoteFunction("EnterControl", function()
        callSequence[#callSequence + 1] = "enter_control"
        g5:SetAttribute("IsControlled", true)
        return true
    end)
    remotes:AddChild(placeRem)
    remotes:AddChild(upgradeRem)
    remotes:AddChild(exitRem)
    remotes:AddChild(enterRem)
    ctx.replicatedStorage:AddChild(remotes)

    local scanner = StateScanner.new({ env = Env, eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)
    local ctrl = UnitController.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, clock = clockFn })
    local macro = MacroEngine.new({
        env = Env,
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        unitController = ctrl,
        clock = clockFn,
    })

    scanner:scan()
    -- UnitController enters auto-pilot because Boss is active
    ctrl:tick()
    assertTrue(ctrl:isAutoPiloting(), "UnitController is auto-piloting G-Toilet 5.0")
    callSequence = {}

    local testMacro = {
        name = "adaptive_test",
        steps = {
            { action = "place", wave = 2, unitName = "Dancing Camera", towerTag = "T1", cost = 500, relPos = { dx = 10, dy = 0, dz = -5 } },
            { action = "upgrade", wave = 2, unitName = "Dancing Camera", towerTag = "T1", cost = 800 },
        },
    }
    assertTrue(macro:startPlayback(testMacro), "startPlayback succeeded")

    -- Wave 1 < 2 -> waiting_wave
    local t1 = macro:tick()
    assertEqual(t1.action, "waiting_wave", "gates on wave before step.wave")
    assertEqual(macro:getStatus().waitReason, "waiting_wave", "getStatus reports waiting_wave")

    -- Wave 2, cash 200 < 500 -> waiting_cash
    matchInfo:SetAttribute("Wave", 2)
    scanner:scan()
    local t2 = macro:tick()
    assertEqual(t2.action, "waiting_cash", "gates on cash before requiredCash")
    assertEqual(macro:getStatus().waitReason, "waiting_cash", "getStatus reports waiting_cash")

    -- Wave 2, cash 600 >= 500 -> suspends UnitController, places at (510, 0, -305), resumes UnitController!
    matchInfo:SetAttribute("Cash", 600)
    scanner:scan()
    local t3 = macro:tick()
    assertEqual(t3.action, "step_executed", "step 1 place executed")
    assertEqual(#placeRem.calls, 1, "PlaceTower remote called once")
    assertTrue(math.abs(placeRem.calls[1][2].x - 510) <= 1e-6, "worldPos.x restored from anchor + relPos")
    assertTrue(math.abs(placeRem.calls[1][2].z - (-305)) <= 1e-6, "worldPos.z restored from anchor + relPos")
    assertEqual(callSequence[1], "exit_control", "exited unit control before placing tower")
    assertEqual(callSequence[2], "place", "placed tower while control suspended")
    assertEqual(callSequence[3], "enter_control", "resumed unit control after placing tower")
    assertTrue(ctrl:isAutoPiloting(), "UnitController resumed auto-piloting")

    -- Step 2 upgrade needs 800 cash (currently 600) -> waiting_cash
    scanner:scan()
    local t4 = macro:tick()
    assertEqual(t4.action, "waiting_cash", "step 2 gates on live upgradeCost 800")

    -- Give 1000 cash -> upgrades runtime_new_99 mapped via towerTag T1!
    matchInfo:SetAttribute("Cash", 1000)
    scanner:scan()
    local t5 = macro:tick()
    assertEqual(t5.action, "step_executed", "step 2 upgrade executed via towerTag T1 -> runtime_new_99")
    assertEqual(callSequence[5], "upgrade:runtime_new_99", "upgraded newly spawned runtime tower ID")
    assertEqual(macro:getStatus().state, "completed", "macro playback completed")
end)

runTest("MacroEngine: smart economy assistant (economy priority, DJ Woman Lv.1 cap/unlock & late-wave auto-sell)", function()
    local ctx = MockRoblox.install({ withExecutorFS = false })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local MacroEngine = Import("modules/macro_engine")

    local bus = EventBus.new()
    local cfg = Config.new({ env = Env, eventBus = bus })
    cfg:set("macro.autoUpgrade", true, { noSave = true })
    cfg:set("macro.prioritizeEconomy", true, { noSave = true })
    cfg:set("macro.unitLevelCaps", { ["DJ Woman"] = 1 }, { noSave = true })
    cfg:set("macro.unlockCapsAtWave", 20, { noSave = true })
    cfg:set("macro.autoSellEconomyWave", 25, { noSave = true })

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:SetAttribute("Wave", 5)
    matchInfo:SetAttribute("Cash", 5000)
    matchInfo:SetAttribute("MatchResult", "ongoing")
    ctx.replicatedStorage:AddChild(matchInfo)

    local towersFolder = ctx.createInstance("Folder", "Towers")
    local farm = ctx.createInstance("Model", "Dancing Camera")
    farm:SetAttribute("Id", "farm_1")
    farm:SetAttribute("Owner", "LocalTester")
    farm:SetAttribute("Level", 1)
    farm:SetAttribute("MaxLevel", 2)
    farm:SetAttribute("UpgradeCost", 1000)
    towersFolder:AddChild(farm)

    local dj = ctx.createInstance("Model", "DJ Woman")
    dj:SetAttribute("Id", "dj_1")
    dj:SetAttribute("Owner", "LocalTester")
    dj:SetAttribute("Level", 1)
    dj:SetAttribute("MaxLevel", 5)
    dj:SetAttribute("UpgradeCost", 400)
    towersFolder:AddChild(dj)

    local dps = ctx.createInstance("Model", "Ultimate Clockman")
    dps:SetAttribute("Id", "dps_1")
    dps:SetAttribute("Owner", "LocalTester")
    dps:SetAttribute("Level", 1)
    dps:SetAttribute("MaxLevel", 2)
    dps:SetAttribute("UpgradeCost", 800)
    towersFolder:AddChild(dps)
    ctx.workspace:AddChild(towersFolder)

    local remotes = ctx.createInstance("Folder", "Remotes")
    local upgradeRem = ctx.createRemoteFunction("UpgradeTower", function(target)
        target:SetAttribute("Level", (target:GetAttribute("Level") or 1) + 1)
        return true
    end)
    local sellRem = ctx.createRemoteFunction("SellTower", function(target)
        towersFolder:RemoveChild(target)
        return true
    end)
    remotes:AddChild(upgradeRem)
    remotes:AddChild(sellRem)
    ctx.replicatedStorage:AddChild(remotes)

    local scanner = StateScanner.new({ env = Env, eventBus = bus, config = cfg })
    local bridge = ActionBridge.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner })
    bridge:setActionCooldown(0)
    local macro = MacroEngine.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge })

    -- Tick 1: prioritizeEconomy upgrades Dancing Camera first even though DJ/DPS are cheaper
    scanner:scan()
    local r1 = macro:tick()
    assertEqual(r1.action, "auto_upgrade", "upgraded economy tower first")
    assertEqual(r1.towerId, "farm_1", "Dancing Camera upgraded to max level 2")

    -- Tick 2: farm is now max; DJ Woman is capped at Lv.1 on wave 5 -> upgrades Ultimate Clockman
    scanner:scan()
    local r2 = macro:tick()
    assertEqual(r2.action, "auto_upgrade", "upgraded DPS while DJ Woman is capped at Lv.1")
    assertEqual(r2.towerId, "dps_1", "Ultimate Clockman upgraded to max level 2")

    -- Tick 3: both farm and dps maxed; DJ Woman still capped at Lv.1 -> waiting
    scanner:scan()
    local r3 = macro:tick()
    assertEqual(r3.action, "economy_waiting", "DJ Woman stays locked at Lv.1 before unlockCapsAtWave")

    -- Wave 20: unlockCapsAtWave reached -> DJ Woman unlocks and upgrades!
    matchInfo:SetAttribute("Wave", 20)
    scanner:scan()
    local r4 = macro:tick()
    assertEqual(r4.action, "auto_upgrade", "DJ Woman unlocked at wave 20")
    assertEqual(r4.towerId, "dj_1", "DJ Woman upgraded")

    -- Wave 25: autoSellEconomyWave reached -> Dancing Camera sold automatically!
    matchInfo:SetAttribute("Wave", 25)
    scanner:scan()
    local r5 = macro:tick()
    assertEqual(r5.action, "auto_sell_economy", "economy tower sold at wave 25")
    assertEqual(r5.towerId, "farm_1", "Dancing Camera sold")
    assertEqual(#sellRem.calls, 1, "SellTower called once")
end)

runTest("MatchAutomation: smart auto-skip guards, delayed auto-replay & cross-match reset loop", function()
    local ctx = MockRoblox.install({ withExecutorFS = false })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local SkillScheduler = Import("modules/skill_scheduler")
    local MacroEngine = Import("modules/macro_engine")
    local MatchAutomation = Import("modules/match_automation")

    local bus = EventBus.new()
    local cfg = Config.new({ env = Env, eventBus = bus })
    cfg:set("automation.enabled", true, { noSave = true })
    cfg:set("automation.autoSkipWave", true, { noSave = true })
    cfg:set("automation.stopSkipOnBoss", true, { noSave = true })
    cfg:set("automation.noSkipWaves", "20, 25", { noSave = true })
    cfg:set("automation.minBaseHpPercentToSkip", 30, { noSave = true })
    cfg:set("automation.targetSpeed", 2, { noSave = true })
    cfg:set("automation.autoReplay", true, { noSave = true })
    cfg:set("automation.endActionDelaySec", 2.0, { noSave = true })
    cfg:set("macro.loopMacro", true, { noSave = true })

    local clockVal = 100
    local clockFn = function() return clockVal end

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:SetAttribute("Wave", 5)
    matchInfo:SetAttribute("BaseHP", 100)
    matchInfo:SetAttribute("MaxBaseHP", 100)
    matchInfo:SetAttribute("GameSpeed", 1)
    matchInfo:SetAttribute("MatchResult", "ongoing")
    ctx.replicatedStorage:AddChild(matchInfo)

    ctx.localPlayer:SetAttribute("Credits", 1000)

    local enemiesFolder = ctx.createInstance("Folder", "Enemies")
    ctx.workspace:AddChild(enemiesFolder)

    local remotes = ctx.createInstance("Folder", "Remotes")
    local skipRem = ctx.createRemoteEvent("SkipWave")
    local speedRem = ctx.createRemoteEvent("SetSpeed")
    local replayRem = ctx.createRemoteEvent("ReplayMatch")
    remotes:AddChild(skipRem)
    remotes:AddChild(speedRem)
    remotes:AddChild(replayRem)
    ctx.replicatedStorage:AddChild(remotes)

    local scanner = StateScanner.new({ env = Env, eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    bridge:setActionCooldown(0)
    local scheduler = SkillScheduler.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, clock = clockFn })
    local macro = MacroEngine.new({ env = Env, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, clock = clockFn })
    local auto = MatchAutomation.new({
        env = Env,
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        skillScheduler = scheduler,
        macroEngine = macro,
        clock = clockFn,
    })

    -- Start a completed macro so we can verify loopMacro restarts it on new match
    macro:startPlayback({
        name = "loop_test",
        steps = { { action = "skipWave", wave = 1 } },
    })
    macro._playbackState = "completed"
    scheduler._chainLocks["timestop"] = { expiresAt = 999 }

    -- Tick 1: maintains gameSpeed -> 2
    scanner:scan()
    local rSpeed = auto:tick()
    assertEqual(rSpeed.action, "set_speed", "auto adjusts gameSpeed to targetSpeed=2")
    assertEqual(#speedRem.calls, 1, "SetSpeed remote fired")
    matchInfo:SetAttribute("GameSpeed", 2)

    -- Tick 2: normal wave 5 -> skips wave
    scanner:scan()
    local rSkip = auto:tick()
    assertEqual(rSkip.action, "skipped_wave", "auto skips normal wave 5")
    assertEqual(#skipRem.calls, 1, "SkipWave remote fired")

    -- Wave 20 (in noSkipWaves) -> blocked
    clockVal = 105
    matchInfo:SetAttribute("Wave", 20)
    scanner:scan()
    local rNoSkip = auto:tick()
    assertEqual(rNoSkip.action, "skip_blocked", "noSkipWaves blocks wave 20")
    assertEqual(rNoSkip.reason, "no_skip_wave", "reason is no_skip_wave")

    -- Wave 21 with active Boss -> blocked
    matchInfo:SetAttribute("Wave", 21)
    local boss = ctx.createInstance("Model", "G-Toilet")
    boss:SetAttribute("Id", "b_21")
    boss:SetAttribute("HP", 50000000)
    boss:SetAttribute("MaxHP", 50000000)
    enemiesFolder:AddChild(boss)
    scanner:scan()
    local rBoss = auto:tick()
    assertEqual(rBoss.action, "skip_blocked", "stopSkipOnBoss blocks when Boss alive")
    assertEqual(rBoss.reason, "boss_active", "reason is boss_active")

    -- Remove boss, drop BaseHP to 20% (< 30%) -> blocked
    enemiesFolder:RemoveChild(boss)
    matchInfo:SetAttribute("BaseHP", 20)
    scanner:scan()
    local rLowHp = auto:tick()
    assertEqual(rLowHp.action, "skip_blocked", "minBaseHpPercentToSkip blocks at 20% HP")
    assertEqual(rLowHp.reason, "low_base_hp", "reason is low_base_hp")

    -- Match ends in Victory (+350 credits) -> non-blocking delay 2.0s before replay
    clockVal = 200
    ctx.localPlayer:SetAttribute("Credits", 1350)
    matchInfo:SetAttribute("MatchResult", "Victory")
    scanner:scan()
    local rWait = auto:tick()
    assertEqual(rWait.action, "waiting_end_delay", "waits endActionDelaySec non-blockingly")
    assertEqual(#replayRem.calls, 0, "ReplayMatch not fired before delay elapses")

    clockVal = 202.5
    local rReplay = auto:tick()
    assertEqual(rReplay.action, "replayed", "fires ReplayMatch after delay")
    assertEqual(#replayRem.calls, 1, "ReplayMatch called once")

    -- New match starts at Wave 1 -> resets skillScheduler & restarts macro playback!
    matchInfo:SetAttribute("MatchResult", "ongoing")
    matchInfo:SetAttribute("Wave", 1)
    matchInfo:SetAttribute("BaseHP", 100)
    scanner:scan()
    local rReset = auto:tick()
    assertEqual(rReset.action, "match_reset", "detected new match start and reset state")
    assertTrue(rReset.macroRestarted, "loopMacro restarted macro playback")
    assertEqual(macro:getStatus().state, "playing", "macro playback back to playing")
    assertEqual(macro:getStatus().currentStep, 1, "macro step reset to 1")
    assertNil(scheduler._chainLocks["timestop"], "skillScheduler runtime state cleared on new match")

    local stats = auto:getSessionStats()
    assertEqual(stats.matchesPlayed, 1, "session stats recorded 1 match")
    assertEqual(stats.wins, 1, "session stats recorded 1 win")
    assertEqual(stats.totalCreditsGained, 350, "session stats tracked +350 credits")
    assertTrue(math.abs(stats.lastMatchDurationSec - 100) <= 1e-6, "session stats tracked match duration")
end)

runTest("MatchAutomation: Anti-AFK Idled, Low-GFX suppress/restore & Webhook send/graceful fallback", function()
    -- Part A: With HTTP request supported (syn.request)
    local ctx = MockRoblox.install({
        withExecutorFS = false,
        withHttpRequest = true,
        httpRequestProvider = "syn",
    })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local Logger = Import("core/logger")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local MatchAutomation = Import("modules/match_automation")

    local caps = Env.ProbeCapabilities()
    assertTrue(caps.httpRequest, "Env.ProbeCapabilities detects syn.request")

    local logger = Logger.new({ silent = true })
    local bus = EventBus.new(logger)
    local cfg = Config.new({ env = Env, logger = logger, eventBus = bus })
    cfg:set("general.antiAfk", true, { noSave = true })
    cfg:set("automation.webhookUrl", "https://example.invalid/webhook", { noSave = true })

    local p1 = ctx.createInstance("ParticleEmitter", "Sparks", { Enabled = true })
    local p2 = ctx.createInstance("Trail", "SwordTrail", { Enabled = false })
    local p3 = ctx.createInstance("Beam", "LaserBeam", { Enabled = true })
    ctx.workspace:AddChild(p1)
    ctx.workspace:AddChild(p2)
    ctx.workspace:AddChild(p3)

    local matchInfo = ctx.createInstance("Folder", "MatchInfo")
    matchInfo:SetAttribute("Wave", 10)
    matchInfo:SetAttribute("MatchResult", "ongoing")
    ctx.replicatedStorage:AddChild(matchInfo)

    local scanner = StateScanner.new({ env = Env, logger = logger, eventBus = bus, config = cfg })
    local bridge = ActionBridge.new({ env = Env, logger = logger, eventBus = bus, config = cfg, scanner = scanner })
    local auto = MatchAutomation.new({
        env = Env,
        logger = logger,
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
    })

    auto:start()
    -- Anti-AFK Idled trigger
    ctx.localPlayer.Idled:Fire()
    assertEqual(auto:getSessionStats().antiAfkCount, 1, "Idled signal triggered Anti-AFK")
    assertTrue(#ctx.inputLog.antiAfk >= 2, "VirtualUser CaptureController + ClickButton2 called")

    -- Low-GFX enable & restore
    local affected = auto:setLowGfx(true)
    assertEqual(affected, 3, "Low-GFX processed 3 visual effect instances")
    assertFalse(p1.Enabled, "ParticleEmitter disabled")
    assertFalse(p2.Enabled, "Trail remains disabled")
    assertFalse(p3.Enabled, "Beam disabled")

    auto:setLowGfx(false)
    assertTrue(p1.Enabled, "ParticleEmitter restored to true")
    assertFalse(p2.Enabled, "Trail restored to original false")
    assertTrue(p3.Enabled, "Beam restored to true")

    -- Webhook send on match end
    matchInfo:SetAttribute("MatchResult", "Defeat")
    scanner:scan()
    assertEqual(#ctx.httpRequests, 1, "Webhook POST sent on match end")
    assertEqual(ctx.httpRequests[1].Url, "https://example.invalid/webhook", "Webhook URL matches")
    assertEqual(ctx.httpRequests[1].Method, "POST", "Webhook method is POST")
    auto:destroy()

    -- Part B: Graceful degradation when executor HTTP is unavailable
    local ctxNoHttp = MockRoblox.install({ withExecutorFS = false, withHttpRequest = false })
    local Import2 = MockRoblox.createImport("src")
    local Env2 = Import2("core/env")
    local Logger2 = Import2("core/logger")
    local EventBus2 = Import2("core/event_bus")
    local Config2 = Import2("core/config")
    local MatchAutomation2 = Import2("modules/match_automation")

    local caps2 = Env2.ProbeCapabilities()
    assertFalse(caps2.httpRequest, "httpRequest false when unsupported")
    local okReq, reqErr = Env2.HttpRequest({ Url = "https://example.invalid/test" })
    assertFalse(okReq, "Env.HttpRequest returns false when unsupported")
    assertEqual(reqErr, "http request not supported", "exact graceful error message")

    local logger2 = Logger2.new({ silent = true })
    local cfg2 = Config2.new({ env = Env2, logger = logger2 })
    cfg2:set("automation.webhookUrl", "https://example.invalid/webhook", { noSave = true })
    local auto2 = MatchAutomation2.new({ env = Env2, logger = logger2, eventBus = EventBus2.new(logger2), config = cfg2 })
    -- Must not throw when webhook fails
    auto2:_onMatchEnded("victory", { wave = 30, credits = 500 })
    assertEqual(auto2:getSessionStats().wins, 1, "match stats still recorded when webhook degrades gracefully")
    assertNotNil(ctxNoHttp, "no-http context valid")
end)

--------------------------------------------------------------------------------
-- Round #5: Native Adaptive UI & v1.0.0 End-to-End Tests
--------------------------------------------------------------------------------

runTest("UI: secure mount (gethui priority & PlayerGui fallback), floating pill & RightShift toggle with TextBox focus guard", function()
    -- 1. gethui priority
    local ctx1 = MockRoblox.install({ withGethui = true, withCoreGui = true, withClipboard = true })
    local Import1 = MockRoblox.createImport("src")
    local Env1 = Import1("core/env")
    local Logger1 = Import1("core/logger")
    local EventBus1 = Import1("core/event_bus")
    local Config1 = Import1("core/config")
    local MainWindow1 = Import1("ui/main_window")

    local caps1 = Env1.ProbeCapabilities()
    assertTrue(caps1.gethui, "ProbeCapabilities detects gethui")
    assertTrue(caps1.clipboard, "ProbeCapabilities detects clipboard")
    assertEqual(Env1.GetSecureGuiParent(), ctx1.huiContainer, "GetSecureGuiParent prioritizes gethui over CoreGui/PlayerGui")

    local okClip = Env1.SetClipboard("hello_clip")
    assertTrue(okClip, "Env.SetClipboard succeeds")
    assertEqual(ctx1.clipboardHistory[1], "hello_clip", "clipboard recorded text")

    local bus1 = EventBus1.new()
    local cfg1 = Config1.new({ env = Env1, eventBus = bus1 })
    local ui1 = MainWindow1.new({
        env = Env1,
        logger = Logger1.new({ silent = true }),
        eventBus = bus1,
        config = cfg1,
    })
    local okMount = ui1:mount()
    assertTrue(okMount, "UI mounted cleanly")
    local gui1 = ui1:getScreenGui()
    assertNotNil(gui1, "ScreenGui created")
    assertEqual(gui1.Parent, ctx1.huiContainer, "ScreenGui mounted under gethui container")
    assertTrue(ui1:isVisible(), "MainWindow starts visible")

    -- Minimize -> floating pill shown
    ui1:getControl("minimizeBtn").trigger()
    assertFalse(ui1:isVisible(), "MainWindow hidden after minimize")
    assertTrue(gui1:FindFirstChild("FloatingPill").Visible, "FloatingPill visible while minimized")

    -- Tap floating pill -> MainWindow restored
    gui1:FindFirstChild("FloatingPill").MouseButton1Click:Fire()
    assertTrue(ui1:isVisible(), "MainWindow restored via FloatingPill click")
    assertFalse(gui1:FindFirstChild("FloatingPill").Visible, "FloatingPill hidden while window visible")

    -- RightShift hotkey toggles visibility
    local rsInput = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.RightShift }
    ctx1.userInputService.InputBegan:Fire(rsInput, false)
    assertFalse(ui1:isVisible(), "RightShift hides MainWindow")

    -- RightShift ignored when gameProcessedEvent == true
    ctx1.userInputService.InputBegan:Fire(rsInput, true)
    assertFalse(ui1:isVisible(), "RightShift ignored when gameProcessedEvent is true")

    -- RightShift ignored when a TextBox is focused
    local dummyBox = Instance.new("TextBox")
    ctx1.userInputService:SetFocusedTextBox(dummyBox)
    ctx1.userInputService.InputBegan:Fire(rsInput, false)
    assertFalse(ui1:isVisible(), "RightShift ignored when TextBox is focused")

    -- Clear focus -> RightShift restores window
    ctx1.userInputService:SetFocusedTextBox(nil)
    ctx1.userInputService.InputBegan:Fire(rsInput, false)
    assertTrue(ui1:isVisible(), "RightShift restores MainWindow when TextBox unfocused")

    ui1:destroy()
    assertNil(gui1.Parent, "ScreenGui detached on destroy")
    bus1:destroy()

    -- 2. Fallback to PlayerGui when gethui and CoreGui unavailable + clipboard graceful error
    local ctx2 = MockRoblox.install({ withGethui = false, withCoreGui = false, withClipboard = false })
    local Import2 = MockRoblox.createImport("src")
    local Env2 = Import2("core/env")
    local caps2 = Env2.ProbeCapabilities()
    assertFalse(caps2.gethui, "gethui absent")
    assertFalse(caps2.clipboard, "clipboard absent")
    local okNoClip, clipErr = Env2.SetClipboard("x")
    assertFalse(okNoClip, "SetClipboard returns false when unsupported")
    assertEqual(clipErr, "clipboard not supported", "SetClipboard returns expected error message")
    assertEqual(Env2.GetSecureGuiParent(), ctx2.playerGui, "GetSecureGuiParent falls back to PlayerGui")
end)

runTest("UI: 6-tab interactive bindings (Config, skill presets/rules, macro record + clipboard JSON, Sniffer)", function()
    local ctx = MockRoblox.install({
        withGethui = true,
        withClipboard = true,
        withHookMetamethod = true,
        withExecutorFS = false,
    })
    local Import = MockRoblox.createImport("src")
    local Env = Import("core/env")
    local Logger = Import("core/logger")
    local EventBus = Import("core/event_bus")
    local Config = Import("core/config")
    local StateScanner = Import("game/state_scanner")
    local ActionBridge = Import("game/action_bridge")
    local SkillScheduler = Import("modules/skill_scheduler")
    local UnitController = Import("modules/unit_controller")
    local MacroEngine = Import("modules/macro_engine")
    local MatchAutomation = Import("modules/match_automation")
    local MainWindow = Import("ui/main_window")

    Env.ProbeCapabilities()
    local bus = EventBus.new()
    local logger = Logger.new({ silent = true })
    local cfg = Config.new({ env = Env, logger = logger, eventBus = bus })
    local clockVal = 10
    local clockFn = function() return clockVal end

    -- Populate field tower + remote for testing
    local towersFolder = ctx.createInstance("Folder", "Towers")
    local clk = ctx.createInstance("Model", "Ultimate Clockman", { Position = MockRoblox.Vector3.new(10, 0, 10) })
    clk:SetAttribute("Id", "clk_ui_1")
    clk:SetAttribute("Owner", "LocalTester")
    towersFolder:AddChild(clk)
    ctx.workspace:AddChild(towersFolder)

    local remotes = ctx.createInstance("Folder", "Remotes")
    local testRem = ctx.createRemoteEvent("AbilityCast")
    remotes:AddChild(testRem)
    ctx.replicatedStorage:AddChild(remotes)

    local scanner = StateScanner.new({ env = Env, logger = logger, eventBus = bus, config = cfg, clock = clockFn })
    local bridge = ActionBridge.new({ env = Env, logger = logger, eventBus = bus, config = cfg, scanner = scanner, clock = clockFn })
    local skills = SkillScheduler.new({ env = Env, logger = logger, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, clock = clockFn })
    local unitCtrl = UnitController.new({ env = Env, logger = logger, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, clock = clockFn })
    local macro = MacroEngine.new({ env = Env, logger = logger, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, unitController = unitCtrl, clock = clockFn })
    local auto = MatchAutomation.new({ env = Env, logger = logger, eventBus = bus, config = cfg, scanner = scanner, bridge = bridge, skillScheduler = skills, macroEngine = macro, unitController = unitCtrl, clock = clockFn })

    scanner:scan()
    local ui = MainWindow.new({
        env = Env,
        logger = logger,
        eventBus = bus,
        config = cfg,
        scanner = scanner,
        bridge = bridge,
        skillScheduler = skills,
        unitController = unitCtrl,
        macroEngine = macro,
        matchAutomation = auto,
    })
    assertTrue(ui:mount(), "UI mounted")

    -- 1. Toggle updates Config
    ui:getControl("dash_unitControl").trigger()
    assertTrue(cfg:get("unitControl.enabled"), "Dashboard quick toggle enables unitControl.enabled in Config")
    assertTrue(ui:getControl("unit_enabled").getValue(), "Unit tab toggle synced with Dashboard toggle")

    -- 2. One-click import preset template + pick field tower + create custom skill rule
    ui:selectTab("skills")
    ui:getControl("skill_importAllPresets").trigger()
    assertEqual(#skills:getRules(), 4, "Imported all 4 skill preset templates")

    ui:getControl("skill_pickTower").trigger()
    assertEqual(ui:getControl("skill_unitName").getValue(), "Ultimate Clockman", "Picked field tower name into builder")
    ui:getControl("skill_ability").setValue("TimeStop", true)
    ui:getControl("skill_waves").setValue("15, 20, 25-30", true)
    ui:getControl("skill_chainGroup").selectOption("timestop", true)
    ui:getControl("skill_addRule").trigger()
    assertEqual(#skills:getRules(), 5, "Custom skill rule added via UI builder")

    -- 3. Macro recording start/stop & JSON clipboard export
    ui:selectTab("macro")
    ui:getControl("macro_nameInput").setValue("ui_test_macro", true)
    ui:getControl("macro_recordToggle").trigger()
    assertTrue(macro:isRecording(), "Macro recording started from UI")
    macro:recordStep({ action = "place", unitName = "Dancing Camera", wave = 1 })
    ui:getControl("macro_recordToggle").trigger()
    assertFalse(macro:isRecording(), "Macro recording stopped and saved from UI")

    ui:getControl("macro_exportBtn").trigger()
    assertEqual(#ctx.clipboardHistory, 1, "Macro JSON copied to clipboard")
    assertTrue(ctx.clipboardHistory[1]:find("Dancing Camera", 1, true) ~= nil, "Clipboard JSON contains recorded unit")

    -- DJ Woman lock button
    ui:getControl("eco_lockDjBtn").trigger()
    local caps = cfg:get("macro.unitLevelCaps", {})
    assertEqual(caps["DJ Woman"], 1, "One-click DJ Woman Lv.1 lock updated Config")

    -- 4. Remote Sniffer toggle & refresh
    ui:selectTab("profiles")
    ui:getControl("sniffer_toggleBtn").trigger()
    assertTrue(bridge:isSnifferActive(), "Sniffer started via UI")
    testRem:FireServer("clk_ui_1", "TimeStop")
    ui:getControl("sniffer_refreshBtn").trigger()
    local snifferRows = ui:getControl("sniffer_rows")
    assertNotNil(snifferRows[1], "Sniffer UI row rendered for captured Remote")
    snifferRows[1].trigger()
    assertTrue(ctx.clipboardHistory[2]:find("AbilityCast", 1, true) ~= nil, "Clicking sniffer row copies Remote path to clipboard")

    ui:destroy()
    auto:destroy()
    macro:destroy()
    skills:destroy()
    unitCtrl:destroy()
    bridge:destroy()
    bus:destroy()
end)

--------------------------------------------------------------------------------
-- Bundle Integration Tests (dist/skibi_defense.lua v1.0.0)
--------------------------------------------------------------------------------

runTest("dist/skibi_defense.lua: v1.0.0 standalone load, UI mount, hot-reload & clean Unload", function()
    local ctx = MockRoblox.install({
        placeId = 14279693118,
        withExecutorFS = false,
        withHookMetamethod = true,
        withGethui = true,
        withClipboard = true,
    })
    ctx.genv.__SKIBI_DEFENSE_BOOT_OPTS = { silent = true }

    local spark = ctx.createInstance("ParticleEmitter", "HotReloadSpark", { Enabled = true })
    ctx.workspace:AddChild(spark)

    assertNil(_G.Import, "Import global must not exist for standalone bundle test")
    local chunk1, err1 = loadfile("dist/skibi_defense.lua")
    assertNotNil(chunk1, "dist/skibi_defense.lua must load cleanly: " .. tostring(err1))

    local app1 = chunk1()
    assertNotNil(app1, "bundle returns App instance")
    assertEqual(app1.Version, "1.0.0", "App.Version is 1.0.0")
    assertEqual(app1.State, "running", "App #1 is running")
    assertNotNil(app1.Constants, "App.Constants exposed")
    assertNotNil(app1.Scanner, "App.Scanner exposed")
    assertNotNil(app1.Bridge, "App.Bridge exposed")
    assertNotNil(app1.SkillScheduler, "App.SkillScheduler exposed")
    assertNotNil(app1.UnitController, "App.UnitController exposed")
    assertNotNil(app1.MacroEngine, "App.MacroEngine exposed")
    assertNotNil(app1.MatchAutomation, "App.MatchAutomation exposed")
    assertNotNil(app1.UI, "App.UI exposed")
    assertTrue(app1.UI:isMounted(), "App #1 UI mounted automatically")
    local gui1 = app1.UI:getScreenGui()
    assertNotNil(gui1, "App #1 ScreenGui exists")
    assertEqual(gui1.Parent, ctx.huiContainer, "App #1 ScreenGui mounted in gethui")
    assertEqual(ctx.genv.__SKIBI_DEFENSE_INSTANCE, app1, "App #1 mounted on getgenv()")

    -- Enable LowGfx, start sniffer, attach connection/loop on App #1
    app1.MatchAutomation:setLowGfx(true)
    assertFalse(spark.Enabled, "LowGfx disabled spark on App #1")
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
    assertNil(gui1.Parent, "App #1 ScreenGui completely destroyed on hot-reload")
    assertEqual(#ctx.huiContainer:GetChildren(), 1, "No duplicate ScreenGui/pill overlap after hot-reload")
    assertTrue(spark.Enabled, "LowGfx effect restored on App #1 hot-reload unload")
    assertFalse(conn.Connected, "App #1 connection disconnected")
    assertTrue(cleanupRan, "App #1 cleanup executed")
    assertFalse(app1.Bridge:isSnifferActive(), "App #1 sniffer stopped")
    assertEqual(ctx.hookState.currentNamecall, ctx.hookState.originalNamecall, "original __namecall restored on hot-reload")
    assertEqual(app2.State, "running", "App #2 is running")
    assertEqual(ctx.genv.__SKIBI_DEFENSE_INSTANCE, app2, "getgenv() now points to App #2")

    -- Test one-click Unload button on App #2
    local gui2 = app2.UI:getScreenGui()
    app2.MatchAutomation:setLowGfx(true)
    assertTrue(app2.Bridge:startSniffer(20), "sniffer started on App #2")
    app2.UI:getControl("unloadBtn").trigger()

    assertEqual(app2.State, "unloaded", "App #2 unloaded via UI Unload button")
    assertNil(gui2.Parent, "App #2 ScreenGui.Parent == nil after Unload")
    assertEqual(#ctx.huiContainer:GetChildren(), 0, "Zero residual GUIs after Unload")
    assertEqual(ctx.scheduler:pendingCount(), 0, "All scheduled loops cleared after Unload")
    assertTrue(spark.Enabled, "LowGfx restored after Unload")
    assertEqual(ctx.hookState.currentNamecall, ctx.hookState.originalNamecall, "Sniffer __namecall restored after Unload")
    assertNil(ctx.genv.__SKIBI_DEFENSE_INSTANCE, "global instance slot cleared")

    -- Verify bootOpts.headless == true skips UI mounting
    ctx.genv.__SKIBI_DEFENSE_BOOT_OPTS = { silent = true, headless = true }
    local chunk3 = assert(loadfile("dist/skibi_defense.lua"))
    local app3 = chunk3()
    assertFalse(app3.UI:isMounted(), "headless = true skips GUI mount")
    assertEqual(#ctx.huiContainer:GetChildren(), 0, "No ScreenGui mounted in headless mode")
    app3:unload()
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
