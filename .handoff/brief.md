Round: #2

# Round #2 任务单：《Skibi Defense》战场状态感知器与双通道交互桥接层

> **Round #1 验收结论：通过（PASS）**  
> 核心 4 模块、确定性打包器 `tools/bundle.py` 与 9 组 Lua 5.1 离线单元测试均高质量达标。本轮进入游戏接入核心层开发。

---

## 1. 背景与目标
本轮（Round #2）聚焦于构建 **`src/game/` 游戏适配与桥接层**，将《Skibi Defense》的实时战场数据（波次、大数金钱、基地血量、友方单位/可控单位、普通怪与特殊飞行/护盾 Boss）转化为干净的结构化快照与事件流，并实现**「Remote 优先 + 原生快捷键/UI 点击自动回退」**的双通道交互执行器与轻量 Remote 嗅探器，为 Round #3 的技能调度引擎和可控单位自动战斗提供统一接口。

---

## 2. 任务列表（Tasks）

1. **游戏特征库与常量字典（`src/game/constants.lua`）**
   - **PlaceIds**：整合《Skibi Defense》已知 PlaceId（含 `14279693118`、`15444929588`、`15860930970` 等），供 `src/init.lua` 直接引用。
   - **原生键位与目标优先级枚举**：
     - 选塔栏快捷键：`1`–`9`, `0`（槽位 1–10）；操作键：`E`（升级）、`X`（出售）、`Q`（循环切换目标优先级）、`R`（放置旋转）、`Z`（暂停）。
     - 目标优先级标准循环序：`{"First", "Last", "Strongest", "Weakest", "Closest"}`（提供大小写不敏感归一化函数与计算从 `current` 切到 `target` 所需按 `Q` 次数的辅助函数）。
   - **Boss 特征库（`BossCatalog`）与启发式规则**：
     - 收录《Skibi Defense》典型 Boss 元数据（如 `Scientist Boss Toilet` [飞行/离轨全图游走/眩晕塔]、`A Familiar Face` [高护盾/无视抗性眩晕激光]、`G-Toilet` / `G-Man`、`Astro Juggernaut` / `CORRUPTED JUGGERNAUT`、`Upgraded Controlled Speaker Titan`、`Jeffrey`、`Corrupted` 等）。
     - 定义通用判定配置：Boss 关键词匹配列表、默认 Boss 最小最大血量阈值（`defaultBossHpThreshold`，如 `50000000`）、飞行高度判定阈值。
   - **重点单位与可控单位特征库（`UnitCatalog`）**：
     - 收录典型**可操控单位（Controllable Units）**元数据及已知技能射程/冷却/扇形角参考值（如 `Upgraded DJ Toilet Mech`、`G-Toilet 5.0` [Core 999m/100s, Heavy Punch 35°/25s, Combo 15°/10s, Laser 0.4s]、`Upgraded Colossal TV Guy` / `Astro Upgraded Titan TV Man`、`Upgraded Speaker Mech` 等）。
     - 收录典型**主动技能/控制/经济单位**分类标签（如 `Ultimate Clockman` -> `chainGroup = "timestop"`、`Clock Girl` -> `chainGroup = "slow"`、`Dancing Camera` / `Timer Clockman` -> `role = "economy"`、`DJ Woman` / `Secret Agent` -> `role = "support"`）。
   - **实例树与 Remote 候选路径表**：集中管理 `Workspace` 友方塔容器名候选（`Towers`/`Units`/`PlacedTowers`）、敌人容器名候选（`Enemies`/`Mobs`/`Toilets`）、HUD 路径候选及 `ReplicatedStorage` 常见 Remote 命名候选，便于游戏更新时一处调整。

2. **战场实时状态感知器（`src/game/state_scanner.lua`）**
   - **大数缩写解析器 `parseNumberText(raw)`**：精准解析《Skibi Defense》局内常见数值文本（如 `"$1,250"`、`"$1.5M"`、`"$3.25B"`、`"205K"`、`"Wave 15/30"`、纯数字等；支持 `K`/`M`/`B`/`T` 后缀与正负号，非法文本安全返回 `nil`）。
   - **结构化快照扫描 `scan()` / `getSnapshot()`**：
     - 对局信息：`inMatch`、`wave`、`maxWave`、`waveElapsed`（本波已持续秒数，基于波次切换时间自动计时）、`cash`、`credits`、`baseHp`、`maxBaseHp`、`towerCount`、`maxTowers`、`gameSpeed`、`isPaused`、`matchResult`（`"ongoing"` | `"victory"` | `"defeat"`）。
     - 友方塔列表 `towers`：`{ id, name, owner, isOwnedByLocal, position, level, maxLevel, upgradeCost, sellValue, targetPriority, isControllable, isControlled, isStunned, chainGroup, role, abilities, instance }`（同时通过 `UnitCatalog` 与实例 Attribute/子节点动态判定 `isControllable`、`isControlled`、`isStunned`）。
     - 敌方列表 `enemies` 与 `activeBosses`：`{ id, name, position, hp, maxHp, shield, isBoss, isFlying, speed, pathProgress, distanceToBase, instance }`。
   - **空间与战术查询 API**：
     - `getMyTowers(filterFn)`、`getControllableTowers()`、`getControlledTower()`
     - `getEnemiesInRange(originPos, range, forwardDir, coneAngleDeg)`：支持纯球形距离过滤，以及传入朝向向量与扇形全角（如 `15` 度或 `35` 度）时做点积锥角过滤（供可控单位技能精准判定）。
     - `getMapAnchor()`：提取当前地图参考原点（CFrame/Position），供后续宏系统做相对坐标换算。
   - **状态差分事件派发（通过 `EventBus`，仅在状态真正变化时触发，防刷屏）**：
     - `"game:wave_changed"` (`{ oldWave, newWave, timestamp }`)
     - `"game:boss_spawned"` (`{ boss, wave }`) / `"game:boss_defeated"` (`{ bossId, name, wave }`)
     - `"game:control_changed"` (`{ previousId, currentTower }`)
     - `"game:tower_stunned"` (`{ tower }`)
     - `"game:match_ended"` (`{ result, wave }`)

3. **双通道游戏交互桥接层与轻量嗅探器（`src/game/action_bridge.lua`）**
   - **通道自动探测与自定义绑定**：
     - 自动在 `ReplicatedStorage` 中按候选名探测 RemoteEvent / RemoteFunction，同时提供 `bindRemote(actionName, remoteInstanceOrPath, argBuilderFn)` 允许用户或后续配置直接覆盖绑定。
     - 当对应动作无可用 Remote 或调用返回失败时，自动降级至键盘/UI 模拟通道（封装 `Env` 探测到的 `VirtualInputManager` 按键、鼠标点击与 `firesignal` 按钮触发）。
   - **动作节流器（Rate Limiter）**：内置最小动作间隔保护（可配置，如默认 `0.08s`），防止高频发包导致服务器丢包或踢出。
   - **核心动作 API（统一返回 `ok, dataOrErr`）**：
     - `placeTower(slotIndexOrUnitName, worldPosition, rotationStep)`
     - `upgradeTower(towerOrId)`
     - `sellTower(towerOrId)`
     - `setTargetPriority(towerOrId, targetPriority)`（快捷键回退模式下，结合 `Constants` 优先级循环序自动按对应次数的 `Q`）
     - `useAbility(towerOrId, abilityNameOrIndex, extraTarget)`
     - `enterUnitControl(towerOrId)` / `exitUnitControl(towerOrId)`：**必须包含操控态安全守卫（Control State Guard）**——若当前已在操控另一台单位，先安全退出再进入新单位；退出后校验状态，针对《Skibi Defense》偶发的退出操控卡选塔问题提供兜底取消选中/重置信号。
     - `driveControlledUnit(towerOrId, opts)`：支持朝目标点转向/移动与触发可控单位技能槽位（按键或 Remote）。
     - 对局控制：`skipWave()`、`setGameSpeed(speed)`、`voteMap(mapName)`、`voteDifficulty(difficulty)`、`replayMatch()`、`returnToLobby()`。
   - **轻量 Remote 嗅探器（Remote Sniffer Lite）**：
     - 提供 `startSniffer(maxLogs)`、`stopSniffer()`、`getSnifferLogs()`、`clearSnifferLogs()`。
     - 当 `Env.Capabilities.hookmetamethod` 为真时拦截记录最近 N 条（默认 100 条）发往服务端 Remote 的名称、完整路径与安全序列化后的参数摘要；环境不支持时优雅返回 `false, "hookmetamethod not supported"`；在 `stopSniffer()` 或 `destroy()` 时**必须完整还原原始 metamethod**。

4. **入口组装、配置更新与离线单元测试**
   - 更新 `src/core/config.lua`：在不破坏已有键的前提下，为 `DEFAULT_SCHEMA` 补充合理的扫描与桥接子配置（如 `scanner = { interval = 0.25, bossHpThreshold = 50000000 }`、`bridge = { actionCooldown = 0.08, preferRemote = true, customRemotes = {} }`）。
   - 更新 `src/init.lua`：`App.Version = "0.2.0"`，引用 `Constants.SupportedPlaceIds`，初始化 `app.Constants`、`app.Scanner`、`app.Bridge`；`app:start()` 启动托管在 `EventBus` 上的定时扫描循环，`app:unload()` 确保扫描循环与嗅探器完全停止并清理。
   - 更新 `tests/mock_roblox.lua` 与 `tests/run_tests.lua`：
     - 在离线 Mock 中补充轻量 `Vector3` / `CFrame`（位置、距离、`Unit`、`Dot`）、模拟 `Workspace`（含 Towers/Enemies 实例及 Attributes/数值子节点）、`ReplicatedStorage` Remotes、`PlayerGui` HUD 文本、`VirtualInputManager` 按键记录及模拟 `hookmetamethod`。
     - 新增测试覆盖：
       1. `parseNumberText` 各类货币/大数缩写（`K`/`M`/`B`/`T`、逗号、波次格式）边界测试；
       2. `StateScanner` 战场快照提取、Boss 多维识别（名字库 + 血量阈值 + 飞行标记）、波次/Boss 差分事件去重触发；
       3. `getEnemiesInRange` 球形距离与扇形攻击锥角（`15°`/`35°`）几何过滤准确性；
       4. `ActionBridge` 的 Remote 通道调用、无 Remote 时回退 `VirtualInputManager`（含 `Q` 键精确步数切换目标优先级）、动作节流冷却与可控单位切换安全守卫；
       5. Remote Sniffer 捕获记录与 `unload()` 时 metamethod 干净还原；
       6. 重新运行 `python3 tools/bundle.py` 构建最新 `dist/skibi_defense.lua` 并通过单文件集成测试。

---

## 3. 允许创建/修改的文件路径（Allowed Paths）
仅允许创建或修改以下路径：
- `README.md`
- `src/init.lua`
- `src/core/config.lua`
- `src/game/constants.lua`
- `src/game/state_scanner.lua`
- `src/game/action_bridge.lua`
- `tests/mock_roblox.lua`
- `tests/run_tests.lua`
- `dist/skibi_defense.lua`
- `.handoff/report.md`

---

## 4. 硬约束（Hard Constraints）
1. **绝对禁止触碰 `.mcp-trash/` 目录**。
2. **严格保持 Lua 5.1 + Roblox Luau 双兼容语法**（严禁使用 `+=`、`continue` 或内联类型标注 `: Type`，所有代码必须能通过 `luac -p` 与 `lua5.1 tests/run_tests.lua`）。
3. **Hook 安全还原原则**：`action_bridge.lua` 中的嗅探器若使用了 `hookmetamethod`，必须在 `stopSniffer()` / `App:unload()` 时 100% 恢复原函数指针，严禁多次热重载叠加多层 Hook 包装。
4. **确定性重新打包**：源码修改完成后必须运行 `python3 tools/bundle.py` 刷新 `dist/skibi_defense.lua` 并确认 `--check` 通过。
5. **完工报告要求**：完成后覆写 `.handoff/report.md`，顶部第一行标注 `Round: #2`，附变更摘要、构建与单元测试实测输出，随后 `git commit` + `git push`。

---

## 5. 验收标准（`done_when`）
- [ ] `src/game/constants.lua`、`state_scanner.lua`、`action_bridge.lua` 实现完整，并与 `src/init.lua`（`v0.2.0`）及 `src/core/config.lua` 无缝集成。
- [ ] `luac -p` 语法校验零报错，`python3 tools/bundle.py --check` 及重新打包生成的 `dist/skibi_defense.lua` 确定性一致。
- [ ] `lua5.1 tests/run_tests.lua` 全部历史用例与 Round #2 新增用例 100% 通过。
- [ ] `.handoff/report.md` 顶部标注 `Round: #2` 并推送至 GitHub `main` 分支，仓库工作区干净且未触碰 `.mcp-trash/`。
