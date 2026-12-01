--- Skibi Defense game constants, catalogs, keybinds, and instance path candidates.
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Constants = {}

--------------------------------------------------------------------------------
-- Known Skibi Defense PlaceIds
--------------------------------------------------------------------------------

Constants.SupportedPlaceIds = {
    [14279693118] = "Skibi Defense Main / Lobby",
    [15444929588] = "Skibi Defense Lobby (Alt)",
    [15860930970] = "Skibi Defense Match",
}

--------------------------------------------------------------------------------
-- Native Keybinds & Target Priority Cycling
--------------------------------------------------------------------------------

Constants.Keybinds = {
    TowerSlots = {
        [1] = "One",
        [2] = "Two",
        [3] = "Three",
        [4] = "Four",
        [5] = "Five",
        [6] = "Six",
        [7] = "Seven",
        [8] = "Eight",
        [9] = "Nine",
        [10] = "Zero",
    },
    SlotChars = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" },
    Upgrade = "E",
    Sell = "X",
    CycleTarget = "Q",
    Rotate = "R",
    Pause = "Z",
    ExitControl = "Backspace",
    CancelSelection = "Escape",
    AbilitySlots = {
        [1] = "One",
        [2] = "Two",
        [3] = "Three",
        [4] = "Four",
        [5] = "Five",
    },
}

Constants.TargetPriorities = {
    "First",
    "Last",
    "Strongest",
    "Weakest",
    "Closest",
}

local PRIORITY_INDEX = {}
local PRIORITY_LOWER_MAP = {}
for i = 1, #Constants.TargetPriorities do
    local name = Constants.TargetPriorities[i]
    PRIORITY_INDEX[name] = i
    PRIORITY_LOWER_MAP[string.lower(name)] = name
end

--- Normalizes a target priority string (case-insensitive) to canonical casing.
--- @param priority string|nil
--- @return string|nil
function Constants.normalizeTargetPriority(priority)
    if type(priority) ~= "string" then
        return nil
    end
    local trimmed = priority:match("^%s*(.-)%s*$")
    if trimmed == "" then
        return nil
    end
    return PRIORITY_LOWER_MAP[string.lower(trimmed)]
end

--- Computes the exact number of Q key presses to cycle from current to target priority.
--- @param currentPriority string
--- @param targetPriority string
--- @return number|nil, string|nil
function Constants.getPriorityCycleSteps(currentPriority, targetPriority)
    local cur = Constants.normalizeTargetPriority(currentPriority)
    local tgt = Constants.normalizeTargetPriority(targetPriority)
    if not cur then
        return nil, "Invalid current target priority: " .. tostring(currentPriority)
    end
    if not tgt then
        return nil, "Invalid target priority: " .. tostring(targetPriority)
    end
    local count = #Constants.TargetPriorities
    local curIdx = PRIORITY_INDEX[cur]
    local tgtIdx = PRIORITY_INDEX[tgt]
    return (tgtIdx - curIdx) % count, nil
end

--------------------------------------------------------------------------------
-- Boss Catalog & Heuristic Rules
--------------------------------------------------------------------------------

Constants.BossConfig = {
    defaultBossHpThreshold = 50000000,
    flyingAltitudeThreshold = 12,
    bossKeywords = {
        "boss",
        "titan",
        "juggernaut",
        "g-toilet",
        "g-man",
        "gman",
        "familiar face",
        "jeffrey",
        "corrupted",
        "overlord",
        "emperor",
        "astro",
    },
}

Constants.BossCatalog = {
    ["Scientist Boss Toilet"] = {
        name = "Scientist Boss Toilet",
        isBoss = true,
        isFlying = true,
        offTrack = true,
        canStunTowers = true,
        hasHighShield = false,
        threat = 10,
        aliases = { "Scientist Boss", "Chief Scientist" },
    },
    ["A Familiar Face"] = {
        name = "A Familiar Face",
        isBoss = true,
        isFlying = false,
        offTrack = false,
        canStunTowers = true,
        ignoreStunResist = true,
        hasHighShield = true,
        threat = 10,
        aliases = { "Familiar Face" },
    },
    ["G-Toilet"] = {
        name = "G-Toilet",
        isBoss = true,
        isFlying = true,
        offTrack = false,
        canStunTowers = true,
        hasHighShield = true,
        threat = 9,
        aliases = { "G-Man", "GMan", "G-Toilet Boss" },
    },
    ["Astro Juggernaut"] = {
        name = "Astro Juggernaut",
        isBoss = true,
        isFlying = true,
        offTrack = false,
        canStunTowers = true,
        hasHighShield = true,
        threat = 10,
        aliases = { "CORRUPTED JUGGERNAUT", "Corrupted Juggernaut", "Juggernaut" },
    },
    ["Upgraded Controlled Speaker Titan"] = {
        name = "Upgraded Controlled Speaker Titan",
        isBoss = true,
        isFlying = false,
        offTrack = false,
        canStunTowers = true,
        hasHighShield = false,
        threat = 9,
        aliases = { "Controlled Speaker Titan", "Infected Speaker Titan" },
    },
    ["Jeffrey"] = {
        name = "Jeffrey",
        isBoss = true,
        isFlying = false,
        offTrack = false,
        canStunTowers = true,
        hasHighShield = false,
        threat = 9,
        aliases = {},
    },
    ["Corrupted"] = {
        name = "Corrupted",
        isBoss = true,
        isFlying = false,
        offTrack = false,
        canStunTowers = true,
        hasHighShield = true,
        threat = 8,
        aliases = { "Corrupted Boss" },
    },
}

--- Looks up a boss entry in BossCatalog by exact name, alias, or substring.
--- @param enemyName string|nil
--- @return table|nil
function Constants.matchBoss(enemyName)
    if type(enemyName) ~= "string" or enemyName == "" then
        return nil
    end
    local direct = Constants.BossCatalog[enemyName]
    if direct then
        return direct
    end
    local lowerName = string.lower(enemyName)
    for key, info in pairs(Constants.BossCatalog) do
        if string.lower(key) == lowerName then
            return info
        end
        if type(info.aliases) == "table" then
            for i = 1, #info.aliases do
                if string.lower(info.aliases[i]) == lowerName then
                    return info
                end
            end
        end
    end
    for key, info in pairs(Constants.BossCatalog) do
        if lowerName:find(string.lower(key), 1, true) then
            return info
        end
        if type(info.aliases) == "table" then
            for i = 1, #info.aliases do
                if lowerName:find(string.lower(info.aliases[i]), 1, true) then
                    return info
                end
            end
        end
    end
    return nil
end

--- Checks whether an enemy name matches any generic boss keyword.
--- @param enemyName string|nil
--- @return boolean
function Constants.hasBossKeyword(enemyName)
    if type(enemyName) ~= "string" or enemyName == "" then
        return false
    end
    local lowerName = string.lower(enemyName)
    local keywords = Constants.BossConfig.bossKeywords
    for i = 1, #keywords do
        if lowerName:find(keywords[i], 1, true) then
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- Unit & Controllable Unit Catalog
--------------------------------------------------------------------------------

Constants.UnitCatalog = {
    ["G-Toilet 5.0"] = {
        name = "G-Toilet 5.0",
        isControllable = true,
        role = "controllable",
        chainGroup = nil,
        aliases = { "G-Man 5.0", "GToilet 5.0" },
        skills = {
            Core = { slot = 1, range = 999, cooldown = 100, coneAngleDeg = 360, priority = 100, isUltimate = true },
            HeavyPunch = { slot = 2, range = 45, cooldown = 25, coneAngleDeg = 35, priority = 80 },
            Combo = { slot = 3, range = 35, cooldown = 10, coneAngleDeg = 15, priority = 60 },
            Laser = { slot = 4, range = 140, cooldown = 0.4, coneAngleDeg = 20, priority = 30 },
        },
    },
    ["Upgraded DJ Toilet Mech"] = {
        name = "Upgraded DJ Toilet Mech",
        isControllable = true,
        role = "controllable",
        chainGroup = nil,
        aliases = { "DJ Toilet Mech", "UDJTM" },
        skills = {
            SonicBlast = { slot = 1, range = 80, cooldown = 15, coneAngleDeg = 45, priority = 50 },
            BassDrop = { slot = 2, range = 100, cooldown = 35, coneAngleDeg = 360, priority = 80 },
        },
    },
    ["Upgraded Colossal TV Guy"] = {
        name = "Upgraded Colossal TV Guy",
        isControllable = true,
        role = "controllable",
        chainGroup = nil,
        aliases = { "Astro Upgraded Titan TV Man", "Upgraded Titan TV Man", "UTTVM" },
        skills = {
            RedScreen = { slot = 1, range = 110, cooldown = 30, coneAngleDeg = 60, priority = 75 },
            SwordSlash = { slot = 2, range = 45, cooldown = 12, coneAngleDeg = 40, priority = 60 },
            CoreBeam = { slot = 3, range = 180, cooldown = 45, coneAngleDeg = 20, priority = 90 },
        },
    },
    ["Upgraded Speaker Mech"] = {
        name = "Upgraded Speaker Mech",
        isControllable = true,
        role = "controllable",
        chainGroup = nil,
        aliases = { "Speaker Mech" },
        skills = {
            Soundwave = { slot = 1, range = 70, cooldown = 14, coneAngleDeg = 50, priority = 70 },
            Blaster = { slot = 2, range = 120, cooldown = 1.5, coneAngleDeg = 20, priority = 30 },
        },
    },
    ["Ultimate Clockman"] = {
        name = "Ultimate Clockman",
        isControllable = false,
        role = "control",
        chainGroup = "timestop",
        aliases = { "Upgraded Titan Clockman", "UTCM Clock" },
        skills = {
            TimeStop = { slot = 1, range = 999, cooldown = 90, coneAngleDeg = 360, duration = 10 },
        },
    },
    ["Clock Girl"] = {
        name = "Clock Girl",
        isControllable = false,
        role = "control",
        chainGroup = "slow",
        aliases = { "Clockwoman", "Clock Woman" },
        skills = {
            TimeSlow = { slot = 1, range = 999, cooldown = 45, coneAngleDeg = 360, duration = 8 },
        },
    },
    ["Dancing Camera"] = {
        name = "Dancing Camera",
        isControllable = false,
        role = "economy",
        chainGroup = nil,
        aliases = { "Dancing Cameraman" },
        skills = {},
    },
    ["Timer Clockman"] = {
        name = "Timer Clockman",
        isControllable = false,
        role = "economy",
        chainGroup = nil,
        aliases = { "Clock Farm" },
        skills = {},
    },
    ["DJ Woman"] = {
        name = "DJ Woman",
        isControllable = false,
        role = "support",
        chainGroup = nil,
        aliases = { "DJ Speakerwoman" },
        skills = {},
    },
    ["Secret Agent"] = {
        name = "Secret Agent",
        isControllable = false,
        role = "support",
        chainGroup = nil,
        aliases = {},
        skills = {},
    },
}

--- Looks up a unit entry in UnitCatalog by exact name, alias, or substring.
--- @param unitName string|nil
--- @return table|nil
function Constants.matchUnit(unitName)
    if type(unitName) ~= "string" or unitName == "" then
        return nil
    end
    local direct = Constants.UnitCatalog[unitName]
    if direct then
        return direct
    end
    local lowerName = string.lower(unitName)
    for key, info in pairs(Constants.UnitCatalog) do
        if string.lower(key) == lowerName then
            return info
        end
        if type(info.aliases) == "table" then
            for i = 1, #info.aliases do
                if string.lower(info.aliases[i]) == lowerName then
                    return info
                end
            end
        end
    end
    for key, info in pairs(Constants.UnitCatalog) do
        if lowerName:find(string.lower(key), 1, true) then
            return info
        end
        if type(info.aliases) == "table" then
            for i = 1, #info.aliases do
                if lowerName:find(string.lower(info.aliases[i]), 1, true) then
                    return info
                end
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- Instance Tree & Remote Candidate Paths
--------------------------------------------------------------------------------

Constants.Paths = {
    TowerContainers = { "Towers", "Units", "PlacedTowers", "FriendlyUnits" },
    EnemyContainers = { "Enemies", "Mobs", "Toilets", "NPCs" },
    MapContainers = { "Map", "CurrentMap", "Arena", "MapModel" },
    HudGuiNames = { "HUD", "MainHUD", "GameHUD", "MatchGui", "MainGui", "TopBar" },
    RemoteFolders = { "Remotes", "Events", "Functions", "Network", "GameRemotes" },
    RemoteCandidates = {
        placeTower = { "PlaceTower", "PlaceUnit", "SpawnTower", "DeployTower" },
        upgradeTower = { "UpgradeTower", "UpgradeUnit", "Upgrade" },
        sellTower = { "SellTower", "SellUnit", "Sell" },
        setTargetPriority = { "ChangeTarget", "SetTarget", "SetTargetPriority", "TargetMode" },
        useAbility = { "UseAbility", "ActivateAbility", "TriggerAbility", "CastSkill" },
        enterUnitControl = { "ControlUnit", "EnterControl", "StartControl", "PossessUnit" },
        exitUnitControl = { "ExitControl", "StopControl", "ReleaseControl", "UnpossessUnit" },
        driveControlledUnit = { "DriveUnit", "ControlAction", "ControlledSkill", "UnitInput" },
        deselectTower = { "DeselectTower", "ClearSelection", "UnselectUnit" },
        skipWave = { "SkipWave", "VoteSkip", "Skip" },
        setGameSpeed = { "SetSpeed", "ChangeSpeed", "ToggleSpeed", "GameSpeed" },
        voteMap = { "VoteMap", "SelectMap" },
        voteDifficulty = { "VoteDifficulty", "SelectDifficulty" },
        replayMatch = { "Replay", "ReplayMatch", "VoteReplay", "PlayAgain" },
        returnToLobby = { "ReturnToLobby", "BackToLobby", "TeleportLobby" },
    },
}

return Constants
