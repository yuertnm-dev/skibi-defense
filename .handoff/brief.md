Round: #3

# Round #3 任务单：多维精细化技能调度引擎与可操控单位自动战斗 AI

> **Round #2 验收结论：通过（PASS）**  
> `constants.lua`、`state_scanner.lua`、`action_bridge.lua` 及 16/16 离线测试、打包确定性与 Hook 还原均完备达标。本轮进入项目最核心的两大战斗智能模块开发。

---

## 1. 背景与目标
本轮（Round #3）实现《Skibi Defense》最具实战价值的两大核心业务模块：
1. **精细化技能调度引擎（`src/modules/skill_scheduler.lua`）**：支持按指定波次/波次区间/波内延迟、Boss 出现/血量/护盾/进射程、战线危急、冷却循环等多维条件自由组合触发主动技能，并支持同类控制技能（如多台 *Ultimate Clockman* 时停、*Clock Girl* 减速）**防顶替链式错峰接力（Chain Stagger）**。
2. **可操控单位自动战斗 AI（`src/modules/unit_controller.lua`）**：针对 *G-Toilet 5.0*、*Upgraded DJ Toilet Mech*、*Upgraded Colossal TV Guy*、*Upgraded Speaker Mech* 等可操控单位，实现智能上下机接管、多策略索敌（含 AOE 聚怪点与飞行 Boss 优先）、增益圈防脱节锚点走位、窄扇形角（`15°`/`35°`）对准门控、多技能优先级连招（含「大招留给 Boss」）以及**为建造/升级临时让行的无感挂起恢复机制**。

---

## 2. 任务列表（Tasks）

1. **多维精细化技能调度引擎（`src/modules/skill_scheduler.lua`）**
   - **规则管理与配置同步**：
     - 支持 `addRule(rule)`、`updateRule(id, patch)`、`removeRule(id)`、`setRuleEnabled(id, enabled)`、`getRules()`、`clearRules()`，并与 `Config` 的 `skillScheduler.rules` 保持兼容读写。
     - 支持 `parseWaveSpec(spec)`：既支持数组 `{15, 20, 25}`，也支持人性化字符串表达式如 `"10, 15, 20-25, 30"` 解析为波次集合，便于后续 UI 快捷录入。
   - **目标塔匹配与状态前置校验**：
     - 支持按 `unitName`（大小写不敏感匹配友方塔名，或 `"*"` 通配己方所有带技能单位）、可选 `towerId`、可选 `minTowerLevel` 筛选候选友方塔。
     - 自动跳过 `isStunned == true`（被 Boss 眩晕中）或处于本地/实例冷却未就绪的单位。
   - **多维条件评估器（支持 `conditionLogic = "AND" | "OR"`，默认 `"AND"`，未配置项默认放行）**：
     - **波次维度**：`waves`（集合/表达式）、`minWave`、`maxWave`、`everyNWaves`（每 N 波）、`waveDelaySec`（进入该波后延迟 X 秒才允许放，防开波怪未进场空放）、`oncePerWave`（每波限放一次）。
     - **Boss 与战场维度**：
       - `requireBoss`（场上存在存活 Boss）、`bossNames`（可选：指定 Boss 名关键词数组，如 `{"Scientist", "Familiar Face"}`）；
       - `bossHpPercentMin` / `bossHpPercentMax`（Boss 血量百分比区间，避免残血空交长 CD 大招）、`requireBossShield`（Boss 当前拥有护盾 `shield > 0`）；
       - `requireEnemyInRange`（布尔值 + 可选 `rangeOverride`：塔周围射程内必须有怪/Boss 才触发）；
       - `minEnemyCount`（场上或射程内敌人数 `>= N`）；
       - `emergencyBaseHpPercent`（基地血量百分比 `<= X%`）或 `minPathProgress`（场上最大怪物推进度 `>= X`，防漏怪紧急开技能）。
   - **冷却账本与链式错峰防重叠（Chain Stagger）**：
     - 维护每台塔每个技能槽位的本地冷却到期时间（结合规则 `cooldownSec`、塔实例 `abilities` 冷却态与 `Constants.UnitCatalog` 默认 CD）。
     - **控制链互斥锁**：对于配置了 `chainGroup`（或从 `Constants.UnitCatalog` 继承了 `"timestop"` / `"slow"`）且启用错峰的技能，记录该组控制结束时间 `chainLocks[group] = now + chainDurationSec - chainBufferSec`。同一链组激活期间，其余同组塔自动排队等待锁释放后再接力触发，杜绝双时停重叠浪费。
   - **内置开箱即用预设模板**：提供 `SkillScheduler.getPresetTemplates()` 返回至少 4 套实用规则模板（如：`Boss 进射程自动爆发`、`Ultimate Clockman 时停链无缝接力`、`高压波次(20/25/30波延迟3s)自动开大`、`基地危急/快漏怪紧急控制`）。
   - **事件反馈**：既按 `tickInterval` 周期评估，也监听 `"game:wave_changed"` 与 `"game:boss_spawned"` 做即时响应评估；每次成功释放派发 `"scheduler:skill_cast"` 事件。

2. **可操控单位自动战斗 AI（`src/modules/unit_controller.lua`）**
   - **三种接管生命周期模式（`pilotMode`）**：
     - `"auto"`：对局中发现己方可控单位且场上有敌人时自动进入操控态，无怪或对局结束可选保持/退出；
     - `"boss_only"`：平时不占用操控态（不干扰常规选塔/放塔），一旦检测到存活 Boss 立即自动调用 `Bridge:enterUnitControl` 上机作战，Boss 全部击败后自动 `Bridge:exitUnitControl` 安全下机；
     - `"manual_assist"`：不自动进出操控态，仅当 `Scanner:getControlledTower()` 检测到玩家已手动进入操控时接管瞄准与连招。
   - **无感让行挂起接口（供宏引擎与手动操作协同）**：
     - 实现 `suspendControl(durationSec)` 与 `withControlSuspended(fn)`：若当前正处于自动操控态，先安全退出操控 -> 执行外部动作 `fn()`（如后续 Round #4 自动放塔/升级/卖塔） -> 结束后按当前战况平滑恢复操控，彻底规避操控机甲时无法操作普通塔的限制。
   - **多策略智能索敌与目标粘滞（Target Acquisition & Stickiness）**：
     - 支持 `targetPriority` / `targetMode`：`"boss_first"`（Boss > 飞行怪 > 进度最前）、`"flying_first"`（优先打击 *Scientist Boss Toilet* 等空中目标）、`"strongest"`（最高 `hp + shield`）、`"closest_to_base"` / `"first"`（防漏怪）、`"nearest"`（最近目标）、`"cluster_aoe"`（计算给定爆炸半径 `aoeRadius` 内覆盖敌人数最多的聚怪核心目标）。
     - 实现目标粘滞（Stickiness）：当前锁定目标仍存活且在合理射程内时保持锁定（除非出现更高优先级的 Boss），防止目标高频跳变导致窄角技能打偏。
   - **增益圈锚点走位与扇形攻击角门控（Leash Positioning & Cone Gate）**：
     - 支持站位模式 `movementMode`：
       - `"stationary"`：原地只转向瞄准目标，绝不乱跑脱离 *DJ Woman* / *Clock* 辅助塔 Buff 圈（默认推荐）；
       - `"leash_chase"`：在不超过锚点最大活动半径 `leashRadius`（默认以该塔初始放置点为圆心）的前提下追击或微调至最佳射程；
       - `"kite"`：对过近敌人保持最小安全距离 `keepMinDistance`。
     - **窄锥角对准门控**：针对带扇形角限制的技能（如 `G-Toilet 5.0` 的 `Combo [15°]`、`Heavy Punch [35°]`，从 `Constants.UnitCatalog` 或自定义配置读取 `range` 与 `coneAngle`），先通过 `Bridge:driveControlledUnit` 更新朝向向量；仅当目标处于技能射程内且当前机甲朝向与目标方向夹角满足 `coneAngle` 时才按下该技能，否则只转向与释放全向/宽角技能，确保大招命中率。
   - **多技能优先级连招与大招保留（Combo Rotation）**：
     - 自动读取可控单位技能列表（按伤害/优先级排序）并独立追踪各槽位 CD。
     - 支持 `saveUltForBoss` 开关（默认冷却 `>= ultCooldownThreshold` 如 `60s` 的终极技能如 `Core` 在普通小怪波保留不用，遇到 Boss 立即倾泻全部火力）。
     - 当受控单位处于 `isStunned` 状态时自动暂停驱动指令，待眩晕解除立即恢复。
     - 派发语义事件：`"controller:pilot_changed"`、`"controller:target_locked"`、`"controller:skill_used"`。

3. **配置扩展、入口集成与离线测试套件**
   - 更新 `src/core/config.lua`：在保留 `unitControl` 与 `skillScheduler` 原有全部默认键的基础上，补充新增配置项默认值（如 `pilotMode = "boss_only"`、`movementMode = "stationary"`、`leashRadius = 80`、`aoeRadius = 120`、`saveUltForBoss = true`、`ultCooldownThreshold = 60`、`chainBufferSec = 0.3` 等）。
   - 更新 `src/init.lua`：升级 `App.Version = "0.3.0"`，实例化并挂载 `App.SkillScheduler` 与 `App.UnitController`；在 `App:start()` 中启动对应托管任务与事件监听，`App:unload()` 时若处于脚本自动操控态则妥善退出清理。
   - 更新 `tests/run_tests.lua`（必要时小幅扩展 `tests/mock_roblox.lua`）：
     1. 波次表达式解析（`"10, 15, 20-25"`）、`waveDelaySec` 与 `oncePerWave` 约束测试；
     2. Boss 多条件组合（Boss 在场 + 血量区间 + 护盾 + 射程内检测）与基地残血紧急触发测试；
     3. `chainGroup`（双 *Ultimate Clockman* 时停链防重叠接力）与塔被眩晕 `isStunned` 跳过释放测试；
     4. 可控单位 `boss_only` 自动上下机闭环与 `withControlSuspended` 让行操作后自动恢复操控测试；
     5. 可控单位 `cluster_aoe` / `flying_first` / `boss_first` 索敌、窄锥角（`15°`）先对准后释放门控、以及 `saveUltForBoss` 大招保留逻辑测试；
     6. `v0.3.0` 单文件 `dist/skibi_defense.lua` 确定性打包与热重载卸载集成测试。

---

## 3. 允许创建/修改的文件路径（Allowed Paths）
仅允许创建或修改以下路径：
- `README.md`
- `src/init.lua`
- `src/core/config.lua`
- `src/game/constants.lua`（如需微调补充可控单位/技能默认元数据）
- `src/modules/skill_scheduler.lua`
- `src/modules/unit_controller.lua`
- `tests/mock_roblox.lua`
- `tests/run_tests.lua`
- `dist/skibi_defense.lua`
- `.handoff/report.md`

---

## 4. 硬约束（Hard Constraints）
1. **绝对禁止触碰 `.mcp-trash/` 目录**。
2. **严格保持 Lua 5.1 + Roblox Luau 双兼容语法**（严禁使用 `+=`、`continue` 或内联类型标注 `: Type`，所有源码与打包产物必须通过 `luac -p` 与 `lua5.1 tests/run_tests.lua`）。
3. **非阻塞调度原则**：`skill_scheduler` 与 `unit_controller` 的单次 `tick()` 必须是无阻塞状态机（严禁在 `tick` 内长时间 `wait` 卡死主扫描或其他规则评估；波次延迟与链式等待一律采用时间戳比较实现）。
4. **确定性打包与报告**：完成后运行 `python3 tools/bundle.py` 更新 `dist/skibi_defense.lua`，覆写 `.handoff/report.md`（首行标注 `Round: #3`），提交并推送至 GitHub `main` 分支。

---

## 5. 验收标准（`done_when`）
- [ ] `src/modules/skill_scheduler.lua` 与 `src/modules/unit_controller.lua` 功能完整，无阻塞式等待，已挂载至 `App.SkillScheduler` 与 `App.UnitController`（`v0.3.0`）。
- [ ] `luac -p` 语法检查零错误，`python3 tools/bundle.py --check` 通过且连续构建 SHA-256 一致。
- [ ] `lua5.1 tests/run_tests.lua` 包含全部历史用例与本轮新增的技能调度、时停链错峰、可控单位上下机/让行/锥角连招用例，且 100% 通过。
- [ ] `.handoff/report.md` 首行标注 `Round: #3` 并已推送至 `origin/main`，未触碰 `.mcp-trash/`。
