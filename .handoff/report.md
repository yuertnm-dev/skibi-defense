Round: #2

# Round #2 完工报告：《Skibi Defense》战场状态感知器与双通道交互桥接层

## 1. 本轮变更文件清单

全部变更严格限定于 `.handoff/brief.md` 允许路径内：

- `src/game/constants.lua` — 游戏特征库与常量字典：整合 `SupportedPlaceIds`（含 `14279693118`、`15444929588`、`15860930970`）、原生键位表、目标优先级标准循环序（`First` -> `Last` -> `Strongest` -> `Weakest` -> `Closest`）与归一化/精确按 `Q` 步数计算、`BossCatalog`（收录 `Scientist Boss Toilet`、`A Familiar Face`、`G-Toilet`、`Astro Juggernaut`/`CORRUPTED JUGGERNAUT`、`Upgraded Controlled Speaker Titan`、`Jeffrey`、`Corrupted` 等）与 Boss 关键词/血量/飞行阈值配置、`UnitCatalog`（含 `G-Toilet 5.0`、`Upgraded DJ Toilet Mech`、`Upgraded Colossal TV Guy`、`Upgraded Speaker Mech` 等可控单位技能射程/冷却/锥角，及 `Ultimate Clockman`/`Clock Girl`/`Dancing Camera`/`Timer Clockman`/`DJ Woman`/`Secret Agent` 角色与联动组标签）、实例树与 Remote 候选路径表。
- `src/game/state_scanner.lua` — 战场实时状态感知器：实现 `parseNumberText` / `parseFractionText`（兼容 `$`、逗号、`K`/`M`/`B`/`T` 后缀、正负号与 `Wave X/Y`）、`scan()`/`getSnapshot()` 结构化快照（对局信息、波次计时 `waveElapsed`、友方塔、敌方与多维判定 Boss/飞行单位）、空间与战术查询 API（`getMyTowers`、`getControllableTowers`、`getControlledTower`、`getEnemiesInRange` 球形与 15°/35° 攻击锥角过滤、`getMapAnchor`）、以及防刷屏的状态差分事件派发（`game:wave_changed`、`game:boss_spawned`、`game:boss_defeated`、`game:control_changed`、`game:tower_stunned`、`game:match_ended`）。
- `src/game/action_bridge.lua` — 双通道交互桥接层与轻量嗅探器：自动扫描 `ReplicatedStorage` Remote 并支持 `bindRemote` 自定义覆盖、无 Remote 时自动回退 `VirtualInputManager`/`firesignal`（含按精确步数敲 `Q` 切目标优先级）、可配置动作节流冷却（默认 `0.08s`）、全套塔防与对局控制 API、可控单位**操控态安全守卫**（切控前自动安全退出旧单位 + 退出后兜底取消选中防卡选塔）、以及可 100% 还原原 `__namecall` 指针的 Remote Sniffer Lite（`startSniffer`/`stopSniffer`/`getSnifferLogs`/`clearSnifferLogs`）。
- `src/core/config.lua` — 在保留全部已有字段前提下补充 `scanner`（`interval`、`bossHpThreshold`）与 `bridge`（`actionCooldown`、`preferRemote`、`customRemotes`）默认配置项。
- `src/init.lua` — 升级至 `App.Version = "0.2.0"`，接入 `Constants.SupportedPlaceIds`，初始化并暴露 `App.Constants`、`App.Scanner`、`App.Bridge`；`App:start()` 启动托管在 `EventBus` 的定时扫描循环，`App:unload()` 确保停止扫描循环并调用 `Bridge:destroy()` 还原嗅探器 Hook。
- `tests/mock_roblox.lua` — 扩充离线 Roblox 模拟环境：新增轻量 `Vector3`/`CFrame`、通用实例树（含 `Attributes`/`FindFirstChild`/`GetDescendants`/`GetFullName`）、`Workspace`/`ReplicatedStorage`/`Players`/`PlayerGui` HUD、按键记录型 `VirtualInputManager` 以及可验证函数指针还原的 `hookmetamethod`/`getnamecallmethod` Mock。
- `tests/run_tests.lua` — 扩充至 16 组离线单元测试（保留 Round #1 全部用例并新增 Round #2 常量、大数解析、快照/Boss/差分事件去重、锥角几何过滤、双通道回退/节流/操控守卫、嗅探器捕获与 Hook 还原、以及 `v0.2.0` 单文件热重载集成测试）。
- `README.md` — 更新 Round #2 完成状态与 `src/game/` 目录说明。
- `dist/skibi_defense.lua` — 重新确定性打包生成的 `v0.2.0` 单文件产物（8 个模块）。
- `.handoff/report.md` — 本轮完工报告。

## 2. 构建与测试验证输出摘要

### 2.1 语法检查、打包校验与确定性验证
```text
$ luac -p src/init.lua src/core/*.lua src/game/*.lua tests/*.lua dist/skibi_defense.lua
(exit code 0)

$ python3 tools/bundle.py --check
[bundle] CHECK OK: 8 modules validated (entry=init, version=0.2.0, sha256=b4ad9178bd57)

$ python3 tools/bundle.py
[bundle] Built dist/skibi_defense.lua (8 modules, 170821 bytes, version=0.2.0, sha256=b4ad9178bd57)

# 连续两次打包产物 SHA-256 完全一致：
f7e97724e478f153c9f8a641d92798203550a3e5f605f03ffe42d03302b4e694 == f7e97724e478f153c9f8a641d92798203550a3e5f605f03ffe42d03302b4e694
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
[PASS] dist/skibi_defense.lua: v0.2.0 standalone load, scanner loop, sniffer restore & re-execute auto-unload
[PASS] init: PlaceId strict check rejects unknown place unless devMode enabled

Test Summary: 16/16 passed, 0 failed
```

## 3. 已知注意事项（供 Round #3 参考）

1. **技能与可控单位接口就绪**：`StateScanner:getControllableTowers()`、`StateScanner:getControlledTower()`、`StateScanner:getEnemiesInRange(origin, range, forwardDir, coneAngleDeg)` 与 `ActionBridge:useAbility` / `enterUnitControl` / `exitUnitControl` / `driveControlledUnit` 已全部暴露在 `App.Scanner` 与 `App.Bridge` 上，Round #3 的技能调度器与可控单位 AI 可直接消费。
2. **自定义 Remote 覆盖**：若游戏实测 Remote 名称与候选表不同，可通过 `config:set("bridge.customRemotes.<action>", "Remotes/ActualName")` 或运行时 `App.Bridge:bindRemote(actionName, remoteOrPath, argBuilderFn)` 热覆盖，并可开启 `App.Bridge:startSniffer()` 在局内抓取真实参数签名。
