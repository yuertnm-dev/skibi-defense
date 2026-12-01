--- Adaptive PC + Mobile floating dark-card UI with 6 bound tabs & floating pill.
--- Pure native Roblox GUI (zero external UI library dependencies).
--- Strictly compatible with Lua 5.1 and Roblox Luau.

local Components = Import("ui/components")
local SkillScheduler = Import("modules/skill_scheduler")

local MainWindow = {}
MainWindow.__index = MainWindow

local Theme = Components.Theme
local udim2 = Components.udim2
local enumValue = Components.enum
local safeSet = Components.safeSet
local safeConnect = Components.safeConnect

local TAB_DEFS = {
    { id = "general", label = "总览" },
    { id = "unit", label = "可控单位" },
    { id = "skills", label = "技能调度" },
    { id = "macro", label = "宏与运营" },
    { id = "automation", label = "自动刷图" },
    { id = "profiles", label = "配置调试" },
}

local function trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return s:match("^%s*(.-)%s*$") or ""
end

local function formatCompactNumber(n)
    if type(n) ~= "number" then
        return "0"
    end
    local absN = math.abs(n)
    if absN >= 1e9 then
        return string.format("%.2fB", n / 1e9)
    elseif absN >= 1e6 then
        return string.format("%.2fM", n / 1e6)
    elseif absN >= 1e3 then
        return string.format("%.1fK", n / 1e3)
    end
    return tostring(math.floor(n + 0.5))
end

local function keyMatchesName(keyCode, targetName)
    if keyCode == nil or type(targetName) ~= "string" or targetName == "" then
        return false
    end
    local target = string.lower(targetName)
    local actual = string.lower(tostring(keyCode))
    if type(keyCode) == "table" or type(keyCode) == "userdata" then
        pcall(function()
            if keyCode.Name then
                actual = string.lower(tostring(keyCode.Name))
            end
        end)
    end
    return actual == target or actual == ("enum.keycode." .. target)
end

local function isKeyboardInput(inputType)
    if inputType == nil then
        return true
    end
    local name = string.lower(tostring(inputType))
    if type(inputType) == "table" or type(inputType) == "userdata" then
        pcall(function()
            if inputType.Name then
                name = string.lower(tostring(inputType.Name))
            end
        end)
    end
    return name == "keyboard" or name == "enum.userinputtype.keyboard"
end

function MainWindow.new(deps)
    deps = deps or {}
    local self = setmetatable({
        _app = deps.app,
        _env = deps.env,
        _logger = deps.logger,
        _eventBus = deps.eventBus,
        _config = deps.config,
        _scanner = deps.scanner,
        _bridge = deps.bridge,
        _skillScheduler = deps.skillScheduler,
        _unitController = deps.unitController,
        _macroEngine = deps.macroEngine,
        _matchAutomation = deps.matchAutomation,
        _mounted = false,
        _destroyed = false,
        _visible = true,
        _activeTab = "general",
        _connections = {},
        _eventSubs = {},
        _logUnsub = nil,
        _refreshLoop = nil,
        _screenGui = nil,
        _containerParent = nil,
        _windowFrame = nil,
        _pillFrame = nil,
        _pillLabel = nil,
        _tabButtons = {},
        _tabPages = {},
        _controls = {},
        _statusLabels = {},
        _logLines = {},
        _logContainer = nil,
        _snifferContainer = nil,
        _rulesContainer = nil,
        _towerPickIndex = 0,
        _selectedMacro = "",
        _selectedProfile = "default",
        _statusMessage = "",
    }, MainWindow)

    if self._config then
        self._visible = self._config:get("ui.visible", true) ~= false
        self._activeTab = self._config:get("ui.activeTab", "general") or "general"
        self._selectedProfile = self._config:getActiveProfile() or "default"
        self._selectedMacro = self._config:get("macro.activeMacro", "") or ""
    end

    return self
end

function MainWindow:_trackConnection(conn)
    if conn ~= nil then
        self._connections[#self._connections + 1] = conn
    end
    return conn
end

function MainWindow:_trackEvent(eventName, fn)
    if self._eventBus and type(self._eventBus.on) == "function" then
        local handle = self._eventBus:on(eventName, fn)
        if handle then
            self._eventSubs[#self._eventSubs + 1] = handle
        end
        return handle
    end
    return nil
end

function MainWindow:_cfgGet(path, defaultVal)
    if self._config then
        return self._config:get(path, defaultVal)
    end
    return defaultVal
end

function MainWindow:_cfgSet(path, value)
    if self._config then
        self._config:set(path, value)
    end
end

function MainWindow:_setStatus(msg)
    self._statusMessage = tostring(msg or "")
    if self._statusLabels.footerStatus then
        safeSet(self._statusLabels.footerStatus, "Text", self._statusMessage)
    end
end

function MainWindow:isMounted()
    return self._mounted == true
end

function MainWindow:isVisible()
    return self._visible == true
end

function MainWindow:getActiveTab()
    return self._activeTab
end

function MainWindow:getScreenGui()
    return self._screenGui
end

function MainWindow:getControl(key)
    return self._controls[key]
end

function MainWindow:setVisible(visible)
    local nextVisible = (visible == true)
    self._visible = nextVisible
    if self._windowFrame ~= nil then
        safeSet(self._windowFrame, "Visible", nextVisible)
    end
    if self._pillFrame ~= nil then
        safeSet(self._pillFrame, "Visible", not nextVisible)
    end
    if self._config then
        self._config:set("ui.visible", nextVisible, { silent = true })
    end
    return nextVisible
end

function MainWindow:toggleVisible()
    return self:setVisible(not self._visible)
end

function MainWindow:selectTab(tabId)
    local valid = false
    for i = 1, #TAB_DEFS do
        if TAB_DEFS[i].id == tabId then
            valid = true
            break
        end
    end
    if not valid then
        tabId = "general"
    end
    self._activeTab = tabId

    for id, page in pairs(self._tabPages) do
        safeSet(page, "Visible", id == tabId)
    end
    for id, btn in pairs(self._tabButtons) do
        if id == tabId then
            safeSet(btn, "BackgroundColor3", Theme.accent)
            safeSet(btn, "TextColor3", Theme.text)
        else
            safeSet(btn, "BackgroundColor3", Theme.cardAlt)
            safeSet(btn, "TextColor3", Theme.textMuted)
        end
    end

    if self._config then
        self._config:set("ui.activeTab", tabId, { silent = true })
    end
    self:refresh()
    return tabId
end

--------------------------------------------------------------------------------
-- Tab 1: Dashboard (总览)
--------------------------------------------------------------------------------

function MainWindow:_buildDashboardTab(page)
    local track = function(c) self:_trackConnection(c) end

    local bossCard = Components.createCard(page, "Boss 预警", {
        name = "BossAlertCard",
        order = 1,
        borderColor = Theme.warning,
    })
    local bossBanner = Components.create("TextLabel", {
        Name = "BossBanner",
        Size = udim2(1, 0, 0, 24),
        BackgroundTransparency = 1,
        Text = "当前无在场 Boss",
        TextColor3 = Theme.success,
        TextSize = 13,
        Font = enumValue("Font", "GothamBold"),
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, bossCard.body)
    self._statusLabels.bossBanner = bossBanner

    local statCard = Components.createCard(page, "实时战场状态", {
        name = "BattleStatusCard",
        order = 2,
    })
    self._statusLabels.wave = Components.createStatusRow(statCard.body, "波次 / 速度", "W0 | 1x", { order = 1 })
    self._statusLabels.cash = Components.createStatusRow(statCard.body, "金钱 / 积分", "$0 | 0 Cr", { order = 2 })
    self._statusLabels.baseHp = Components.createStatusRow(statCard.body, "基地血量", "100 / 100", { order = 3 })
    self._statusLabels.controlled = Components.createStatusRow(statCard.body, "受控机甲", "无", { order = 4 })
    self._statusLabels.macroSummary = Components.createStatusRow(statCard.body, "宏引擎", "idle (0/0)", { order = 5 })
    self._statusLabels.sessionStats = Components.createStatusRow(statCard.body, "挂机战报", "0 局 (0胜 / 0负)", { order = 6 })

    local quickCard = Components.createCard(page, "五大子系统快捷总开关", {
        name = "QuickTogglesCard",
        order = 3,
    })

    local function bindQuickToggle(key, label, cfgPath, order)
        local ctrl = Components.createToggle(quickCard.body, {
            name = "Quick_" .. key,
            label = label,
            value = self:_cfgGet(cfgPath, false),
            order = order,
            trackConnection = track,
            onChanged = function(val)
                self:_cfgSet(cfgPath, val)
                self:_syncControlsFromConfig()
            end,
        })
        self._controls["dash_" .. key] = ctrl
    end

    bindQuickToggle("unitControl", "可控单位 AI", "unitControl.enabled", 1)
    bindQuickToggle("skillScheduler", "精细技能调度", "skillScheduler.enabled", 2)
    bindQuickToggle("macro", "智能宏与运营", "macro.enabled", 3)
    bindQuickToggle("automation", "全自动刷图挂机", "automation.enabled", 4)
    bindQuickToggle("antiAfk", "Anti-AFK 防掉线", "general.antiAfk", 5)
end

--------------------------------------------------------------------------------
-- Tab 2: Unit AI (可控单位)
--------------------------------------------------------------------------------

function MainWindow:_buildUnitTab(page)
    local track = function(c) self:_trackConnection(c) end

    local card = Components.createCard(page, "可控单位自动战斗 AI", {
        name = "UnitAICard",
        order = 1,
    })

    self._controls.unit_enabled = Components.createToggle(card.body, {
        name = "UnitEnabledToggle",
        label = "启用可控单位 AI",
        value = self:_cfgGet("unitControl.enabled", false),
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("unitControl.enabled", val)
            self:_syncControlsFromConfig()
        end,
    })

    self._controls.unit_pilotMode = Components.createCycleSelect(card.body, {
        name = "PilotModeSelect",
        label = "接管模式 (pilotMode)",
        options = {
            { value = "boss_only", label = "仅 Boss 接管 (boss_only)" },
            { value = "auto", label = "全程自动 (auto)" },
            { value = "manual_assist", label = "手动辅助 (manual_assist)" },
        },
        value = self:_cfgGet("unitControl.pilotMode", "boss_only"),
        order = 2,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("unitControl.pilotMode", val)
        end,
    })

    self._controls.unit_targetMode = Components.createCycleSelect(card.body, {
        name = "TargetModeSelect",
        label = "索敌模式 (targetMode)",
        options = {
            { value = "boss_first", label = "Boss 优先 (boss_first)" },
            { value = "flying_first", label = "防空优先 (flying_first)" },
            { value = "cluster_aoe", label = "聚怪 AOE (cluster_aoe)" },
            { value = "strongest", label = "最高血量 (strongest)" },
            { value = "closest_to_base", label = "最靠近基地 (closest_to_base)" },
            { value = "nearest", label = "最近目标 (nearest)" },
        },
        value = self:_cfgGet("unitControl.targetMode", "boss_first"),
        order = 3,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("unitControl.targetMode", val)
        end,
    })

    self._controls.unit_movementMode = Components.createCycleSelect(card.body, {
        name = "MovementModeSelect",
        label = "走位模式 (movementMode)",
        options = {
            { value = "stationary", label = "原地架炮 (stationary)" },
            { value = "leash_chase", label = "锚点追击 (leash_chase)" },
            { value = "kite", label = "风筝拉扯 (kite)" },
        },
        value = self:_cfgGet("unitControl.movementMode", "stationary"),
        order = 4,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("unitControl.movementMode", val)
        end,
    })

    self._controls.unit_leashRadius = Components.createTextInput(card.body, {
        name = "LeashRadiusInput",
        label = "锚点半径 (leashRadius)",
        value = tostring(self:_cfgGet("unitControl.leashRadius", 80)),
        numeric = true,
        order = 5,
        trackConnection = track,
        onChanged = function(num)
            self:_cfgSet("unitControl.leashRadius", num)
        end,
    })

    self._controls.unit_aoeRadius = Components.createTextInput(card.body, {
        name = "AoeRadiusInput",
        label = "AOE 半径 (aoeRadius)",
        value = tostring(self:_cfgGet("unitControl.aoeRadius", 120)),
        numeric = true,
        order = 6,
        trackConnection = track,
        onChanged = function(num)
            self:_cfgSet("unitControl.aoeRadius", num)
        end,
    })

    self._controls.unit_saveUltForBoss = Components.createToggle(card.body, {
        name = "SaveUltToggle",
        label = "为 Boss 保留大招 (saveUltForBoss)",
        value = self:_cfgGet("unitControl.saveUltForBoss", true),
        order = 7,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("unitControl.saveUltForBoss", val)
        end,
    })

    local rescueCard = Components.createCard(page, "操控态防卡救援", {
        name = "UnitRescueCard",
        order = 2,
        borderColor = Theme.danger,
    })

    self._controls.unit_emergencyExit = Components.createButton(rescueCard.body, {
        name = "EmergencyExitBtn",
        text = "紧急退出当前操控（防卡选塔救援）",
        color = Theme.danger,
        order = 1,
        trackConnection = track,
        onClick = function()
            if self._bridge and type(self._bridge.exitUnitControl) == "function" then
                local ok, err = self._bridge:exitUnitControl(nil, { bypassThrottle = true })
                if ok then
                    self:_setStatus("已执行紧急退出操控")
                else
                    self:_setStatus("退出操控提示: " .. tostring(err))
                end
            end
        end,
    })
end

--------------------------------------------------------------------------------
-- Tab 3: Skills (技能调度)
--------------------------------------------------------------------------------

function MainWindow:importPresetTemplate(presetId)
    if not self._skillScheduler then
        return 0
    end
    local presets = SkillScheduler.getPresetTemplates()
    local added = 0
    for i = 1, #presets do
        local p = presets[i]
        if presetId == nil or p.id == presetId then
            self._skillScheduler:addRule(p)
            added = added + 1
        end
    end
    self:_refreshRulesList()
    self:_setStatus("已导入技能预设模板 (" .. tostring(added) .. " 条)")
    return added
end

function MainWindow:pickFieldTowerName()
    if not self._scanner or type(self._scanner.getMyTowers) ~= "function" then
        self:_setStatus("扫描器不可用")
        return nil
    end
    local towers = self._scanner:getMyTowers()
    local unique = {}
    local seen = {}
    for i = 1, #towers do
        local t = towers[i]
        if t and type(t.name) == "string" and t.name ~= "" and not seen[t.name] then
            seen[t.name] = true
            unique[#unique + 1] = t.name
        end
    end
    if #unique == 0 then
        self:_setStatus("场上暂无己方塔")
        return nil
    end
    self._towerPickIndex = (self._towerPickIndex % #unique) + 1
    local picked = unique[self._towerPickIndex]
    if self._controls.skill_unitName then
        self._controls.skill_unitName.setValue(picked, true)
    end
    self:_setStatus("已填入场上己方塔: " .. picked)
    return picked
end

function MainWindow:createRuleFromBuilder()
    if not self._skillScheduler then
        return nil, "SkillScheduler unavailable"
    end
    local unitName = trim(self._controls.skill_unitName and self._controls.skill_unitName.getValue() or "*")
    if unitName == "" then
        unitName = "*"
    end
    local rawAbility = trim(self._controls.skill_ability and self._controls.skill_ability.getValue() or "1")
    local ability = tonumber(rawAbility) or (rawAbility ~= "" and rawAbility or 1)
    local waves = trim(self._controls.skill_waves and self._controls.skill_waves.getValue() or "")
    local waveDelay = tonumber(self._controls.skill_waveDelay and self._controls.skill_waveDelay.getValue()) or 0
    local reqBoss = self._controls.skill_requireBoss and self._controls.skill_requireBoss.getValue() == true
    local reqInRange = self._controls.skill_requireInRange and self._controls.skill_requireInRange.getValue() == true
    local chainGroup = self._controls.skill_chainGroup and self._controls.skill_chainGroup.getValue() or "none"
    local chainDur = tonumber(self._controls.skill_chainCooldown and self._controls.skill_chainCooldown.getValue()) or 8

    local rule = {
        name = unitName .. " [" .. tostring(ability) .. "]",
        enabled = true,
        unitName = unitName,
        ability = ability,
        conditionLogic = "AND",
        requireBoss = reqBoss,
        requireEnemyInRange = reqInRange,
    }
    if waves ~= "" then
        rule.waves = waves
    end
    if waveDelay > 0 then
        rule.waveDelaySec = waveDelay
    end
    if chainGroup ~= "none" and chainGroup ~= "" then
        rule.chainGroup = chainGroup
        rule.chainStagger = true
        rule.chainDurationSec = chainDur
    end

    local created, err = self._skillScheduler:addRule(rule)
    if created then
        self:_refreshRulesList()
        self:_setStatus("已添加规则: " .. tostring(created.name))
    else
        self:_setStatus("添加规则失败: " .. tostring(err))
    end
    return created, err
end

function MainWindow:_refreshRulesList()
    if self._rulesContainer == nil or not self._skillScheduler then
        return
    end
    Components.clearChildren(self._rulesContainer)
    local track = function(c) self:_trackConnection(c) end
    local rules = self._skillScheduler:getRules()
    self._controls.skill_ruleRows = {}

    if #rules == 0 then
        Components.create("TextLabel", {
            Name = "EmptyRulesLabel",
            Size = udim2(1, 0, 0, 22),
            BackgroundTransparency = 1,
            Text = "暂无规则，可上方一键导入模板或新建。",
            TextColor3 = Theme.textMuted,
            TextSize = 12,
            Font = enumValue("Font", "Gotham"),
            TextXAlignment = enumValue("TextXAlignment", "Left"),
        }, self._rulesContainer)
        return
    end

    for i = 1, #rules do
        local r = rules[i]
        local row = Components.create("Frame", {
            Name = "RuleRow_" .. tostring(r.id),
            Size = udim2(1, 0, 0, 32),
            BackgroundColor3 = Theme.cardAlt,
            BorderSizePixel = 0,
            LayoutOrder = i,
        }, self._rulesContainer)
        Components.addCorner(row, 6)

        local summary = string.format("%s | %s [%s]", tostring(r.name or r.id), tostring(r.unitName or "*"), tostring(r.ability or 1))
        Components.create("TextLabel", {
            Name = "RuleInfo",
            Size = udim2(1, -112, 1, 0),
            Position = udim2(0, 8, 0, 0),
            BackgroundTransparency = 1,
            Text = summary,
            TextColor3 = Theme.text,
            TextSize = 11,
            Font = enumValue("Font", "Gotham"),
            TextXAlignment = enumValue("TextXAlignment", "Left"),
        }, row)

        local toggleBtn = Components.createButton(row, {
            name = "ToggleRule_" .. tostring(r.id),
            size = udim2(0, 46, 0, 24),
            text = r.enabled and "ON" or "OFF",
            textSize = 11,
            color = r.enabled and Theme.success or Theme.toggleOff,
            trackConnection = track,
            onClick = function()
                self._skillScheduler:setRuleEnabled(r.id, not r.enabled)
                self:_refreshRulesList()
            end,
        })
        safeSet(toggleBtn.button, "Position", udim2(1, -100, 0.5, -12))

        local delBtn = Components.createButton(row, {
            name = "DeleteRule_" .. tostring(r.id),
            size = udim2(0, 44, 0, 24),
            text = "删除",
            textSize = 11,
            color = Theme.danger,
            trackConnection = track,
            onClick = function()
                self._skillScheduler:removeRule(r.id)
                self:_refreshRulesList()
            end,
        })
        safeSet(delBtn.button, "Position", udim2(1, -48, 0.5, -12))

        self._controls.skill_ruleRows[r.id] = {
            toggle = toggleBtn,
            delete = delBtn,
        }
    end
end

function MainWindow:_buildSkillsTab(page)
    local track = function(c) self:_trackConnection(c) end

    local masterCard = Components.createCard(page, "技能调度引擎与预设模板", {
        name = "SkillMasterCard",
        order = 1,
    })

    self._controls.skill_enabled = Components.createToggle(masterCard.body, {
        name = "SkillEnabledToggle",
        label = "启用技能调度引擎",
        value = self:_cfgGet("skillScheduler.enabled", false),
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("skillScheduler.enabled", val)
            self:_syncControlsFromConfig()
        end,
    })

    local presetDefs = {
        { id = "preset_boss_in_range_burst", text = "导入: Boss 进射程爆发" },
        { id = "preset_clockman_timestop_chain", text = "导入: 时停链错峰接力" },
        { id = "preset_high_pressure_waves", text = "导入: 高压波延迟开大" },
        { id = "preset_emergency_base_control", text = "导入: 基地残血保命控制" },
    }
    self._controls.skill_presets = {}
    for i = 1, #presetDefs do
        local def = presetDefs[i]
        self._controls.skill_presets[def.id] = Components.createButton(masterCard.body, {
            name = "Preset_" .. def.id,
            text = def.text,
            color = Theme.accentDim,
            height = 26,
            order = i + 1,
            trackConnection = track,
            onClick = function()
                self:importPresetTemplate(def.id)
            end,
        })
    end

    self._controls.skill_importAllPresets = Components.createButton(masterCard.body, {
        name = "ImportAllPresetsBtn",
        text = "一键导入全部 4 套预设模板",
        color = Theme.accent,
        height = 28,
        order = 10,
        trackConnection = track,
        onClick = function()
            self:importPresetTemplate(nil)
        end,
    })

    local builderCard = Components.createCard(page, "可视化新建技能规则", {
        name = "SkillBuilderCard",
        order = 2,
    })

    self._controls.skill_unitName = Components.createTextInput(builderCard.body, {
        name = "RuleUnitNameInput",
        label = "单位名称",
        value = "*",
        placeholder = "如 Ultimate Clockman 或 *",
        order = 1,
        trackConnection = track,
    })

    self._controls.skill_pickTower = Components.createButton(builderCard.body, {
        name = "PickFieldTowerBtn",
        text = "从场上己方塔选择（循环填入）",
        color = Theme.cardAlt,
        height = 26,
        order = 2,
        trackConnection = track,
        onClick = function()
            self:pickFieldTowerName()
        end,
    })

    self._controls.skill_ability = Components.createTextInput(builderCard.body, {
        name = "RuleAbilityInput",
        label = "技能槽位/名称",
        value = "1",
        placeholder = "如 1 或 TimeStop",
        order = 3,
        trackConnection = track,
    })

    self._controls.skill_waves = Components.createTextInput(builderCard.body, {
        name = "RuleWavesInput",
        label = "波次表达式",
        value = "",
        placeholder = "如 15, 20, 25-30",
        order = 4,
        trackConnection = track,
    })

    self._controls.skill_waveDelay = Components.createTextInput(builderCard.body, {
        name = "RuleWaveDelayInput",
        label = "波内延迟(秒)",
        value = "0",
        numeric = true,
        order = 5,
        trackConnection = track,
    })

    self._controls.skill_requireBoss = Components.createToggle(builderCard.body, {
        name = "RuleRequireBossToggle",
        label = "仅在 Boss 在场触发",
        value = false,
        order = 6,
        trackConnection = track,
    })

    self._controls.skill_requireInRange = Components.createToggle(builderCard.body, {
        name = "RuleRequireInRangeToggle",
        label = "需敌人进入射程",
        value = false,
        order = 7,
        trackConnection = track,
    })

    self._controls.skill_chainGroup = Components.createCycleSelect(builderCard.body, {
        name = "RuleChainGroupSelect",
        label = "控制链分组",
        options = {
            { value = "none", label = "无 (none)" },
            { value = "timestop", label = "时停链 (timestop)" },
            { value = "slow", label = "减速链 (slow)" },
        },
        value = "none",
        order = 8,
        trackConnection = track,
    })

    self._controls.skill_chainCooldown = Components.createTextInput(builderCard.body, {
        name = "RuleChainCooldownInput",
        label = "链冷却/持续(秒)",
        value = "8",
        numeric = true,
        order = 9,
        trackConnection = track,
    })

    self._controls.skill_addRule = Components.createButton(builderCard.body, {
        name = "AddSkillRuleBtn",
        text = "+ 添加技能规则",
        color = Theme.success,
        order = 10,
        trackConnection = track,
        onClick = function()
            self:createRuleFromBuilder()
        end,
    })

    local listCard = Components.createCard(page, "已配置规则列表", {
        name = "SkillRulesListCard",
        order = 3,
    })
    self._rulesContainer = listCard.body
    self:_refreshRulesList()
end

--------------------------------------------------------------------------------
-- Tab 4: Macro & Economy (宏与运营)
--------------------------------------------------------------------------------

function MainWindow:_refreshMacroList()
    if not self._macroEngine or not self._controls.macro_select then
        return
    end
    local names = self._macroEngine:listMacros()
    local opts = {}
    for i = 1, #names do
        opts[#opts + 1] = { value = names[i], label = names[i] }
    end
    if #opts == 0 then
        opts[1] = { value = "", label = "(暂无已保存宏)" }
    end
    local current = self._selectedMacro
    if current == "" and #names > 0 then
        current = names[1]
        self._selectedMacro = current
    end
    self._controls.macro_select.setOptions(opts, current)
end

function MainWindow:_buildMacroTab(page)
    local track = function(c) self:_trackConnection(c) end

    local recCard = Components.createCard(page, "塔防宏录制与回放", {
        name = "MacroControlCard",
        order = 1,
    })

    self._controls.macro_enabled = Components.createToggle(recCard.body, {
        name = "MacroEnabledToggle",
        label = "启用宏引擎",
        value = self:_cfgGet("macro.enabled", false),
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("macro.enabled", val)
            self:_syncControlsFromConfig()
        end,
    })

    self._controls.macro_nameInput = Components.createTextInput(recCard.body, {
        name = "MacroNameInput",
        label = "宏名称",
        value = self._selectedMacro ~= "" and self._selectedMacro or "farm_macro",
        placeholder = "输入宏名称",
        order = 2,
        trackConnection = track,
    })

    self._controls.macro_recordToggle = Components.createButton(recCard.body, {
        name = "MacroRecordToggleBtn",
        text = "开始录制",
        color = Theme.warning,
        order = 3,
        trackConnection = track,
        onClick = function()
            if not self._macroEngine then
                return
            end
            if self._macroEngine:isRecording() then
                local data, err = self._macroEngine:stopRecording(true)
                if data then
                    self._selectedMacro = data.name or self._selectedMacro
                    self:_cfgSet("macro.activeMacro", self._selectedMacro)
                    self:_refreshMacroList()
                    self:_setStatus("宏录制已保存: " .. tostring(self._selectedMacro))
                else
                    self:_setStatus("停止录制失败: " .. tostring(err))
                end
            else
                local name = trim(self._controls.macro_nameInput.getValue() or "")
                if name == "" then
                    name = "macro_1"
                end
                local ok, err = self._macroEngine:startRecording(name)
                if ok then
                    self._selectedMacro = name
                    self:_setStatus("开始录制宏: " .. name)
                else
                    self:_setStatus("开始录制失败: " .. tostring(err))
                end
            end
            self:refresh()
        end,
    })

    self._controls.macro_select = Components.createCycleSelect(recCard.body, {
        name = "MacroSelect",
        label = "已有宏列表",
        options = { { value = "", label = "(暂无已保存宏)" } },
        value = self._selectedMacro,
        order = 4,
        trackConnection = track,
        onChanged = function(val)
            self._selectedMacro = tostring(val or "")
            self:_cfgSet("macro.activeMacro", self._selectedMacro)
        end,
    })

    self._controls.macro_playBtn = Components.createButton(recCard.body, {
        name = "MacroPlayBtn",
        text = "开始回放",
        color = Theme.success,
        order = 5,
        trackConnection = track,
        onClick = function()
            if not self._macroEngine then
                return
            end
            local name = self._selectedMacro
            if name == "" then
                name = trim(self._controls.macro_nameInput.getValue() or "")
            end
            local ok, err = self._macroEngine:startPlayback(name)
            self:_setStatus(ok and ("回放中: " .. tostring(name)) or ("回放失败: " .. tostring(err)))
            self:refresh()
        end,
    })

    self._controls.macro_pauseBtn = Components.createButton(recCard.body, {
        name = "MacroPauseBtn",
        text = "暂停 / 恢复回放",
        color = Theme.accentDim,
        order = 6,
        trackConnection = track,
        onClick = function()
            if not self._macroEngine then
                return
            end
            local st = self._macroEngine:getStatus()
            if st.state == "paused" then
                self._macroEngine:resumePlayback()
                self:_setStatus("已恢复宏回放")
            elseif st.state == "playing" then
                self._macroEngine:pausePlayback()
                self:_setStatus("已暂停宏回放")
            end
            self:refresh()
        end,
    })

    self._controls.macro_stopBtn = Components.createButton(recCard.body, {
        name = "MacroStopBtn",
        text = "停止回放",
        color = Theme.danger,
        order = 7,
        trackConnection = track,
        onClick = function()
            if self._macroEngine then
                self._macroEngine:stopPlayback()
                self:_setStatus("已停止宏回放")
                self:refresh()
            end
        end,
    })

    self._controls.macro_loop = Components.createToggle(recCard.body, {
        name = "MacroLoopToggle",
        label = "跨局循环回放 (loopMacro)",
        value = self:_cfgGet("macro.loopMacro", true),
        order = 8,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("macro.loopMacro", val)
        end,
    })

    self._controls.macro_speed = Components.createTextInput(recCard.body, {
        name = "MacroSpeedInput",
        label = "回放倍率 (playbackSpeed)",
        value = tostring(self:_cfgGet("macro.playbackSpeed", 1.0)),
        numeric = true,
        order = 9,
        trackConnection = track,
        onChanged = function(num)
            if num > 0 then
                self:_cfgSet("macro.playbackSpeed", num)
            end
        end,
    })

    self._statusLabels.macroDetail = Components.createStatusRow(recCard.body, "回放进度", "idle (0/0)", { order = 10 })

    self._controls.macro_exportBtn = Components.createButton(recCard.body, {
        name = "MacroExportJsonBtn",
        text = "复制宏 JSON 到剪贴板",
        color = Theme.accent,
        order = 11,
        trackConnection = track,
        onClick = function()
            if not self._macroEngine then
                return
            end
            local name = self._selectedMacro
            if name == "" then
                name = trim(self._controls.macro_nameInput.getValue() or "")
            end
            local jsonStr, err = self._macroEngine:exportMacroJSON(name)
            if not jsonStr then
                self:_setStatus("导出失败: " .. tostring(err))
                return
            end
            if self._env and type(self._env.SetClipboard) == "function" then
                local okClip, clipErr = self._env.SetClipboard(jsonStr)
                if okClip then
                    self:_setStatus("已复制宏 JSON 到剪贴板 (" .. name .. ")")
                else
                    self:_setStatus("剪贴板不可用: " .. tostring(clipErr))
                end
            end
        end,
    })

    self._controls.macro_importInput = Components.createTextInput(recCard.body, {
        name = "MacroImportJsonInput",
        label = "导入 JSON",
        value = "",
        placeholder = "粘贴宏 JSON 字符串",
        order = 12,
        trackConnection = track,
    })

    self._controls.macro_importBtn = Components.createButton(recCard.body, {
        name = "MacroImportJsonBtn",
        text = "从 JSON 文本导入宏",
        color = Theme.cardAlt,
        order = 13,
        trackConnection = track,
        onClick = function()
            if not self._macroEngine then
                return
            end
            local name = trim(self._controls.macro_nameInput.getValue() or "")
            if name == "" then
                name = "imported_macro"
            end
            local raw = self._controls.macro_importInput.getValue() or ""
            local ok, res = self._macroEngine:importMacroJSON(name, raw)
            if ok then
                self._selectedMacro = name
                self:_refreshMacroList()
                self:_setStatus("导入宏成功: " .. name)
            else
                self:_setStatus("导入宏失败: " .. tostring(res))
            end
        end,
    })

    local ecoCard = Components.createCard(page, "智能经济运营", {
        name = "MacroEcoCard",
        order = 2,
    })

    self._controls.eco_autoUpgrade = Components.createToggle(ecoCard.body, {
        name = "EcoAutoUpgradeToggle",
        label = "无宏自动升级 (autoUpgrade)",
        value = self:_cfgGet("macro.autoUpgrade", false),
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("macro.autoUpgrade", val)
        end,
    })

    self._controls.eco_prioritizeEconomy = Components.createToggle(ecoCard.body, {
        name = "EcoPrioritizeToggle",
        label = "农场塔优先 (prioritizeEconomy)",
        value = self:_cfgGet("macro.prioritizeEconomy", true),
        order = 2,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("macro.prioritizeEconomy", val)
        end,
    })

    self._controls.eco_lockDjBtn = Components.createButton(ecoCard.body, {
        name = "LockDJWomanBtn",
        text = "一键锁级: DJ Woman = Lv.1",
        color = Theme.accentDim,
        order = 3,
        trackConnection = track,
        onClick = function()
            local caps = self:_cfgGet("macro.unitLevelCaps", {}) or {}
            caps["DJ Woman"] = 1
            self:_cfgSet("macro.unitLevelCaps", caps)
            self:_setStatus("已设置单位等级锁: DJ Woman = Lv.1")
        end,
    })

    self._controls.eco_unlockWave = Components.createTextInput(ecoCard.body, {
        name = "EcoUnlockWaveInput",
        label = "解锁锁级波次 (unlockCapsAtWave)",
        value = tostring(self:_cfgGet("macro.unlockCapsAtWave", 0)),
        numeric = true,
        order = 4,
        trackConnection = track,
        onChanged = function(num)
            self:_cfgSet("macro.unlockCapsAtWave", math.max(0, math.floor(num)))
        end,
    })

    self._controls.eco_sellWave = Components.createTextInput(ecoCard.body, {
        name = "EcoSellWaveInput",
        label = "尾波卖钱塔 (autoSellEconomyWave)",
        value = tostring(self:_cfgGet("macro.autoSellEconomyWave", 0)),
        numeric = true,
        order = 5,
        trackConnection = track,
        onChanged = function(num)
            self:_cfgSet("macro.autoSellEconomyWave", math.max(0, math.floor(num)))
        end,
    })

    self:_refreshMacroList()
end

--------------------------------------------------------------------------------
-- Tab 5: Auto-Farm (自动刷图)
--------------------------------------------------------------------------------

function MainWindow:_buildAutomationTab(page)
    local track = function(c) self:_trackConnection(c) end

    local card = Components.createCard(page, "全自动刷图与挂机保护", {
        name = "AutoFarmCard",
        order = 1,
    })

    self._controls.auto_enabled = Components.createToggle(card.body, {
        name = "AutoEnabledToggle",
        label = "启用自动刷图挂机",
        value = self:_cfgGet("automation.enabled", false),
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.enabled", val)
            self:_syncControlsFromConfig()
        end,
    })

    self._controls.auto_targetMap = Components.createTextInput(card.body, {
        name = "TargetMapInput",
        label = "目标地图 (targetMap)",
        value = tostring(self:_cfgGet("automation.targetMap", "")),
        placeholder = "留空则不投票",
        order = 2,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.targetMap", val)
        end,
    })

    self._controls.auto_targetDifficulty = Components.createCycleSelect(card.body, {
        name = "TargetDifficultySelect",
        label = "目标难度 (targetDifficulty)",
        options = { "Easy", "Normal", "Hard", "Insane", "Nightmare", "Endless" },
        value = self:_cfgGet("automation.targetDifficulty", "Normal"),
        order = 3,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.targetDifficulty", val)
        end,
    })

    self._controls.auto_skipWave = Components.createToggle(card.body, {
        name = "AutoSkipToggle",
        label = "自动跳波 (autoSkipWave)",
        value = self:_cfgGet("automation.autoSkipWave", false),
        order = 4,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.autoSkipWave", val)
        end,
    })

    self._controls.auto_stopSkipOnBoss = Components.createToggle(card.body, {
        name = "StopSkipOnBossToggle",
        label = "Boss 波自动停跳 (stopSkipOnBoss)",
        value = self:_cfgGet("automation.stopSkipOnBoss", true),
        order = 5,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.stopSkipOnBoss", val)
        end,
    })

    self._controls.auto_noSkipWaves = Components.createTextInput(card.body, {
        name = "NoSkipWavesInput",
        label = "禁跳波次 (noSkipWaves)",
        value = tostring(self:_cfgGet("automation.noSkipWaves", "")),
        placeholder = "如 15, 25-30",
        order = 6,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.noSkipWaves", val)
        end,
    })

    self._controls.auto_targetSpeed = Components.createCycleSelect(card.body, {
        name = "TargetSpeedSelect",
        label = "目标倍速 (targetSpeed)",
        options = {
            { value = 0, label = "Off" },
            { value = 1, label = "1x" },
            { value = 2, label = "2x" },
            { value = 3, label = "3x" },
        },
        value = self:_cfgGet("automation.targetSpeed", 0),
        order = 7,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.targetSpeed", val)
        end,
    })

    self._controls.auto_replay = Components.createToggle(card.body, {
        name = "AutoReplayToggle",
        label = "结算自动重开 (autoReplay)",
        value = self:_cfgGet("automation.autoReplay", false),
        order = 8,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.autoReplay", val)
        end,
    })

    self._controls.auto_returnLobby = Components.createToggle(card.body, {
        name = "AutoReturnLobbyToggle",
        label = "结算返回大厅 (autoReturnLobby)",
        value = self:_cfgGet("automation.autoReturnLobby", false),
        order = 9,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.autoReturnLobby", val)
        end,
    })

    self._controls.auto_antiAfk = Components.createToggle(card.body, {
        name = "AutoAntiAfkToggle",
        label = "防掉线挂机 (general.antiAfk)",
        value = self:_cfgGet("general.antiAfk", true),
        order = 10,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("general.antiAfk", val)
            self:_syncControlsFromConfig()
        end,
    })

    self._controls.auto_lowGfx = Components.createToggle(card.body, {
        name = "LowGfxToggle",
        label = "低画质特效压制 (lowGfx)",
        value = self:_cfgGet("automation.lowGfx", false),
        order = 11,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.lowGfx", val)
            if self._matchAutomation and type(self._matchAutomation.setLowGfx) == "function" then
                self._matchAutomation:setLowGfx(val)
            end
        end,
    })

    self._controls.auto_webhookUrl = Components.createTextInput(card.body, {
        name = "WebhookUrlInput",
        label = "Webhook URL",
        value = tostring(self:_cfgGet("automation.webhookUrl", "")),
        placeholder = "https://discord.com/api/webhooks/...",
        order = 12,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("automation.webhookUrl", val)
        end,
    })
end

--------------------------------------------------------------------------------
-- Tab 6: Profiles & Debug (配置与调试)
--------------------------------------------------------------------------------

function MainWindow:_refreshProfileList()
    if not self._config or not self._controls.profile_select then
        return
    end
    local profiles = self._config:listProfiles()
    local active = self._config:getActiveProfile() or "default"
    local hasActive = false
    for i = 1, #profiles do
        if profiles[i] == active then
            hasActive = true
            break
        end
    end
    if not hasActive then
        profiles[#profiles + 1] = active
        table.sort(profiles)
    end
    local opts = {}
    for i = 1, #profiles do
        opts[#opts + 1] = { value = profiles[i], label = profiles[i] }
    end
    self._selectedProfile = active
    self._controls.profile_select.setOptions(opts, active)
end

function MainWindow:refreshSnifferPanel()
    if self._snifferContainer == nil or not self._bridge then
        return 0
    end
    Components.clearChildren(self._snifferContainer)
    local track = function(c) self:_trackConnection(c) end
    local logs = self._bridge:getSnifferLogs()
    self._controls.sniffer_rows = {}

    if #logs == 0 then
        Components.create("TextLabel", {
            Name = "EmptySnifferLabel",
            Size = udim2(1, 0, 0, 20),
            BackgroundTransparency = 1,
            Text = "暂无抓包记录（开启后点击刷新）",
            TextColor3 = Theme.textMuted,
            TextSize = 11,
            Font = enumValue("Font", "Gotham"),
            TextXAlignment = enumValue("TextXAlignment", "Left"),
        }, self._snifferContainer)
        return 0
    end

    local startIdx = math.max(1, #logs - 14)
    local order = 1
    for i = #logs, startIdx, -1 do
        local entry = logs[i]
        local argsText = ""
        if type(entry.args) == "table" and #entry.args > 0 then
            local parts = {}
            for j = 1, #entry.args do
                parts[#parts + 1] = tostring(entry.args[j])
            end
            argsText = " (" .. table.concat(parts, ", ") .. ")"
        end
        local line = string.format("[%s] %s%s", tostring(entry.method or "Fire"), tostring(entry.path or entry.name), argsText)
        local btn = Components.createButton(self._snifferContainer, {
            name = "SnifferItem_" .. tostring(order),
            text = line,
            color = Theme.cardAlt,
            height = 24,
            textSize = 11,
            order = order,
            trackConnection = track,
            onClick = function()
                if self._env and type(self._env.SetClipboard) == "function" then
                    local ok, err = self._env.SetClipboard(tostring(entry.path or entry.name))
                    self:_setStatus(ok and ("已复制路径: " .. tostring(entry.path)) or ("复制失败: " .. tostring(err)))
                end
            end,
        })
        self._controls.sniffer_rows[order] = btn
        order = order + 1
    end
    return #logs
end

function MainWindow:_renderLogs()
    if self._logContainer == nil then
        return
    end
    Components.clearChildren(self._logContainer)
    local total = #self._logLines
    local startIdx = math.max(1, total - 19)
    local order = 1
    for i = startIdx, total do
        local item = self._logLines[i]
        local color = Theme.textMuted
        if item.level == "ERROR" then
            color = Theme.danger
        elseif item.level == "WARN" then
            color = Theme.warning
        elseif item.level == "INFO" then
            color = Theme.text
        end
        Components.create("TextLabel", {
            Name = "LogLine_" .. tostring(order),
            Size = udim2(1, 0, 0, 18),
            BackgroundTransparency = 1,
            Text = item.text,
            TextColor3 = color,
            TextSize = 11,
            Font = enumValue("Font", "Code"),
            TextXAlignment = enumValue("TextXAlignment", "Left"),
            LayoutOrder = order,
        }, self._logContainer)
        order = order + 1
    end
end

function MainWindow:_buildProfilesTab(page)
    local track = function(c) self:_trackConnection(c) end

    local profCard = Components.createCard(page, "Profile 配置存档管理", {
        name = "ProfileCard",
        order = 1,
    })

    self._controls.profile_select = Components.createCycleSelect(profCard.body, {
        name = "ProfileSelect",
        label = "切换配置方案",
        options = { { value = "default", label = "default" } },
        value = self._selectedProfile,
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            if self._config and type(val) == "string" and val ~= "" then
                self._config:loadProfile(val)
                self._selectedProfile = val
                self:_syncControlsFromConfig()
                self:_refreshRulesList()
                self:_setStatus("已切换配置方案: " .. val)
            end
        end,
    })

    self._controls.profile_newName = Components.createTextInput(profCard.body, {
        name = "NewProfileNameInput",
        label = "新方案名称",
        value = "",
        placeholder = "如 endless_farm",
        order = 2,
        trackConnection = track,
    })

    self._controls.profile_saveAsBtn = Components.createButton(profCard.body, {
        name = "SaveAsProfileBtn",
        text = "保存为新方案 / 覆写",
        color = Theme.accent,
        order = 3,
        trackConnection = track,
        onClick = function()
            if not self._config then
                return
            end
            local name = trim(self._controls.profile_newName.getValue() or "")
            if name == "" then
                name = self._config:getActiveProfile()
            end
            local ok, err = self._config:saveProfile(name)
            if ok then
                self:_refreshProfileList()
                self:_setStatus("已保存方案: " .. tostring(name))
            else
                self:_setStatus("保存方案失败: " .. tostring(err))
            end
        end,
    })

    self._controls.profile_saveCurrentBtn = Components.createButton(profCard.body, {
        name = "SaveCurrentProfileBtn",
        text = "保存当前方案",
        color = Theme.success,
        order = 4,
        trackConnection = track,
        onClick = function()
            if self._config then
                local ok, err = self._config:saveProfile()
                self:_setStatus(ok and "已保存当前方案" or ("保存失败: " .. tostring(err)))
            end
        end,
    })

    self._controls.profile_deleteBtn = Components.createButton(profCard.body, {
        name = "DeleteProfileBtn",
        text = "删除当前自定义方案",
        color = Theme.danger,
        order = 5,
        trackConnection = track,
        onClick = function()
            if not self._config then
                return
            end
            local active = self._config:getActiveProfile()
            local ok, err = self._config:deleteProfile(active)
            if ok then
                self:_refreshProfileList()
                self:_syncControlsFromConfig()
                self:_setStatus("已删除方案: " .. tostring(active))
            else
                self:_setStatus("删除失败: " .. tostring(err))
            end
        end,
    })

    local sniffCard = Components.createCard(page, "Remote Sniffer 抓包调试器", {
        name = "SnifferCard",
        order = 2,
    })

    self._controls.sniffer_toggleBtn = Components.createButton(sniffCard.body, {
        name = "SnifferToggleBtn",
        text = "开启 Remote Sniffer",
        color = Theme.warning,
        order = 1,
        trackConnection = track,
        onClick = function()
            if not self._bridge then
                return
            end
            if self._bridge:isSnifferActive() then
                self._bridge:stopSniffer()
                self._controls.sniffer_toggleBtn.setText("开启 Remote Sniffer")
                self:_setStatus("已停止 Remote Sniffer")
            else
                local ok, res = self._bridge:startSniffer(100)
                if ok then
                    self._controls.sniffer_toggleBtn.setText("停止 Remote Sniffer")
                    self:_setStatus("Remote Sniffer 运行中")
                else
                    self:_setStatus("开启 Sniffer 失败: " .. tostring(res))
                end
            end
        end,
    })

    self._controls.sniffer_refreshBtn = Components.createButton(sniffCard.body, {
        name = "SnifferRefreshBtn",
        text = "刷新抓包记录（点击条目复制路径）",
        color = Theme.accentDim,
        order = 2,
        trackConnection = track,
        onClick = function()
            local cnt = self:refreshSnifferPanel()
            self:_setStatus("已刷新抓包记录 (" .. tostring(cnt) .. " 条)")
        end,
    })

    self._controls.sniffer_clearBtn = Components.createButton(sniffCard.body, {
        name = "SnifferClearBtn",
        text = "清空抓包记录",
        color = Theme.cardAlt,
        order = 3,
        trackConnection = track,
        onClick = function()
            if self._bridge then
                self._bridge:clearSnifferLogs()
                self:refreshSnifferPanel()
                self:_setStatus("已清空抓包记录")
            end
        end,
    })

    local sniffList = Components.create("Frame", {
        Name = "SnifferList",
        Size = udim2(1, 0, 0, 0),
        AutomaticSize = enumValue("AutomaticSize", "Y"),
        BackgroundTransparency = 1,
        LayoutOrder = 4,
    }, sniffCard.body)
    Components.addListLayout(sniffList, 4, "Vertical")
    self._snifferContainer = sniffList

    local logCard = Components.createCard(page, "实时运行日志与安全卸载", {
        name = "LogAndUnloadCard",
        order = 3,
    })

    self._controls.log_levelSelect = Components.createCycleSelect(logCard.body, {
        name = "LogLevelSelect",
        label = "日志级别 (general.logLevel)",
        options = { "DEBUG", "INFO", "WARN", "ERROR" },
        value = self:_cfgGet("general.logLevel", "INFO"),
        order = 1,
        trackConnection = track,
        onChanged = function(val)
            self:_cfgSet("general.logLevel", val)
            if self._logger then
                self._logger:setLevel(val)
            end
        end,
    })

    local logFrame = Components.create("Frame", {
        Name = "LogList",
        Size = udim2(1, 0, 0, 110),
        BackgroundColor3 = Theme.inputBg,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = 2,
    }, logCard.body)
    Components.addCorner(logFrame, 6)
    Components.addPadding(logFrame, 4, 6, 4, 6)
    Components.addListLayout(logFrame, 2, "Vertical")
    self._logContainer = logFrame

    self._controls.unloadBtn = Components.createButton(logCard.body, {
        name = "UnloadScriptBtn",
        text = "完全卸载脚本（Unload）",
        color = Theme.danger,
        height = 34,
        order = 3,
        trackConnection = track,
        onClick = function()
            if self._app and type(self._app.unload) == "function" then
                self._app:unload()
            else
                self:destroy()
            end
        end,
    })

    self:_refreshProfileList()
    self:refreshSnifferPanel()
end

--------------------------------------------------------------------------------
-- Config Sync & Live Refresh
--------------------------------------------------------------------------------

function MainWindow:_syncControlsFromConfig()
    if not self._config then
        return
    end
    local function syncVal(ctrlKey, cfgPath, defaultVal)
        local ctrl = self._controls[ctrlKey]
        if ctrl and type(ctrl.setValue) == "function" then
            ctrl.setValue(self:_cfgGet(cfgPath, defaultVal), true)
        end
    end

    syncVal("dash_unitControl", "unitControl.enabled", false)
    syncVal("dash_skillScheduler", "skillScheduler.enabled", false)
    syncVal("dash_macro", "macro.enabled", false)
    syncVal("dash_automation", "automation.enabled", false)
    syncVal("dash_antiAfk", "general.antiAfk", true)

    syncVal("unit_enabled", "unitControl.enabled", false)
    syncVal("unit_pilotMode", "unitControl.pilotMode", "boss_only")
    syncVal("unit_targetMode", "unitControl.targetMode", "boss_first")
    syncVal("unit_movementMode", "unitControl.movementMode", "stationary")
    syncVal("unit_leashRadius", "unitControl.leashRadius", 80)
    syncVal("unit_aoeRadius", "unitControl.aoeRadius", 120)
    syncVal("unit_saveUltForBoss", "unitControl.saveUltForBoss", true)

    syncVal("skill_enabled", "skillScheduler.enabled", false)

    syncVal("macro_enabled", "macro.enabled", false)
    syncVal("macro_loop", "macro.loopMacro", true)
    syncVal("macro_speed", "macro.playbackSpeed", 1.0)
    syncVal("eco_autoUpgrade", "macro.autoUpgrade", false)
    syncVal("eco_prioritizeEconomy", "macro.prioritizeEconomy", true)
    syncVal("eco_unlockWave", "macro.unlockCapsAtWave", 0)
    syncVal("eco_sellWave", "macro.autoSellEconomyWave", 0)

    syncVal("auto_enabled", "automation.enabled", false)
    syncVal("auto_targetMap", "automation.targetMap", "")
    syncVal("auto_targetDifficulty", "automation.targetDifficulty", "Normal")
    syncVal("auto_skipWave", "automation.autoSkipWave", false)
    syncVal("auto_stopSkipOnBoss", "automation.stopSkipOnBoss", true)
    syncVal("auto_noSkipWaves", "automation.noSkipWaves", "")
    syncVal("auto_targetSpeed", "automation.targetSpeed", 0)
    syncVal("auto_replay", "automation.autoReplay", false)
    syncVal("auto_returnLobby", "automation.autoReturnLobby", false)
    syncVal("auto_antiAfk", "general.antiAfk", true)
    syncVal("auto_lowGfx", "automation.lowGfx", false)
    syncVal("auto_webhookUrl", "automation.webhookUrl", "")

    syncVal("log_levelSelect", "general.logLevel", "INFO")
end

function MainWindow:refresh()
    if not self._mounted or self._destroyed then
        return
    end

    local snap = self._scanner and self._scanner:getSnapshot() or nil
    local wave = snap and (snap.wave or 0) or 0
    local maxWave = snap and (snap.maxWave or 0) or 0
    local speed = snap and (snap.gameSpeed or 1) or 1
    local cash = snap and (snap.cash or 0) or 0
    local credits = snap and (snap.credits or 0) or 0
    local baseHp = snap and (snap.baseHp or 0) or 0
    local maxBaseHp = snap and (snap.maxBaseHp or 0) or 0
    local bosses = snap and snap.activeBosses or {}

    if self._pillLabel ~= nil then
        local bossFlag = (#bosses > 0) and " | BOSS" or ""
        safeSet(self._pillLabel, "Text", string.format("SD | W%d%s", wave, bossFlag))
    end

    if self._statusLabels.bossBanner ~= nil then
        if #bosses > 0 then
            local b = bosses[1]
            local bText = string.format("Boss 在场: %s (%s/%s)", tostring(b.name or "Boss"), formatCompactNumber(b.hp or 0), formatCompactNumber(b.maxHp or 0))
            safeSet(self._statusLabels.bossBanner, "Text", bText)
            safeSet(self._statusLabels.bossBanner, "TextColor3", Theme.danger)
        else
            safeSet(self._statusLabels.bossBanner, "Text", "当前无在场 Boss")
            safeSet(self._statusLabels.bossBanner, "TextColor3", Theme.success)
        end
    end

    if self._statusLabels.wave then
        local wStr = maxWave > 0 and string.format("W%d/%d | %sx", wave, maxWave, tostring(speed)) or string.format("W%d | %sx", wave, tostring(speed))
        self._statusLabels.wave.setValue(wStr)
    end
    if self._statusLabels.cash then
        self._statusLabels.cash.setValue(string.format("$%s | %s Cr", formatCompactNumber(cash), formatCompactNumber(credits)))
    end
    if self._statusLabels.baseHp then
        self._statusLabels.baseHp.setValue(string.format("%s / %s", formatCompactNumber(baseHp), formatCompactNumber(maxBaseHp)))
    end

    if self._statusLabels.controlled then
        local ctrl = self._scanner and self._scanner:getControlledTower() or nil
        self._statusLabels.controlled.setValue(ctrl and tostring(ctrl.name or ctrl.id) or "无")
    end

    if self._macroEngine then
        local st = self._macroEngine:getStatus()
        local macroText = string.format("%s (%d/%d)", tostring(st.state or "idle"), st.currentStep or 0, st.totalSteps or 0)
        if st.isRecording then
            macroText = string.format("REC %s (%d步)", tostring(st.recordingName or ""), st.recordedSteps or 0)
        elseif st.waitReason and st.waitReason ~= "" then
            macroText = macroText .. " [" .. tostring(st.waitReason) .. "]"
        end
        if self._statusLabels.macroSummary then
            self._statusLabels.macroSummary.setValue(macroText)
        end
        if self._statusLabels.macroDetail then
            self._statusLabels.macroDetail.setValue(macroText)
        end
        if self._controls.macro_recordToggle then
            self._controls.macro_recordToggle.setText(st.isRecording and "停止并保存录制" or "开始录制")
        end
    end

    if self._matchAutomation and self._statusLabels.sessionStats then
        local s = self._matchAutomation:getSessionStats()
        self._statusLabels.sessionStats.setValue(string.format("%d 局 (%d胜 / %d负) +%s Cr", s.matchesPlayed or 0, s.wins or 0, s.losses or 0, formatCompactNumber(s.totalCreditsGained or 0)))
    end
end

--------------------------------------------------------------------------------
-- Mount & Destroy
--------------------------------------------------------------------------------

function MainWindow:mount()
    if self._destroyed then
        return false, "MainWindow already destroyed"
    end
    if self._mounted then
        return true, nil
    end

    local parent = self._env and self._env.GetSecureGuiParent() or nil
    if parent == nil then
        if self._logger then
            self._logger:warn("UI", "No secure GUI parent available; skipping UI mount.")
        end
        return false, "no gui parent available"
    end

    local screenGui = Components.create("ScreenGui", {
        Name = "SkibiDefenseUI",
        ResetOnSpawn = false,
        ZIndexBehavior = enumValue("ZIndexBehavior", "Sibling"),
        IgnoreGuiInset = true,
    }, parent)
    if screenGui == nil then
        return false, "Instance.new(ScreenGui) unavailable"
    end

    self._screenGui = screenGui
    self._containerParent = parent

    local uis = self._env and self._env.GetService("UserInputService") or nil
    local track = function(c) self:_trackConnection(c) end

    local winPos = self:_cfgGet("ui.windowPosition", { x = 80, y = 80 }) or { x = 80, y = 80 }
    local pillPos = self:_cfgGet("ui.pillPosition", { x = 24, y = 160 }) or { x = 24, y = 160 }

    local win = Components.create("Frame", {
        Name = "MainWindow",
        Size = udim2(0, 560, 0, 420),
        Position = udim2(0, winPos.x or 80, 0, winPos.y or 80),
        BackgroundColor3 = Theme.bg,
        BorderSizePixel = 0,
        Visible = self._visible,
        Active = true,
    }, screenGui)
    Components.addCorner(win, 10)
    Components.addStroke(win, Theme.border, 1)
    self._windowFrame = win

    local titleBar = Components.create("Frame", {
        Name = "TitleBar",
        Size = udim2(1, 0, 0, 38),
        BackgroundColor3 = Theme.surface,
        BorderSizePixel = 0,
        Active = true,
    }, win)
    Components.addCorner(titleBar, 10)

    local ver = self._app and self._app.Version or "1.0.0"
    Components.create("TextLabel", {
        Name = "TitleText",
        Size = udim2(1, -110, 1, 0),
        Position = udim2(0, 12, 0, 0),
        BackgroundTransparency = 1,
        Text = "Skibi Defense v" .. tostring(ver),
        TextColor3 = Theme.text,
        TextSize = 15,
        Font = enumValue("Font", "GothamBold"),
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, titleBar)

    local minBtn = Components.createButton(titleBar, {
        name = "MinimizeBtn",
        size = udim2(0, 72, 0, 24),
        text = "最小化",
        textSize = 12,
        color = Theme.cardAlt,
        trackConnection = track,
        onClick = function()
            self:setVisible(false)
        end,
    })
    safeSet(minBtn.button, "Position", udim2(1, -82, 0.5, -12))
    self._controls.minimizeBtn = minBtn

    Components.attachDrag(titleBar, win, {
        userInputService = uis,
        trackConnection = track,
        onDragEnd = function(x, y)
            self:_cfgSet("ui.windowPosition", { x = x, y = y })
        end,
    })

    local sidebar = Components.create("Frame", {
        Name = "Sidebar",
        Size = udim2(0, 124, 1, -64),
        Position = udim2(0, 8, 0, 44),
        BackgroundColor3 = Theme.surface,
        BorderSizePixel = 0,
    }, win)
    Components.addCorner(sidebar, 8)
    Components.addPadding(sidebar, 6, 6, 6, 6)
    Components.addListLayout(sidebar, 6, "Vertical")

    local contentHost = Components.create("Frame", {
        Name = "ContentHost",
        Size = udim2(1, -148, 1, -64),
        Position = udim2(0, 140, 0, 44),
        BackgroundTransparency = 1,
    }, win)

    for i = 1, #TAB_DEFS do
        local def = TAB_DEFS[i]
        local tabBtn = Components.create("TextButton", {
            Name = "TabBtn_" .. def.id,
            Size = udim2(1, 0, 0, 32),
            BackgroundColor3 = Theme.cardAlt,
            BorderSizePixel = 0,
            Text = def.label,
            TextColor3 = Theme.textMuted,
            TextSize = 13,
            Font = enumValue("Font", "GothamSemibold"),
            LayoutOrder = i,
        }, sidebar)
        Components.addCorner(tabBtn, 6)
        safeConnect(tabBtn.MouseButton1Click, function()
            self:selectTab(def.id)
        end, track)
        self._tabButtons[def.id] = tabBtn

        local page = Components.create("ScrollingFrame", {
            Name = "TabPage_" .. def.id,
            Size = udim2(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            AutomaticCanvasSize = enumValue("AutomaticSize", "Y"),
            Visible = false,
        }, contentHost)
        Components.addPadding(page, 2, 4, 8, 2)
        Components.addListLayout(page, 8, "Vertical")
        self._tabPages[def.id] = page
    end

    local footerStatus = Components.create("TextLabel", {
        Name = "FooterStatus",
        Size = udim2(1, -16, 0, 18),
        Position = udim2(0, 10, 1, -20),
        BackgroundTransparency = 1,
        Text = "就绪 | 快捷键 RightShift 显隐",
        TextColor3 = Theme.textMuted,
        TextSize = 11,
        Font = enumValue("Font", "Gotham"),
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, win)
    self._statusLabels.footerStatus = footerStatus

    self:_buildDashboardTab(self._tabPages.general)
    self:_buildUnitTab(self._tabPages.unit)
    self:_buildSkillsTab(self._tabPages.skills)
    self:_buildMacroTab(self._tabPages.macro)
    self:_buildAutomationTab(self._tabPages.automation)
    self:_buildProfilesTab(self._tabPages.profiles)

    local pill = Components.create("TextButton", {
        Name = "FloatingPill",
        Size = udim2(0, 118, 0, 34),
        Position = udim2(0, pillPos.x or 24, 0, pillPos.y or 160),
        BackgroundColor3 = Theme.pillBg,
        BorderSizePixel = 0,
        Text = "SD | W0",
        TextColor3 = Theme.text,
        TextSize = 12,
        Font = enumValue("Font", "GothamBold"),
        Visible = not self._visible,
        Active = true,
    }, screenGui)
    Components.addCorner(pill, 17)
    Components.addStroke(pill, Theme.accent, 1)
    self._pillFrame = pill
    self._pillLabel = pill

    safeConnect(pill.MouseButton1Click, function()
        self:setVisible(true)
    end, track)

    Components.attachDrag(pill, pill, {
        userInputService = uis,
        trackConnection = track,
        onTap = function()
            self:setVisible(true)
        end,
        onDragEnd = function(x, y)
            self:_cfgSet("ui.pillPosition", { x = x, y = y })
        end,
    })

    if uis ~= nil then
        safeConnect(uis.InputBegan, function(input, gameProcessedEvent)
            if self._destroyed or gameProcessedEvent == true then
                return
            end
            if type(uis.GetFocusedTextBox) == "function" then
                local okFocus, focused = pcall(function()
                    return uis:GetFocusedTextBox()
                end)
                if okFocus and focused ~= nil then
                    return
                end
            end
            if input == nil or not isKeyboardInput(input.UserInputType) then
                return
            end
            local toggleKey = self:_cfgGet("ui.toggleKey", "RightShift")
            if keyMatchesName(input.KeyCode, toggleKey) then
                self:toggleVisible()
            end
        end, track)
    end

    if self._logger and type(self._logger.subscribe) == "function" then
        local existing = self._logger:getEntries({ limit = 20 })
        for i = 1, #existing do
            local e = existing[i]
            self._logLines[#self._logLines + 1] = {
                level = e.level,
                text = string.format("[%s][%s] %s", tostring(e.level or "INFO"), tostring(e.tag or "App"), tostring(e.message or "")),
            }
        end
        self:_renderLogs()
        self._logUnsub = self._logger:subscribe(function(entry)
            if self._destroyed then
                return
            end
            self._logLines[#self._logLines + 1] = {
                level = entry.level,
                text = string.format("[%s][%s] %s", tostring(entry.level or "INFO"), tostring(entry.tag or "App"), tostring(entry.message or "")),
            }
            if #self._logLines > 60 then
                table.remove(self._logLines, 1)
            end
            self:_renderLogs()
        end)
    end

    self:_trackEvent("config:loaded", function()
        self:_syncControlsFromConfig()
        self:_refreshProfileList()
        self:_refreshRulesList()
    end)

    if self._eventBus and type(self._eventBus.startLoop) == "function" then
        self._refreshLoop = self._eventBus:startLoop(0.5, function()
            self:refresh()
        end, "ui_refresh_loop")
    end

    self._mounted = true
    self:selectTab(self._activeTab)
    self:setVisible(self._visible)
    self:refresh()

    if self._logger then
        self._logger:info("UI", "MainWindow mounted to %s.", tostring(parent.Name or "SecureGui"))
    end
    return true, nil
end

function MainWindow:destroy()
    if self._destroyed then
        return
    end
    self._destroyed = true
    self._mounted = false

    if self._refreshLoop and type(self._refreshLoop.stop) == "function" then
        pcall(function()
            self._refreshLoop:stop()
        end)
    end
    self._refreshLoop = nil

    if type(self._logUnsub) == "function" then
        pcall(self._logUnsub)
    end
    self._logUnsub = nil

    for i = 1, #self._eventSubs do
        local sub = self._eventSubs[i]
        if sub and type(sub.Disconnect) == "function" then
            pcall(function()
                sub:Disconnect()
            end)
        end
    end
    self._eventSubs = {}

    for i = 1, #self._connections do
        local conn = self._connections[i]
        if conn and type(conn.Disconnect) == "function" then
            pcall(function()
                conn:Disconnect()
            end)
        end
    end
    self._connections = {}

    if self._screenGui ~= nil then
        local gui = self._screenGui
        self._screenGui = nil
        pcall(function()
            if type(gui.Destroy) == "function" then
                gui:Destroy()
            else
                gui.Parent = nil
            end
        end)
    end

    self._windowFrame = nil
    self._pillFrame = nil
    self._pillLabel = nil
    self._containerParent = nil
end

return MainWindow
