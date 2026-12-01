Round: #3

# Round #3 完工报告：《Skibi Defense》多维精细化技能调度引擎与可操控单位自动战斗 AI

## 1. 本轮变更文件清单

全部变更严格限定于 `.handoff/brief.md` 允许路径内，未触碰 `.mcp-trash/`：

- `src/modules/skill_scheduler.lua` — 多维精细化技能调度引擎：
  - **规则管理与配置同步**：实现 `addRule`、`updateRule`、`removeRule`、`setRuleEnabled`、`getRules`、`clearRules`、`syncFromConfig`，与 `Config` 的 `skillScheduler.rules` 双向同步；提供 `SkillScheduler.parseWaveSpec(spec)` 支持数组/集合及 `"10, 15, 20-25, 30"` 波次区间表达式。
  - **目标塔筛选与前置校验**：支持 `unitName`（大小写不敏感匹配/别名/通配 `"*"`）、`towerId`、`minTowerLevel` 过滤，自动跳过 `isStunned == true`、实例冷却未就绪或本地冷却账本未到期单位。
  - **多维条件评估器（`AND` / `OR`）**：支持 `waves`、`minWave`、`maxWave`、`everyNWaves`、`waveDelaySec`、`oncePerWave`、`requireBoss`、`bossNames`、`bossHpPercentMin`/`Max`、`requireBossShield`、`requireEnemyInRange`（+ `rangeOverride`）、`minEnemyCount`、`emergencyBaseHpPercent`、`minPathProgress`。
  - **链式错峰防重叠（Chain Stagger）**：维护 `chainLocks[group] = now + chainDurationSec - chainBufferSec`，同类控制单位（如多台 *Ultimate Clockman* 时停链、*Clock Girl* 减速链）自动排队接力杜绝顶替浪费。
  - **内置模板与事件联动**：`SkillScheduler.getPresetTemplates()` 提供 4 套开箱即用预设；非阻塞 `tick()` 结合定时循环及 `"game:wave_changed"` / `"game:boss_spawned"` 即时触发，成功释放派发 `"scheduler:skill_cast"`。
- `src/modules/unit_controller.lua` — 可操控单位自动战斗 AI：
  - **三种接管生命周期（`pilotMode`）**：完整实现 `"auto"`、`"boss_only"`（Boss 出现自动上机，全灭自动安全下机）与 `"manual_assist"`。
  - **无感让行挂起恢复**：实现 `suspendControl(durationSec)`、`resumeControl()` 与 `withControlSuspended(fn)`，可在宏引擎或手动放塔/升级期间先退出操控态，回调完成后按实时战况平滑恢复操控。
  - **多策略索敌与粘滞**：支持 `"boss_first"`、`"flying_first"`、`"strongest"`、`"closest_to_base"`/`"first"`、`"nearest"`、`"cluster_aoe"`（按 `aoeRadius` 计算最大聚怪核心），支持目标粘滞防抖及 Boss 出现高优抢占。
  - **增益圈锚点走位与窄锥角门控**：支持 `"stationary"`（默认原地转向不离 Buff 圈）、`"leash_chase"`（限制在初始锚点 `leashRadius` 内）与 `"kite"`；针对 `15°`/`35°` 窄扇形角技能先调用 `driveControlledUnit` 对准朝向，满足射程与锥角夹角后才触发技能（全向/宽角技能可直接释放）。
  - **优先级连招与大招保留**：按技能优先级排序轮转并独立记账 CD，支持 `saveUltForBoss`（冷却 `>= ultCooldownThreshold` 或标记 `isUltimate` 的大招仅对 Boss 倾泻），`isStunned` 自动暂停驱动；派发 `"controller:pilot_changed"`、`"controller:target_locked"`、`"controller:skill_used"`。
- `src/game/constants.lua` — 为 `UnitCatalog` 补充可控单位技能默认 `priority` / `isUltimate` 及控制类技能默认 `duration`（`TimeStop = 10s`、`TimeSlow = 8s`），100% 向后兼容。
- `src/core/config.lua` — 保留 `unitControl` 与 `skillScheduler` 原有默认键并补充 Round #3 新增默认项（`pilotMode = "boss_only"`、`movementMode = "stationary"`、`leashRadius = 80`、`aoeRadius = 120`、`saveUltForBoss = true`、`ultCooldownThreshold = 60`、`chainBufferSec = 0.3` 等）。
- `src/init.lua` — 升级 `App.Version = "0.3.0"`，挂载 `App.SkillScheduler` 与 `App.UnitController`；`App:start()` 启动托管任务与事件监听，`App:unload()` 妥善销毁并退出脚本自动操控态。
- `tests/run_tests.lua` — 扩充至 21 组离线单元测试（保留 Round #1/#2 全部 16 组用例并新增 5 组 Round #3 核心用例及 `v0.3.0` 单文件热重载集成测试）。
- `README.md` — 更新 Round #3 完成状态与 `src/modules/` 目录结构。
- `dist/skibi_defense.lua` — 确定性打包生成的 `v0.3.0` 单文件产物（10 个模块）。
- `.handoff/report.md` — 本轮完工报告。

## 2. 构建与测试验证输出摘要

### 2.1 语法检查、打包校验与确定性验证
```text
$ luac -p src/init.lua src/core/*.lua src/game/*.lua src/modules/*.lua tests/*.lua dist/skibi_defense.lua
(exit code 0)

$ python3 tools/bundle.py --check
[bundle] CHECK OK: 10 modules validated (entry=init, version=0.3.0, sha256=bb696f84d8da)

$ python3 tools/bundle.py
[bundle] Built dist/skibi_defense.lua (10 modules, 256794 bytes, version=0.3.0, sha256=bb696f84d8da)

# 连续两次打包产物 SHA-256 完全一致：
abd8e5a15e8cd5d016402a612106719c54b5d2cf16ec0d7aa6688cca08bf9153 == abd8e5a15e8cd5d016402a612106719c54b5d2cf16ec0d7aa6688cca08bf9153
```

### 2.2 离线单元测试（Lua 5.1.5）
```text
$ lua5.1 tests/run_tests.lua
[PASS] env: memory filesystem fallback CRUD & path traversal protection
[PASS] env: delegates to executor filesystem when available
[PASS] env: pure Lua JSON encode/decode round-trip & malformed error handling
[PASS] logger: level filtering, ring buffer capacity & subscriber isolation
[PASS] event_bus: on, once, off, emit & safe mutation during emit
[PASS] event_bus: destroy disconnects Roblox connections, stops loops & runs LIFO cleanups
[PASS] config: deep merge, dot-path get/set, profile persistence & corrupt JSON recovery
[PASS] constants: target priority normalization & Q-key cycle steps
[PASS] scanner: parseNumberText & parseFractionText edge cases
[PASS] scanner: snapshot extraction, multi-signal boss/flying detection & diff event dedup
[PASS] scanner: getEnemiesInRange spherical distance & 15/35 degree cone filtering
[PASS] bridge: remote-first, VirtualInputManager fallback with Q steps & action throttle
[PASS] bridge: controllable unit Control State Guard & stuck-selection deselect
[PASS] bridge: Remote Sniffer Lite captures calls & restores original __namecall cleanly
[PASS] scheduler: parseWaveSpec, rule CRUD/config sync, presets, waveDelaySec & oncePerWave
[PASS] scheduler: boss multi-condition (boss/HP/shield/inRange) & emergency base HP OR trigger
[PASS] scheduler: chainGroup anti-overlap stagger (2x Ultimate Clockman) & stunned skip
[PASS] unit_controller: boss_only auto enter/exit lifecycle & withControlSuspended yield/resume
[PASS] unit_controller: cluster_aoe/flying_first/boss_first targeting, 15deg cone gate, saveUltForBoss & leash
[PASS] dist/skibi_defense.lua: v0.3.0 standalone load, combat modules, sniffer restore & re-execute auto-unload
[PASS] init: PlaceId strict check rejects unknown place unless devMode enabled

Test Summary: 21/21 passed, 0 failed
```

## 3. 供 Round #4 协作接口说明

1. **宏引擎无感让行接口**：Round #4 的宏回放引擎在执行 `placeTower` / `upgradeTower` / `sellTower` 时，只需包裹调用 `App.UnitController:withControlSuspended(function() ... end)`，即可在脚本自动操控机甲期间安全下机完成操作并自动恢复战斗，无需关心底层操控状态。
2. **规则持久化与预设加载**：`App.SkillScheduler:getPresetTemplates()` 可直接供后续 UI 或自动挂机模块一键导入，所有规则变更均自动同步至 `App.Config`（`skillScheduler.rules`）。
