Round: #5

# Round #5 完工报告（收官轮）：双端自适应悬浮 UI、全模块联动与 v1.0.0 正式发布

## 1. 交付摘要
本轮完成项目收官总装与 `v1.0.0` 正式版发布：构建了零外部 UI 库依赖的纯原生 Roblox 深色圆角卡片悬浮界面（`src/ui/components.lua` + `src/ui/main_window.lua`），完整覆盖 6 大功能标签页、PC/手机双端拖拽、迷你悬浮球与防误触快捷键，串联全部底层自动化与调试模块，完成 `README.md` 终版文档与 28/28 离线全链路回归验收。

## 2. 变更文件清单（均在 Allowed Paths 内）
- `src/core/env.lua`：在 `Env.ProbeCapabilities()` 中新增 `gethui` 与 `clipboard`（`setclipboard` / `toclipboard`）能力探测；新增 `Env.SetClipboard(text)`（不支持时优雅返回 `false, "clipboard not supported"`）与 `Env.GetSecureGuiParent()`（按 `gethui()` -> `CoreGui` -> `LocalPlayer.PlayerGui` 优先级安全解析父节点）。
- `src/core/config.lua`：在 `ui` 命名空间下补充 `pillPosition = { x = 24, y = 160 }` 默认配置，保留全部历史配置键。
- `src/ui/components.lua`（新增）：纯原生 `Instance.new` 深色圆角卡片组件库，提供 `createCard`、`createStatusRow`、`createButton`、`createToggle`、`createCycleSelect`、`createTextInput` 及兼容 `MouseButton1` + `Touch` 的双端拖拽器 `attachDrag`。
- `src/ui/main_window.lua`（新增）：
  - 双端自适应主窗口 + 最小化迷你悬浮球（实时显示 `SD | W<wave>` 及 Boss 标记）+ 标题栏拖拽持久化 `ui.windowPosition` + `RightShift` 显隐快捷键（`gameProcessedEvent == true` 或 `TextBox` 聚焦时自动忽略防误触）。
  - 完整实现并绑定 6 大标签页：
    1. **总览（Dashboard）**：实时波次/倍速、金钱/积分、基地血量、Boss 预警栏、受控机甲与宏摘要、挂机战报统计及五大子系统快捷总开关。
    2. **可控单位（Unit AI）**：`enabled`、`pilotMode`、`targetMode`、`movementMode`、`leashRadius`、`aoeRadius`、`saveUltForBoss` 与「紧急退出当前操控（防卡选塔救援）」按钮。
    3. **技能调度（Skills）**：总开关、一键导入 4 套预设模板、可视化新建规则（支持「从场上己方塔选择」快捷填入、技能槽位、波次表达式、波内延迟、Boss/射程条件、控制链分组与冷却）及已配置规则启停/删除列表。
    4. **宏与运营（Macro & Eco）**：宏录制/保存、已有宏选择、回放/暂停恢复/停止、`loopMacro`、`playbackSpeed`、进度与等待原因展示、JSON 剪贴板导出与文本导入，以及智能经济运营（`autoUpgrade`、`prioritizeEconomy`、一键锁级 `DJ Woman = Lv.1`、`unlockCapsAtWave`、`autoSellEconomyWave`）。
    5. **自动刷图（Auto-Farm）**：`enabled`、`targetMap`、`targetDifficulty`、`autoSkipWave`、`stopSkipOnBoss`、`noSkipWaves`、`targetSpeed`、`autoReplay`、`autoReturnLobby`、`general.antiAfk`、`lowGfx`（实时调用 `MatchAutomation:setLowGfx`）与 `webhookUrl`。
    6. **配置调试（Profiles & Debug）**：多 Profile 切换/另存/保存/删除、Remote Sniffer 启停/刷新/点击复制路径/清空、实时日志订阅面板与级别切换、醒目的「完全卸载脚本（Unload）」按钮。
- `src/init.lua`：升级 `App.Version = "1.0.0"`，挂载 `App.UI`（支持 `bootOpts.headless == true` 跳过挂载），在 `App:unload()` 与 `EventBus` 清理中彻底 `Destroy()` `ScreenGui` 与所有输入连接。
- `tests/mock_roblox.lua` & `tests/run_tests.lua`：补充 GUI 实例构造/`Destroy()`、`Color3`、`UDim`/`UDim2`、`Enum`、`UserInputService`、`CoreGui`、`gethui` 与 `setclipboard` Mock，新增 Round #5 UI 安全挂载/悬浮球/快捷键防误触、6 标签页联动与 `v1.0.0` 单文件热重载/一键 Unload 端到端测试。
- `README.md` & `dist/skibi_defense.lua`：完善 `v1.0.0` 一键执行、启动参数、核心特性与开发测试文档，确定性重新打包生成 `v1.0.0` 单文件产物。

## 3. 验证结果
- `python3 tools/bundle.py --check`：`CHECK OK: 14 modules validated (entry=init, version=1.0.0, sha256=8e21293782a0)`
- 连续两次 `python3 tools/bundle.py` SHA-256 确定性校验一致：`443f6038eb35528336dbd9b28dbcc0106cd193523ba79fa1be93bb42601a40c7`
- `luac -p` 全量源码、测试与 `dist/skibi_defense.lua` 语法检查：0 报错
- `lua5.1 tests/run_tests.lua`：**28/28 passed, 0 failed**
