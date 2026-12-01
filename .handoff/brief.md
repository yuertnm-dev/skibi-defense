Round: #4

# Round #4 任务单：智能塔防宏引擎、辅助经济运营与全自动刷图挂机系统

> **Round #3 验收结论：通过（PASS）**  
> `skill_scheduler.lua` 与 `unit_controller.lua`（`v0.3.0`）全部非阻塞状态机、时停链防重叠、可控单位上下机/让行与窄扇形角门控均高质量通过 21/21 测试与确定性构建校验。本轮进入宏系统与全自动挂机闭环开发。

---

## 1. 背景与目标
本轮（Round #4）实现 **智能塔防宏录制与自适应回放引擎（`src/modules/macro_engine.lua`）** 以及 **对局全自动刷图与性能优化模块（`src/modules/match_automation.lua`）**，并与 Round #3 的可控单位/技能引擎深度打通，形成《Skibi Defense》7×24 小时全自动刷图闭环。

---

## 2. 任务列表（Tasks）

1. **执行器 HTTP 能力轻量补充（`src/core/env.lua`）**
   - 在 `Env.ProbeCapabilities()` 中探测执行器通用 HTTP 请求函数（`request` / `http_request` / `syn and syn.request` / `fluxus and fluxus.request`），提供统一安全封装 `Env.HttpRequest(reqTable)`（不支持时优雅返回 `false, "http request not supported"`，供可选 Webhook 使用）。

2. **智能塔防宏与辅助运营引擎（`src/modules/macro_engine.lua`）**
   - **宏存储管理（`SkibiDefense/macros/<name>.json`）**：
     - 实现 `listMacros()`、`saveMacro(name, data)`、`loadMacro(name)`、`deleteMacro(name)`、`exportMacroJSON(name)`、`importMacroJSON(name, jsonStr)`。
   - **双源录制与地图相对坐标归一化（Recorder）**：
     - 实现 `startRecording(macroName)`、`stopRecording(shouldSave)`、`recordStep(step)`。
     - 支持**战场状态差分自动捕获**（对比前后快照自动识别玩家新放置的己方塔 `place`、等级提升 `upgrade`、目标优先级变更 `target`、出售消失 `sell`）及显式动作记录（含 `ability` / `skipWave`）。
     - **相对锚点坐标**：记录放置位置相对 `Scanner:getMapAnchor()` 的偏移 `{ dx, dy, dz }`（同时保留原始坐标兜底），回放时按当前地图锚点还原世界坐标。
     - **实例标签追踪（`towerTag`）**：录制时给每台新塔分配递增标签（如 `"T1"`, `"T2"`），后续对该塔的 `upgrade` / `target` / `sell` / `ability` 绑定该 `towerTag`（并记录相对位置作二次邻近匹配兜底），回放时自动映射到新局实际生成的运行时塔 ID。
   - **波次 + 金钱双门控非阻塞回放器（Adaptive Player）**：
     - 实现非阻塞 `tick()` 状态机及 `startPlayback(macroName)`、`pausePlayback()`、`resumePlayback()`、`stopPlayback()`、`restartPlayback()`、`getStatus()`（返回当前步骤、总步骤、等待原因如 `"waiting_wave"` / `"waiting_cash"` 等，供后续 UI 展示）。
     - 每一步满足 `snap.wave >= step.wave`（及可选波内延迟，支持 `playbackSpeed` 倍率缩放）**且** `snap.cash >= requiredCash`（读取步骤记录成本或目标塔实时 `upgradeCost`）后才触发执行。
     - **可控单位无感让行联动**：回放执行 `place` / `upgrade` / `sell` / `target` 时，若注入了 `unitController`，自动包裹调用 `unitController:withControlSuspended(function() ... end)`，确保机甲自动战斗期间也能安全下机放塔升级再无缝恢复操控。
     - 支持失败自动重试（`autoRetryOnFail` + 最大重试次数与退避间隔），超限跳过并告警，绝不死锁。
   - **无宏智能辅助运营（Smart Economy Assistant）**：
     - 支持在不开启宏回放（或宏回放结束后）独立启用 `autoUpgrade` 运营逻辑：
       1. `prioritizeEconomy`：优先将场上 `role == "economy"` 的经济塔（如 *Dancing Camera*、*Timer Clockman*）升至满级；
       2. `unitLevelCaps`：支持按单位名配置自动升级等级上限表（如 `{ ["DJ Woman"] = 1 }`，锁在 1 级吃减费光环而不打怪抢农场经济），并支持 `unlockCapsAtWave`（到达指定波次后自动解除锁级升满）；
       3. `autoSellEconomyWave`：当波次 `>= autoSellEconomyWave`（如尾波第 25/30 波）时自动出售场上经济塔回收资金与塔位。

3. **对局全自动刷图、防掉线与性能优化（`src/modules/match_automation.lua`）**
   - **全自动对局流程**：
     - 自动选图与选难度：按 `targetMap` / `targetDifficulty` 自动触发投票（带单局去重与节流）。
     - **智能自动跳波（Smart Auto-Skip）**：开启 `autoSkipWave` 时自动跳波；支持 **`stopSkipOnBoss`**（场上存在存活 Boss 时自动停跳）、**`noSkipWaves`**（支持 `SkillScheduler.parseWaveSpec` 格式如 `"20, 25, 30"` 指定波次禁跳）以及 **`minBaseHpPercentToSkip`**（基地血量百分比过低时停跳稳血线）。
     - **自动倍速维持**：按 `targetSpeed`（如 `1`/`2`/`3`）对比当前 `snap.gameSpeed`，不一致时自动调用 `Bridge:setGameSpeed`。
     - **自动重开与跨局状态重置闭环**：监听 `"game:match_ended"`（或快照结算态），延迟 `endActionDelaySec` 后按配置执行 `replayMatch()` 或 `returnToLobby()`；当检测到新一局开始（波次从高波次回到 `0` 或 `1`）时，自动重置本局标记、调用 `skillScheduler:resetRuntimeState()`，且若配置了 `loopMacro = true` 则自动触发 `macroEngine:restartPlayback()`。
   - **防挂机掉线（Anti-AFK）**：
     - 当 `general.antiAfk == true` 时，监听 `Players.LocalPlayer.Idled` 事件（并支持周期性轻量保活兜底），安全调用 `VirtualUser` 或 `Bridge` 微输入防止 20 分钟挂机断线。
   - **低配防闪退模式（Low-GFX / FPS Booster）**：
     - 实现 `setLowGfx(enabled)`：开启时遍历并压制 `Workspace` 中特效实例（如 `ParticleEmitter`、`Trail`、`Beam`、`Explosion`、`Fire`、`Smoke`、`Sparkles` 的 `Enabled = false`），保存原始状态表以便 `setLowGfx(false)` 或 `unload()` 时干净还原。
   - **挂机战报统计与可选 Webhook**：
     - 维护 `getSessionStats()`（已刷场次、胜/负场数、累计净增 Credits、最近一局用时与波次）。
     - 若配置了非空 `webhookUrl`，在对局结算时通过 `Env.HttpRequest` 发送 JSON 摘要通知（环境不支持或请求失败时仅打 `WARN` 日志，绝不中断挂机）。

4. **配置扩展、入口集成与离线测试**
   - 更新 `src/core/config.lua`：在保留 `macro` 与 `automation` 原有默认键基础上补充新增字段默认值（如 `loopMacro = true`、`maxRetries = 3`、`autoUpgrade = false`、`prioritizeEconomy = true`、`unitLevelCaps = {}`、`unlockCapsAtWave = 0`、`autoSellEconomyWave = 0`、`stopSkipOnBoss = true`、`noSkipWaves = ""`、`minBaseHpPercentToSkip = 30`、`targetSpeed = 0`、`endActionDelaySec = 2.0`、`lowGfx = false`、`webhookUrl = ""`）。
   - 更新 `src/init.lua`：升级 `App.Version = "0.4.0"`，实例化并挂载 `App.MacroEngine` 与 `App.MatchAutomation`，接入 `App:start()` 与 `App:unload()`（确保 `unload()` 时停止录制/回放并还原 `LowGfx` 修改过的特效属性）。
   - 更新 `tests/mock_roblox.lua` 与 `tests/run_tests.lua`：
     1. 宏录制（快照差分捕获放塔/升级/改优先/卖塔 + 地图锚点相对偏移）与 JSON 持久化读写测试；
     2. 宏自适应回放（波次与金钱双等待、`towerTag` 跨局实例映射、以及自动触发 `UnitController:withControlSuspended` 让行下机放塔后恢复操控）测试；
     3. 无宏智能运营（经济塔优先、`DJ Woman` Lv.1 锁级与到波解锁、尾波自动卖经济塔）测试；
     4. 智能跳波保护（普通波跳波、Boss 在场或命中 `noSkipWaves` 自动停跳）与结算自动重开 + 新局宏/技能自动重置闭环测试；
     5. Anti-AFK `Idled` 触发、Low-GFX 特效压制与还原、战报统计及 Webhook 安全发送/降级测试；
     6. `v0.4.0` 单文件 `dist/skibi_defense.lua` 确定性构建与热重载卸载测试。

---

## 3. 允许创建/修改的文件路径（Allowed Paths）
仅允许创建或修改以下路径：
- `README.md`
- `src/init.lua`
- `src/core/env.lua`
- `src/core/config.lua`
- `src/modules/macro_engine.lua`
- `src/modules/match_automation.lua`
- `tests/mock_roblox.lua`
- `tests/run_tests.lua`
- `dist/skibi_defense.lua`
- `.handoff/report.md`

---

## 4. 硬约束（Hard Constraints）
1. **绝对禁止触碰 `.mcp-trash/` 目录**。
2. **严格保持 Lua 5.1 + Roblox Luau 双兼容语法**（严禁使用 `+=`、`continue` 或内联类型标注 `: Type`，所有源码与打包产物必须通过 `luac -p` 与 `lua5.1 tests/run_tests.lua`）。
3. **非阻塞与幂等还原**：宏回放与结算延迟一律采用时间戳非阻塞状态机实现；`LowGfx` 压制过的特效属性必须在关闭或 `App:unload()` 时可还原。
4. **确定性打包与报告**：完成后运行 `python3 tools/bundle.py` 更新 `dist/skibi_defense.lua`，覆写 `.handoff/report.md`（首行标注 `Round: #4`），提交并推送至 GitHub `main` 分支。

---

## 5. 验收标准（`done_when`）
- [ ] `src/modules/macro_engine.lua` 与 `src/modules/match_automation.lua` 实现完整，已挂载至 `App.MacroEngine` 与 `App.MatchAutomation`（`v0.4.0`）。
- [ ] `luac -p` 零语法报错，`python3 tools/bundle.py --check` 通过且连续两次打包 SHA-256 一致。
- [ ] `lua5.1 tests/run_tests.lua` 历史用例与 Round #4 新增的宏录制/回放、智能经济运营、挂机刷图闭环、Anti-AFK / Low-GFX 用例 100% 通过。
- [ ] `.handoff/report.md` 首行标注 `Round: #4` 并推送至 `origin/main`，工作区干净且未触碰 `.mcp-trash/`。
