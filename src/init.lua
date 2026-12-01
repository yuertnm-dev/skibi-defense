--- Skibi Defense Automation Suite - Entrypoint & Hot-Reload Bootstrapper.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Env = Import("core/env")
local Logger = Import("core/logger")
local EventBus = Import("core/event_bus")
local Config = Import("core/config")
local Constants = Import("game/constants")
local StateScanner = Import("game/state_scanner")
local ActionBridge = Import("game/action_bridge")
local SkillScheduler = Import("modules/skill_scheduler")
local UnitController = Import("modules/unit_controller")
local MacroEngine = Import("modules/macro_engine")
local MatchAutomation = Import("modules/match_automation")
local MainWindow = Import("ui/main_window")

local App = {}
App.__index = App

App.Name = "SkibiDefense"
App.Version = "1.0.0"

--- Known Skibi Defense PlaceIds imported from game/constants.
--- PlaceId 0 represents offline / Roblox Studio testing environments.
App.SupportedPlaceIds = Constants.SupportedPlaceIds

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

    -- Step 6: Initialize Game Layer (Constants, StateScanner, ActionBridge)
    local scanner = StateScanner.new({
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        constants = Constants,
    })

    local bridge = ActionBridge.new({
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        constants = Constants,
        scanner = scanner,
    })

    -- Step 7: Initialize Combat Intelligence Modules (SkillScheduler, UnitController)
    local skillScheduler = SkillScheduler.new({
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        constants = Constants,
        scanner = scanner,
        bridge = bridge,
    })

    local unitController = UnitController.new({
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        constants = Constants,
        scanner = scanner,
        bridge = bridge,
    })

    -- Step 8: Initialize Macro Engine & Match Automation Modules
    local macroEngine = MacroEngine.new({
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        constants = Constants,
        scanner = scanner,
        bridge = bridge,
        unitController = unitController,
    })

    local matchAutomation = MatchAutomation.new({
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        scanner = scanner,
        bridge = bridge,
        skillScheduler = skillScheduler,
        macroEngine = macroEngine,
        unitController = unitController,
    })

    local self = setmetatable({
        Name = App.Name,
        Version = App.Version,
        PlaceId = placeId,
        DevMode = devMode,
        StrictPlaceCheck = bootOpts.strictPlaceCheck == true,
        AutoScan = bootOpts.autoScan ~= false,
        Headless = bootOpts.headless == true,
        State = "initialized",
        Env = Env,
        Logger = logger,
        EventBus = eventBus,
        Config = config,
        Constants = Constants,
        Scanner = scanner,
        Bridge = bridge,
        SkillScheduler = skillScheduler,
        UnitController = unitController,
        MacroEngine = macroEngine,
        MatchAutomation = matchAutomation,
        UI = nil,
    }, App)

    -- Step 9: Initialize Native Adaptive UI Controller
    local ui = MainWindow.new({
        app = self,
        env = Env,
        logger = logger,
        eventBus = eventBus,
        config = config,
        scanner = scanner,
        bridge = bridge,
        skillScheduler = skillScheduler,
        unitController = unitController,
        macroEngine = macroEngine,
        matchAutomation = matchAutomation,
    })
    self.UI = ui

    eventBus:addCleanup(function()
        ui:destroy()
        matchAutomation:destroy()
        macroEngine:destroy()
        skillScheduler:destroy()
        unitController:destroy()
        bridge:destroy()
    end, "combat_macro_automation_ui_and_bridge_cleanup")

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

    if self.AutoScan and self.Scanner and self.EventBus then
        local interval = self.Config and self.Config:get("scanner.interval", 0.25) or 0.25
        self.EventBus:startLoop(interval, function()
            self.Scanner:scan()
        end, "state_scanner_loop")
    end

    if self.SkillScheduler then
        self.SkillScheduler:start()
    end
    if self.UnitController then
        self.UnitController:start()
    end
    if self.MacroEngine then
        self.MacroEngine:start()
    end
    if self.MatchAutomation then
        self.MatchAutomation:start()
    end
    if not self.Headless and self.UI then
        self.UI:mount()
    end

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

    if self.UI then
        pcall(function()
            self.UI:destroy()
        end)
    end

    if self.MatchAutomation then
        pcall(function()
            self.MatchAutomation:destroy()
        end)
    end

    if self.MacroEngine then
        pcall(function()
            self.MacroEngine:destroy()
        end)
    end

    if self.SkillScheduler then
        pcall(function()
            self.SkillScheduler:destroy()
        end)
    end

    if self.UnitController then
        pcall(function()
            self.UnitController:destroy()
        end)
    end

    if self.Bridge then
        pcall(function()
            self.Bridge:destroy()
        end)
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
