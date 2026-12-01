Round: #4

# Round #4 完工报告：智能塔防宏引擎、辅助经济运营与全自动刷图挂机系统

## 1. 交付摘要
本轮完成 `v0.4.0` 智能塔防宏录制/回放引擎、无宏智能经济运营与全自动刷图挂机闭环，所有源码与打包产物均严格保持 Lua 5.1 + Roblox Luau 双兼容并通过离线全量测试与确定性打包校验。

## 2. 变更文件清单（均在 Allowed Paths 内）
- `src/core/env.lua`：新增执行器 HTTP 探测（`request` / `http_request` / `syn.request` / `fluxus.request` / `http.request`），在 `Env.ProbeCapabilities()` 中补充 `httpRequest` 标记，并提供安全封装 `Env.HttpRequest(reqTable)`（不支持时返回 `false, "http request not supported"`）。
- `src/core/config.lua`：在保留 `macro` 与 `automation` 原有默认键基础上，补充 `loopMacro`、`maxRetries`、`retryBackoffSec`、`autoUpgrade`、`prioritizeEconomy`、`unitLevelCaps`、`unlockCapsAtWave`、`autoSellEconomyWave`、`stopSkipOnBoss`、`noSkipWaves`、`minBaseHpPercentToSkip`、`targetSpeed`、`endActionDelaySec`、`lowGfx`、`webhookUrl` 默认配置。
- `src/modules/macro_engine.lua`（新增）：
  - 宏持久化管理（`SkibiDefense/macros/<name>.json`）：`listMacros`、`saveMacro`、`loadMacro`、`deleteMacro`、`exportMacroJSON`、`importMacroJSON`。
  - 双源录制器（`startRecording`、`stopRecording`、`recordStep`、`captureSnapshotDiff`）：自动差分捕获 `place` / `upgrade` / `target` / `sell`，相对 `Scanner:getMapAnchor()` 归一化 `{ dx, dy, dz }`（保留原始世界坐标兜底），自动分配并追踪 `towerTag`（`T1`, `T2`, ...）。
  - 自适应波次 + 金钱双门控非阻塞回放器（`startPlayback`、`pausePlayback`、`resumePlayback`、`stopPlayback`、`restartPlayback`、`getStatus`、`tick`）：支持波内延迟倍率缩放、跨局 `towerTag` 映射与位置邻近兜底、失败退避重试与超限跳过防死锁，执行放塔/升级/出售/改目标时自动调用 `UnitController:withControlSuspended(...)` 无感让行下机再恢复操控。
  - 无宏智能经济运营（`runEconomyTick`）：支持 `prioritizeEconomy` 经济塔优先、`unitLevelCaps` 锁级（如 `DJ Woman` Lv.1）与 `unlockCapsAtWave` 到波解锁、`autoSellEconomyWave` 尾波自动出售经济塔。
- `src/modules/match_automation.lua`（新增）：
  - 全自动对局流程：自动选图/选难度投票（单局去重+节流）、智能跳波（`stopSkipOnBoss`、`noSkipWaves` 复用 `SkillScheduler.parseWaveSpec`、`minBaseHpPercentToSkip`）、自动倍速维持（`targetSpeed`）。
  - 非阻塞结算延迟重开/回大厅与跨局状态重置闭环：检测新局开始后自动重置单局标记、调用 `SkillScheduler:resetRuntimeState()`，并在 `loopMacro == true` 时触发 `MacroEngine:restartPlayback()`。
  - Anti-AFK（监听 `Players.LocalPlayer.Idled` + 周期保活兜底）、Low-GFX 特效压制与幂等还原（`setLowGfx` 覆盖 `ParticleEmitter`/`Trail`/`Beam`/`Explosion`/`Fire`/`Smoke`/`Sparkles` 并在关闭或 `unload()` 时还原原始 `Enabled`）、战报统计（`getSessionStats`）及可选 Webhook 通知（异常仅打 `WARN`，绝不中断挂机）。
- `src/init.lua`：升级 `App.Version = "0.4.0"`，实例化并挂载 `App.MacroEngine` 与 `App.MatchAutomation`，接入 `App:start()` 与 `App:unload()` 完整清理还原。
- `tests/mock_roblox.lua` & `tests/run_tests.lua`：补充 `LocalPlayer.Idled`、`VirtualUser`、`syn.request` 等模拟能力，新增 5 组 Round #4 核心单元测试并升级单文件打包集成测试至 `v0.4.0`。
- `dist/skibi_defense.lua` & `README.md`：更新 `v0.4.0` 单文件产物与文档说明。

## 3. 验证结果
- `python3 tools/bundle.py --check`：`CHECK OK: 12 modules validated (entry=init, version=0.4.0, sha256=4cae0cad6442)`
- 连续两次 `python3 tools/bundle.py` SHA-256 确定性校验一致：`046d5b9c4783e036678145ea50d5d111997a21cb57eb31e857fcba64f60051b0`
- `luac -p` 全量源码、测试与 `dist/skibi_defense.lua` 语法检查：0 报错
- `lua5.1 tests/run_tests.lua`：**26/26 passed, 0 failed**
