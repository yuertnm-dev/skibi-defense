Round: #1

# Round #1 任务单：项目工程骨架、核心基础模块与打包/测试底座

## 1. 背景与目标
本项目旨在从零构建一套模块化、高可靠、易扩展的 **Roblox《Skibi Defense》塔防宏与自动化脚本**（支持可操控单位自动战斗、多条件精细化技能调度、宏录制回放与全自动挂机刷图）。

本轮（Round #1）的目标是搭建**项目基础骨架、执行器环境兼容层、事件与生命周期管理、配置持久化系统、零依赖单文件打包器（Bundler）以及离线单元测试底座**，为后续游戏桥接与业务模块提供稳固的地基。

---

## 2. 任务列表（Tasks）

1. **项目说明文档（`README.md`）**
   - 简要说明项目定位、核心功能规划（可控单位自动战斗、精细化技能调度、智能宏系统、全自动刷图）、目录结构、打包命令（`python3 tools/bundle.py`）与本地测试命令。

2. **零依赖单文件打包器（`tools/bundle.py`）**
   - 仅使用 Python 3 标准库编写，将 `src/` 下的模块化 Lua 文件打包合并为单文件 `dist/skibi_defense.lua`（便于在 Roblox 执行器中一键执行或通过 GitHub Raw `loadstring` 加载）。
   - 模块加载规范：源码内部统一通过自定义模块加载器（如 `Import("core/env")` 或标准 `require` 映射表）组织依赖；打包器需自动嵌入模块注册表并以 `src/init.lua` 作为启动入口。
   - 支持 `--check` 或默认构建时校验所有待打包模块是否存在缺失引用、循环依赖报错提示，并在生成产物顶部附上自动生成声明与版本/构建信息。

3. **执行器环境兼容与降级层（`src/core/env.lua`）**
   - 统一封装 Roblox 执行器特有 API 与标准服务访问，提供安全探测与降级（Fallback）能力，杜绝因不同执行器缺失某个 API 而直接崩溃：
     - 全局单例空间：`getgenv()`（无则降级为 `_G`），提供防重复加载锁与旧实例安全卸载钩子（`getgenv().__SKIBI_DEFENSE_INSTANCE`）。
     - 文件系统封装：`isfolder` / `makefolder` / `isfile` / `readfile` / `writefile` / `delfile` / `listfiles`（根目录固定为 `SkibiDefense/`，若执行器不支持文件读写则自动降级为内存虚拟存储并记录告警）。
     - JSON 编解码：优先使用 Roblox `HttpService:JSONEncode` / `JSONDecode`，并在离线测试或极端环境下提供轻量 Lua 纯算法 JSON 编解码回退（支持 object/array/string/number/boolean/nil）。
     - 输入与挂机兼容接口占位：安全探测 `VirtualInputManager` / `VirtualUser` / `firesignal` / `hookmetamethod` 能力标志位（`Env.Capabilities` 表），供上层模块查询。

4. **分级日志与环形缓冲（`src/core/logger.lua`）**
   - 支持 `DEBUG`、`INFO`、`WARN`、`ERROR` 四个级别与最低输出级别过滤。
   - 内置固定容量环形缓冲区（默认保留最近 200 条结构化日志 `{ time, level, tag, message }`），支持注册订阅回调（供后续 UI 控制台实时刷新）及格式化输出。

5. **轻量事件总线与生命周期管理（`src/core/event_bus.lua`）**
   - 实现发布/订阅（`on`、`once`、`emit`、`off`）。
   - 实现统一资源托管器（`Janitor` / `Maid` 能力）：集中托管 Roblox `RBXScriptConnection`、定时循环协程/任务与自定义清理函数；调用 `destroy()` 时一键断开所有连接并停止后台循环，确保脚本支持热重载（Re-execute 时干净卸载旧实例，无残留协程双倍触发）。

6. **配置与预设管理系统（`src/core/config.lua`）**
   - 定义完整的默认配置 Schema（预留后续轮次所需字段命名空间：`general`、`unitControl`、`skillScheduler`、`macro`、`automation`、`ui`），支持默认值深合并（Deep Merge，防止旧版存档缺少新字段报错）。
   - 支持多套 Profile（如 `default`、自定义方案）：`loadProfile(name)`、`saveProfile(name)`、`deleteProfile(name)`、`listProfiles()`、`get(path)`、`set(path, value)`（触发变更事件并支持可选自动保存）。

7. **主入口引导文件（`src/init.lua`）**
   - 检查 `PlaceId`（《Skibi Defense》主游戏/副本环境兼容，支持开发调试模式跳过强校验）。
   - 若检测到已有运行中的旧实例（`getgenv().__SKIBI_DEFENSE_INSTANCE`），先调用旧实例 `unload()` 完成干净清理，再初始化新实例。
   - 串联初始化 `env` -> `logger` -> `event_bus` -> `config`，暴露统一的 `App` 对象接口（`App:start()`、`App:unload()`、`App.Version = "0.1.0"`）并挂载到全局，同时执行一次打包产出初始 `dist/skibi_defense.lua`。

8. **离线 Mock 与自动化测试套件（`tests/mock_roblox.lua`、`tests/run_tests.lua`）**
   - 构建轻量离线 Roblox 模拟环境，使用本地 Lua 解释器（若环境未安装 `lua`/`luau`，可同时在 `tools/` 或测试入口中兼容校验，但源码必须遵循 **Lua 5.1 语法子集**——即同时 100% 兼容 Roblox Luau 与标准 Lua 5.1/LuaJIT，**禁止使用 `: Type` 内联类型标注、`+=` 复合赋值、`continue` 关键字**，类型说明统一使用 `--- @param` 注释）。
   - 测试用例覆盖：
     1. `env` 内存文件系统降级与纯 Lua JSON 编解码往返一致性；
     2. `logger` 级别过滤与环形缓冲区容量裁剪；
     3. `event_bus` 的 `on/once/emit` 与 `destroy()` 连接/任务清理；
     4. `config` 默认值深合并、路径读写（`get/set`）、Profile 保存加载与损坏 JSON 容错恢复；
     5. `dist/skibi_defense.lua` 打包产物的单文件独立加载、启动与重复加载自动 `unload` 验证。

---

## 3. 允许创建/修改的文件路径（Allowed Paths）
仅允许创建或修改以下路径（严禁在此范围外随意新建杂散文件）：
- `README.md`
- `tools/bundle.py`
- `src/init.lua`
- `src/core/env.lua`
- `src/core/logger.lua`
- `src/core/event_bus.lua`
- `src/core/config.lua`
- `tests/mock_roblox.lua`
- `tests/run_tests.lua`
- `dist/skibi_defense.lua`
- `.handoff/report.md`

---

## 4. 硬约束（Hard Constraints）
1. **绝对禁止触碰 `.mcp-trash/` 目录**（禁止读取、修改、删除或 `git add` 该目录任何内容）。
2. **语法强兼容约束**：所有 `.lua` 文件必须严格保持 **Lua 5.1 + Roblox Luau 双兼容语法**（不使用 `+=`、`continue` 或内联类型语法 `: string`），确保既能在任意 Roblox 执行器原生运行，也能在本地标准 Lua 5.1 / LuaJIT / Luau 下直接跑通测试。
3. **零外部依赖打包**：`tools/bundle.py` 只能使用 Python 3 标准库，且打包过程必须是确定性的（同一源码重复运行生成的结构一致，无随机乱序）。
4. **防崩溃与幂等性**：重复执行 `dist/skibi_defense.lua` 时必须先干净卸载上一个实例，不得出现协程泄漏或事件重复绑定。
5. **完工报告要求**：完成编码、打包与自测后，必须覆写 `.handoff/report.md`，顶部第一行标注 `Round: #1`，写明本轮变更文件清单、打包与测试命令的实际输出摘要、以及已知注意事项，随后提交并推送到 GitHub `main` 分支。

---

## 5. 验收标准（`done_when`）
- [ ] 所有允许路径内的核心模块均已实现，代码职责清晰、无硬编码死循环、无语法错误。
- [ ] 运行 `python3 tools/bundle.py` 退出码为 `0`，成功生成最新的 `dist/skibi_defense.lua`，且单文件内无未解析的模块路径。
- [ ] 运行离线测试套件（`tests/run_tests.lua`，在模拟环境下分别测试源码模块与打包后的 `dist/skibi_defense.lua`）全部断言 100% 通过。
- [ ] `.handoff/report.md` 顶部标注 `Round: #1` 并附带真实测试与构建验证记录，所有变更已 `git commit` 并 `git push`（且仓库中未混入任何 `.mcp-trash/` 或临时垃圾文件）。
