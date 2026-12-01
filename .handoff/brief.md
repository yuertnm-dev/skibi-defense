Round: #5

# Round #5 任务单（收官轮）：双端自适应悬浮 UI、配置联动与 v1.0.0 终版总装验收

> **Round #4 验收结论：通过（PASS）**  
> `macro_engine.lua`、`match_automation.lua` 与 `Env.HttpRequest`（`v0.4.0`）通过全部 26/26 离线单元测试及确定性构建校验。本轮进入终版 UI 交互层与 `v1.0.0` 全链路总装。

---

## 1. 背景与目标
本轮（Round #5）是项目的收官轮，目标是打造一套**零外部第三方 UI 库依赖（防止外部链接失效 404）、同时兼容 PC 键鼠与手机触控的现代化深色悬浮交互界面（`src/ui/`）**，将前四轮构建的可控单位 AI、精细化技能调度、智能塔防宏、挂机刷图与 Remote 抓包调试器全部可视化串联，并发布 **`v1.0.0`** 正式版单文件脚本 `dist/skibi_defense.lua` 与完整用户文档。

---

## 2. 任务列表（Tasks）

1. **剪贴板与 GUI 容器兼容补充（`src/core/env.lua`）**
   - 在 `Env.ProbeCapabilities()` 中探测 `gethui` 与剪贴板函数（`setclipboard` / `toclipboard`）。
   - 提供 `Env.SetClipboard(text)`（不支持时优雅返回 `false, "clipboard not supported"`）与 `Env.GetSecureGuiParent()`（按 `gethui()` -> `CoreGui` -> `LocalPlayer.PlayerGui` 优先级安全获取可用父节点，全部不可用时返回 `nil`）。

2. **轻量原生 UI 组件库与主窗口（`src/ui/components.lua` [可选拆分] + `src/ui/main_window.lua`）**
   - **纯原生 Roblox GUI 构建**：基于 `Instance.new("ScreenGui")` 构建深色圆角卡片风格界面（严禁通过 `HttpGet` 拉取外部第三方 UI 库，确保 100% 独立离线高可用）。
   - **PC + 手机双端友好交互**：
     - 标题栏支持鼠标与触控（`Touch` / `MouseButton1`）平滑拖拽并同步保存 `ui.windowPosition`；
     - **迷你悬浮球（Floating Toggle Pill）**：主窗口最小化/隐藏时保留可拖拽小巧悬浮徽章（实时显示简明波次/运行状态如 `SD | W15`），方便手机端玩家随时点开；
     - **PC 快捷键显隐**：监听 `UserInputService.InputBegan` 响应 `ui.toggleKey`（默认 `RightShift`），**当 `gameProcessedEvent` 为真或当前有 `TextBox` 处于输入焦点时忽略快捷键**，防止打字误关窗口。
   - **6 大功能标签页（Tabs）完整绑定底层模块**：
     1. **📊 总览（Dashboard）**：实时刷新显示当前波次、金钱、基地血量、**在场 Boss 预警状态栏**、受控机甲与宏运行摘要、挂机战报统计（`MatchAutomation:getSessionStats()`），以及五大子系统快捷总开关拨片。
     2. **🤖 可控单位（Unit AI）**：绑定 `unitControl` 配置——总开关、`pilotMode` 切换（`boss_only` / `auto` / `manual_assist`）、索敌模式切换（`boss_first` / `flying_first` / `cluster_aoe` / `strongest` / `closest_to_base` / `nearest`）、走位模式（`stationary` / `leash_chase` / `kite`）、`leashRadius` / `aoeRadius` 数值输入、`saveUltForBoss` 开关，以及**「紧急退出当前操控（防卡选塔救援）」**按钮（调用 `Bridge:exitUnitControl()`）。
     3. **⚡ 技能调度（Skills）**：
        - `skillScheduler.enabled` 开关 + **一键导入预设模板按钮组**（调用 `SkillScheduler.getPresetTemplates()` 导入 Boss 进射程爆发、时停链错峰、高压波延迟开大、基地残血保命）；
        - **可视化新建规则区**：支持手填单位名**或点击「从场上己方塔选择」快捷填入**、技能槽位、波次表达式（如 `"15, 20, 25-30"`）、波内延迟秒数、`requireBoss` / `requireEnemyInRange` 开关、`chainGroup`（`none` / `timestop` / `slow`）与冷却秒数，点击即可调用 `SkillScheduler:addRule`；
        - 已配置规则列表：展示当前规则并支持单条启停切换与删除。
     4. **🎬 宏与运营（Macro & Eco）**：
        - 宏录制与回放：宏名输入框、「开始录制 / 停止保存」、已有宏列表选择、「开始回放 / 暂停恢复 / 停止」、`loopMacro` 开关、`playbackSpeed` 倍率、实时展示 `MacroEngine:getStatus()` 进度与等待原因（如等待波次/等待金钱）；支持「复制宏 JSON 到剪贴板」与「从 JSON 文本导入宏」。
        - 智能经济运营：`autoUpgrade`、`prioritizeEconomy`（农场塔优先）、单位等级锁快捷配置（含一键锁 `DJ Woman = Lv.1` 与 `unlockCapsAtWave` 波次解锁）、`autoSellEconomyWave` 尾波卖钱塔设置。
     5. **🔁 自动刷图（Auto-Farm）**：`automation.enabled`、`targetMap`、`targetDifficulty`、`autoSkipWave`、**`stopSkipOnBoss`（Boss 波停跳）**、`noSkipWaves`、`targetSpeed`（`Off`/`1x`/`2x`/`3x`）、`autoReplay` / `autoReturnLobby`、`general.antiAfk`、`lowGfx`（实时调用 `MatchAutomation:setLowGfx`）、`webhookUrl`。
     6. **🛠️ 配置与调试（Profiles & Debug）**：
        - Profile 存档管理（列表切换、输入新名称保存新方案、保存当前、删除自定义方案）；
        - **Remote Sniffer 抓包面板**：开启/停止 `Bridge:startSniffer()`、刷新展示最近捕获的 Remote 路径与参数摘要、点击复制路径、清空抓包记录；
        - **实时日志面板**（订阅 `Logger:subscribe` 展示最近日志并支持级别切换）与醒目的 **「完全卸载脚本（Unload）」** 按钮（调用 `App:unload()`）。

3. **v1.0.0 终版总装、文档完善与全链路验收测试**
   - 更新 `src/init.lua`：将 `App.Version` 升级为 `"1.0.0"`，实例化并挂载 `App.UI`（支持 `bootOpts.headless == true` 时跳过挂载 GUI，默认在 `start()` 时创建并挂载 UI）；在 `App:unload()` 时确保调用 `UI:destroy()` 彻底销毁 `ScreenGui` 与所有输入连接，无任何界面残影。
   - 更新 `README.md`：完善 `v1.0.0` 正式文档，包含：
     - 一键执行方式（`loadstring(game:HttpGet("https://raw.githubusercontent.com/yuertnm-dev/skibi-defense/main/dist/skibi_defense.lua"))()`）与启动参数说明；
     - 核心特性全景介绍（可控单位 AI、多维技能调度与时停链错峰、自适应塔防宏与 DJ Woman 锁级经济运营、智能防暴毙跳波挂机、内置抓包器）；
     - 完整目录架构、本地构建打包（`python3 tools/bundle.py`）与离线回归测试（`lua5.1 tests/run_tests.lua`）指南。
   - 更新 `tests/mock_roblox.lua` 与 `tests/run_tests.lua`：
     - 在离线 Mock 中补充 GUI 实例构造（`Instance.new` 支持 `ScreenGui`/`Frame`/`ScrollingFrame`/`TextButton`/`TextLabel`/`TextBox`/`UIListLayout`/`UICorner`/`UIStroke` 等属性与父子树操作）、`Color3`、`UDim2`、`Enum`、`UserInputService`、`gethui` 与 `setclipboard`。
     - 新增端到端测试覆盖：
       1. UI 安全挂载（`gethui` 优先及降级到 `PlayerGui`）、悬浮球与快捷键 `RightShift` 显隐切换（含 `TextBox` 聚焦防误触校验）；
       2. UI 交互联动：通过 UI 控制器/回调触发开关更新 `Config`、一键导入技能预设模板、新建自定义技能规则、启停宏录制与 JSON 剪贴板导出、开启 Remote Sniffer 刷新记录；
       3. `v1.0.0` 终版 `dist/skibi_defense.lua` 全链路热重载与一键 `Unload` 测试（确认卸载后 `ScreenGui.Parent == nil`、所有定时循环清零、Low-GFX 还原、Sniffer `__namecall` 原指针还原）。

---

## 3. 允许创建/修改的文件路径（Allowed Paths）
仅允许创建或修改以下路径：
- `README.md`
- `src/init.lua`
- `src/core/env.lua`
- `src/core/config.lua`
- `src/ui/components.lua`（可选）
- `src/ui/main_window.lua`
- `tests/mock_roblox.lua`
- `tests/run_tests.lua`
- `dist/skibi_defense.lua`
- `.handoff/report.md`

---

## 4. 硬约束（Hard Constraints）
1. **绝对禁止触碰 `.mcp-trash/` 目录**。
2. **严格保持 Lua 5.1 + Roblox Luau 双兼容语法**（严禁使用 `+=`、`continue` 或内联类型标注 `: Type`，所有源码与打包产物必须通过 `luac -p` 与 `lua5.1 tests/run_tests.lua`）。
3. **零外部运行时网络依赖**：UI 必须 100% 由仓库内源码原生渲染生成，严禁在脚本内部 `HttpGet` 任何第三方 UI 库链接。
4. **干净卸载保证**：调用 `App:unload()` 或重复执行 `dist/skibi_defense.lua` 时，旧实例创建的 `ScreenGui`（含主窗口与迷你悬浮球）必须从父容器完全 `Destroy()`，不得出现双层悬浮球重叠。
5. **确定性打包与报告**：完成后运行 `python3 tools/bundle.py` 生成最终 `v1.0.0` 版 `dist/skibi_defense.lua`，覆写 `.handoff/report.md`（首行标注 `Round: #5`），提交并推送至 GitHub `main` 分支。

---

## 5. 验收标准（`done_when`）
- [ ] `src/ui/` 全部 6 大标签页与迷你悬浮球实现完整，与底层全模块双向联动，已接入 `src/init.lua`（`v1.0.0`）。
- [ ] `README.md` 已更新为清晰完整的 `v1.0.0` 使用与开发文档。
- [ ] `luac -p` 全量源码与 `dist/skibi_defense.lua` 零语法报错，`python3 tools/bundle.py --check` 通过且连续构建 SHA-256 100% 一致。
- [ ] `lua5.1 tests/run_tests.lua` 包含全部历史用例与本轮 UI + `v1.0.0` 端到端全链路测试，100% 通过。
- [ ] `.handoff/report.md` 首行标注 `Round: #5` 并推送至 `origin/main`，工作区干净且未触碰 `.mcp-trash/`。
