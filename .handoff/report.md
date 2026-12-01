Round: #1

# Round #1 完工报告：项目工程骨架、核心基础模块与打包/测试底座

## 1. 本轮变更文件清单

全部变更严格限定于 `.handoff/brief.md` 允许路径内：

- `README.md` — 项目定位、Round #1–#5 功能规划、目录结构、打包与本地测试命令及双兼容语法约束说明。
- `tools/bundle.py` — 零依赖 Python 3 单文件打包器（支持 `--check` 校验缺失模块与 3-color DFS 循环依赖、按字母序确定性合并 `src/` 至 `dist/skibi_defense.lua` 并附带版本与源码 SHA-256 摘要）。
- `src/core/env.lua` — 执行器环境兼容层：`getgenv()`/`_G` 全局单例读写、安全 `GetService`/`GetPlaceId`、`Env.Capabilities` 能力探测（含 `VirtualInputManager`/`VirtualUser`/`firesignal`/`hookmetamethod`）、`Env.Task` 兼容调度、`SkibiDefense/` 文件系统封装与内存虚拟存储降级、以及 `HttpService` 优先 + 纯 Lua 5.1/Luau JSON 编解码回退。
- `src/core/logger.lua` — `DEBUG`/`INFO`/`WARN`/`ERROR` 四级日志过滤、固定容量环形缓冲（默认 200 条）、异常隔离的实时订阅回调与格式化输出。
- `src/core/event_bus.lua` — 轻量 Pub/Sub 事件总线（`on`/`once`/`off`/`emit`）与集成 `Janitor` 资源托管器（统一管理 `RBXScriptConnection`、托管后台循环 `startLoop` 与自定义清理函数，支持幂等 LIFO `destroy()`）。
- `src/core/config.lua` — 完整默认配置 Schema（预留 `general`/`unitControl`/`skillScheduler`/`macro`/`automation`/`ui` 六大命名空间）、递归深合并（`deepMerge`）、点路径 `get`/`set` 与变更事件通知、多 Profile 读写/列举/删除（保护 `default`）及损坏 JSON 容错恢复。
- `src/init.lua` — 入口引导（`App.Version = "0.1.0"`）、`PlaceId` 校验与 `devMode` 跳过机制、防重复注入与旧实例自动 `unload()`、串联初始化 `env -> logger -> event_bus -> config` 并挂载至 `getgenv().__SKIBI_DEFENSE_INSTANCE`。
- `tests/mock_roblox.lua` — 离线 Roblox 模拟环境（`RBXScriptSignal`/`Connection`、可步进确定性 `task` 调度器、`getgenv`、可选执行器文件系统 Mock 与 `src/` 模块加载器）。
- `tests/run_tests.lua` — 离线自动化单元测试套件（共 9 组测试，覆盖核心 4 模块与 `dist/skibi_defense.lua` 单文件独立加载、热重载自动卸载及 `PlaceId` 严格校验）。
- `dist/skibi_defense.lua` — 由 `python3 tools/bundle.py` 生成的初始单文件发布产物。
- `.handoff/report.md` — 本轮完工报告。

## 2. 构建与测试验证输出摘要

### 2.1 打包校验、构建与确定性验证
```text
$ python3 tools/bundle.py --check
[bundle] CHECK OK: 5 modules validated (entry=init, version=0.1.0, sha256=c669037ef803)

$ python3 tools/bundle.py
[bundle] Built dist/skibi_defense.lua (5 modules, 80070 bytes, version=0.1.0, sha256=c669037ef803)

# 连续两次打包产物 SHA-256 完全一致：
901b0d8176dd21566fc2cad8520e7be87f1a55e154e064573b7926bb49260efd == 901b0d8176dd21566fc2cad8520e7be87f1a55e154e064573b7926bb49260efd
```

### 2.2 Lua 5.1 语法检查与离线单元测试（Lua 5.1.5）
```text
$ luac -p src/core/env.lua src/core/logger.lua src/core/event_bus.lua src/core/config.lua src/init.lua dist/skibi_defense.lua
(exit code 0)

$ lua5.1 tests/run_tests.lua
[PASS] env: memory filesystem fallback CRUD & path traversal protection
[PASS] env: delegates to executor filesystem when available
[PASS] env: pure Lua JSON encode/decode round-trip & malformed error handling
[PASS] logger: level filtering, ring buffer capacity & subscriber isolation
[PASS] event_bus: on, once, off, emit & safe mutation during emit
[PASS] event_bus: destroy disconnects Roblox connections, stops loops & runs LIFO cleanups
[PASS] config: deep merge, dot-path get/set, profile persistence & corrupt JSON recovery
[PASS] dist/skibi_defense.lua: standalone load, startup & re-execute auto-unload
[PASS] init: PlaceId strict check rejects unknown place unless devMode enabled

Test Summary: 9/9 passed, 0 failed
```

## 3. 已知注意事项（供后续轮次参考）

1. **模块依赖约定**：`src/` 下各模块通过 `Import("core/env")` 形式相互引用；在打包产物 `dist/skibi_defense.lua` 中 `Import` 为闭包局部参数（零全局污染），在离线单元测试中由 `tests/mock_roblox.lua` 的 `MockRoblox.createImport("src")` 提供。
2. **PlaceId 列表**：`src/init.lua` 中 `App.SupportedPlaceIds` 预置了大厅与对局 PlaceId 映射；默认采用兼容模式（仅当开启 `strictPlaceCheck = true` 且未启用 `devMode` 时拒绝未知 PlaceId），Round #2 可按实测子场景 PlaceId 直接扩展该表。
3. **测试环境说明**：本机 Termux 环境已安装 `lua51`（Lua 5.1.5），后续轮次可直接复用 `lua5.1 tests/run_tests.lua` 进行离线回归验证。
