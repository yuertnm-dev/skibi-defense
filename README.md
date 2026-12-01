# Skibi Defense Automation Suite

一套模块化、高可靠、易扩展的 **Roblox《Skibi Defense》塔防宏与自动化脚本**，源码严格遵循 **Lua 5.1 + Roblox Luau 双兼容语法**，并支持通过零依赖打包器一键生成单文件发布产物（`dist/skibi_defense.lua`）。

## 核心功能规划

- **核心工程底座（Round #1，已完成）**：执行器环境探测与降级（`getgenv` / 文件系统内存回退 / 纯 Lua JSON）、分级日志与环形缓冲、Pub/Sub 事件总线与 Janitor 生命周期防泄漏、多 Profile 配置持久化（含深合并与损坏恢复）、热重载自动卸载与零依赖单文件打包。
- **战场感知与双通道桥接（Round #2，已完成）**：游戏常量与 Boss/可控单位特征库（`constants`）、大数解析与实时战场快照/空间锥角查询/差分事件流（`state_scanner`）、Remote 优先 + 按键回退双通道执行器、操控态安全守卫与可还原的轻量 Remote 嗅探器（`action_bridge`）。
- **技能调度与可控单位 AI（Round #3，已完成）**：多维条件精细化技能调度与控制链错峰防重叠（`skill_scheduler`）、可操控单位自动上下机/多策略索敌/锚点走位/窄锥角门控连招与无感让行挂起恢复（`unit_controller`）。
- **智能宏与全自动挂机（Round #4，已完成）**：双源塔防宏录制与地图相对坐标自适应回放、可控单位无感让行联动、无宏智能经济运营（`macro_engine`），以及全自动选图/智能跳波保护/自动重开跨局重置/Anti-AFK/Low-GFX 压制还原与战报 Webhook（`match_automation`）。
- **交互式悬浮 UI（Round #5，规划中）**：多标签页悬浮控制面板、预设联动与实时日志调试控制台。

## 目录结构

```text
skibi-defense/
├── .handoff/
│   ├── brief.md                  # 总指挥派单指令
│   └── report.md                 # 完工验收报告
├── tools/
│   └── bundle.py                 # 零依赖 Python 3 单文件打包器（src/ -> dist/skibi_defense.lua）
├── src/
│   ├── init.lua                  # 入口引导、PlaceId 校验、防重复注入与热重载卸载
│   ├── core/
│   │   ├── env.lua               # 执行器环境兼容层、能力探测、内存 FS 降级与纯 Lua JSON
│   │   ├── logger.lua            # 四级日志过滤、固定容量环形缓冲与实时订阅
│   │   ├── event_bus.lua         # Pub/Sub 事件总线与 Janitor 资源/协程托管
│   │   └── config.lua            # 默认 Schema、深合并、多 Profile 持久化与损坏恢复
│   ├── game/
│   │   ├── constants.lua         # PlaceId、键位、目标优先级循环、Boss/单位特征库与路径表
│   │   ├── state_scanner.lua     # 大数解析、实时战场快照、空间锥角查询与差分事件派发
│   │   └── action_bridge.lua     # Remote 优先 + 输入回退双通道、操控守卫与轻量嗅探器
│   └── modules/
│       ├── skill_scheduler.lua   # 多维条件技能调度、波次表达式解析、链式错峰锁与预设模板
│       ├── unit_controller.lua   # 可控单位自动上下机、多策略索敌、锚点走位、窄锥角门控与让行挂起
│       ├── macro_engine.lua      # 塔防宏录制/JSON 持久化、相对锚点自适应回放与智能经济运营
│       └── match_automation.lua  # 自动投票、智能跳波保护、自动重开重置、Anti-AFK、Low-GFX 与战报 Webhook
├── tests/
│   ├── mock_roblox.lua           # 离线 Roblox 模拟环境（Signal/Task/FS/getgenv）
│   └── run_tests.lua             # 离线自动化单元测试套件（源码 + 打包产物）
└── dist/
    └── skibi_defense.lua         # 自动生成的单文件发布产物
```

## 常用命令

### 1. 依赖与循环引用校验

```bash
python3 tools/bundle.py --check
```

### 2. 打包单文件发布产物

```bash
python3 tools/bundle.py
```

产物将确定性输出至 `dist/skibi_defense.lua`（请勿手工编辑 `dist/`，始终修改 `src/` 后重新打包）。

### 3. 运行离线单元测试

需要本地安装 Lua 5.1 / LuaJIT（例如 Termux 可执行 `pkg install lua51`）：

```bash
lua5.1 tests/run_tests.lua
```

## 语法与开发约束

- 所有 `.lua` 源码须保持 **Lua 5.1 与 Roblox Luau 双兼容**：禁止使用 `+=`、`continue` 或内联类型标注（`: string`），类型说明统一采用 `--- @param` / `--- @return` 注释。
- 模块间依赖统一通过 `Import("core/env")` 声明，便于 `tools/bundle.py` 进行静态缺失引用与循环依赖检查。
