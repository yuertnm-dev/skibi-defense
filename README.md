# Skibi Defense Automation Suite (v1.0.0)

一套零外部运行时依赖、双端自适应（PC 键鼠 + 手机触控）、严格遵循 **Lua 5.1 + Roblox Luau 双兼容语法** 的 **Roblox《Skibi Defense》塔防自动化与宏脚本套件**。所有源码均可经由零依赖打包器确定性编译为单文件发布产物 `dist/skibi_defense.lua`。

---

## 一键执行方式

在 Roblox 执行器中直接运行：

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/yuertnm-dev/skibi-defense/main/dist/skibi_defense.lua"))()
```

### 可选启动参数（`__SKIBI_DEFENSE_BOOT_OPTS`）

在执行主脚本前通过 `getgenv()`（或 `_G`）注入启动选项：

```lua
getgenv().__SKIBI_DEFENSE_BOOT_OPTS = {
    profile = "default",      -- 初始加载的 Profile 方案名
    headless = false,         -- 设为 true 时跳过挂载 GUI，仅后台运行核心模块
    logLevel = "INFO",        -- 日志级别: DEBUG / INFO / WARN / ERROR
    silent = false,           -- 设为 true 时关闭控制台 print 输出
    devMode = false,          -- 设为 true 时跳过 PlaceId 严格校验
    strictPlaceCheck = false, -- 设为 true 时仅允许内置已知 PlaceId 运行
}
```

> **快捷键与手机端操作**：PC 端按 **`RightShift`** 快速隐藏/显示主面板（在输入框打字时自动防误触）；最小化后保留可拖拽的**迷你悬浮球（`SD | W15`）**，方便手机端玩家随时点开。重复执行脚本会自动热重载并彻底卸载旧实例与旧界面，不会出现双层界面重叠。

---

## 核心特性全景

1. **🤖 可控单位自动战斗 AI（`unit_controller.lua`）**
   - 支持 `boss_only` / `auto` / `manual_assist` 接管模式与 6 种索敌策略（`boss_first` / `flying_first` / `cluster_aoe` / `strongest` / `closest_to_base` / `nearest`）。
   - 支持原地架炮 / 锚点追击（`leash_chase`）/ 风筝拉扯（`kite`）走位、窄锥角瞄准门控、为 Boss 保留大招（`saveUltForBoss`），以及操控态无感让行挂起/恢复与「紧急退出操控」防卡救援。
2. **⚡ 多维技能调度与时停链错峰（`skill_scheduler.lua`）**
   - 支持波次表达式（如 `"15, 20, 25-30"`）、波内延迟、Boss 在场/进射程/血量区间、基地紧急血量与路径进度等 `AND`/`OR` 组合条件。
   - 内置 `timestop` / `slow` **控制链错峰锁**，避免多台 `Ultimate Clockman` / `Clock Girl` 同时叠放浪费控制时长；UI 内支持一键导入 4 套预设模板及「从场上己方塔选择」快捷建规则。
3. **🎬 自适应塔防宏与智能经济运营（`macro_engine.lua`）**
   - 录制自动差分捕获放塔/升级/改目标/出售，相对地图锚点归一化 `{ dx, dy, dz }` 与跨局 `towerTag` 追踪；回放采用波次 + 金钱双门控非阻塞执行，并在操作塔位时自动令可控单位无感让行。
   - 支持 JSON 导入/导出（直连剪贴板）以及无宏智能经济运营：农场塔优先、**一键锁级 `DJ Woman = Lv.1`** + `unlockCapsAtWave` 波次自动解锁、尾波自动卖钱塔（`autoSellEconomyWave`）。
4. **🔁 智能防暴毙跳波与全自动刷图（`match_automation.lua`）**
   - 自动选图/难度投票、自动倍速维持（`1x` / `2x` / `3x`）、智能跳波保护（**Boss 波停跳 `stopSkipOnBoss`**、禁跳波次 `noSkipWaves`、基地低血停跳）。
   - 结算自动重开/回大厅并跨局重置技能状态与循环宏、Anti-AFK 防掉线、Low-GFX 特效压制与卸载幂等还原、挂机战报统计与可选 Discord Webhook 推送。
5. **🛠️ 双端原生悬浮 UI 与内置 Remote 抓包器（`src/ui/` + `action_bridge.lua`）**
   - 100% 纯原生 `Instance.new("ScreenGui")` 深色圆角卡片 UI，零外部第三方 UI 库网络依赖，优先安全挂载至 `gethui()`（自动降级 `CoreGui` -> `PlayerGui`）。
   - 内置 6 大标签页（总览、可控单位、技能调度、宏与运营、自动刷图、配置调试）、多 Profile 存档管理、实时日志面板、可一键还原 `__namecall` 的 **Remote Sniffer 抓包器**与「完全卸载脚本（Unload）」按钮。

---

## 目录架构

```text
skibi-defense/
├── .handoff/
│   ├── brief.md                  # 迭代任务单
│   └── report.md                 # 完工验收报告
├── tools/
│   └── bundle.py                 # 零依赖 Python 3 确定性单文件打包器
├── src/
│   ├── init.lua                  # v1.0.0 入口引导、PlaceId 校验、热重载与完整卸载
│   ├── core/
│   │   ├── env.lua               # 执行器能力探测（FS/HTTP/gethui/剪贴板）、内存 FS 降级与纯 Lua JSON
│   │   ├── logger.lua            # 四级日志过滤、固定容量环形缓冲与实时订阅
│   │   ├── event_bus.lua         # Pub/Sub 事件总线与 Janitor 资源/协程托管
│   │   └── config.lua            # 默认 Schema、深合并、多 Profile 持久化与损坏恢复
│   ├── game/
│   │   ├── constants.lua         # PlaceId、键位、目标优先级循环、Boss/单位特征库与路径表
│   │   ├── state_scanner.lua     # 大数解析、实时战场快照、空间锥角查询与差分事件派发
│   │   └── action_bridge.lua     # Remote 优先 + 输入回退双通道、操控守卫与可还原轻量抓包器
│   ├── modules/
│   │   ├── skill_scheduler.lua   # 多维条件技能调度、波次表达式解析、控制链错峰与预设模板
│   │   ├── unit_controller.lua   # 可控单位自动上下机、多策略索敌、锚点走位、窄锥角门控与让行挂起
│   │   ├── macro_engine.lua      # 塔防宏录制/JSON 持久化、相对锚点自适应回放与智能经济运营
│   │   └── match_automation.lua  # 自动投票、智能跳波保护、自动重开重置、Anti-AFK、Low-GFX 与 Webhook
│   └── ui/
│       ├── components.lua        # 纯原生深色卡片组件库（按钮/开关/循环选择/输入框/双端拖拽）
│       └── main_window.lua       # 6 标签页主窗口、迷你悬浮球、快捷键防误触与全模块双向联动
├── tests/
│   ├── mock_roblox.lua           # 离线 Roblox 模拟环境（GUI/UIS/Signal/Task/FS/gethui/Clipboard）
│   └── run_tests.lua             # 离线自动化回归测试套件（源码单元测试 + dist 端到端集成测试）
└── dist/
    └── skibi_defense.lua         # 自动生成的 v1.0.0 单文件发布产物
```

---

## 本地构建与离线回归测试

### 1. 静态依赖与循环引用校验

```bash
python3 tools/bundle.py --check
```

### 2. 确定性单文件打包

```bash
python3 tools/bundle.py
```

输出产物位于 `dist/skibi_defense.lua`（请勿直接编辑 `dist/`，修改 `src/` 后重新打包即可）。

### 3. 语法检查与离线全量测试

需安装 Lua 5.1 / LuaJIT（如 Termux 下 `pkg install lua51`）：

```bash
luac -p src/init.lua src/core/*.lua src/game/*.lua src/modules/*.lua src/ui/*.lua tests/*.lua dist/skibi_defense.lua
lua5.1 tests/run_tests.lua
```

---

## 开发约束

- 所有 `.lua` 文件严格保持 **Lua 5.1 + Roblox Luau 双兼容**：不使用 `+=`、`continue` 或内联类型标注（`: Type`）。
- 模块间依赖统一通过 `Import("...")` 声明，由 `tools/bundle.py` 自动进行静态完整性与无环检测。
