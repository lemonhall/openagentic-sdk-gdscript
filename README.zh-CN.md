# OpenAgentic Godot（GDScript）

[English](README.md)

![截图](screenshots/screenshot2.png)

面向 **Godot 4 运行时** 的 Agent 插件：把 `openagentic-sdk-ts` 的核心 tool-loop 移植到 GDScript，方便在游戏里用 Agent 驱动 Actor/NPC 行为；同时仓库还包含 IRC demo + 多个可运行的 in-engine 原型工程（演示编排/持久化/工具链路）。

- 事件溯源：按存档 + NPC 维度持久化 **连续会话**（JSONL）
- 流式输出：通过 **OpenAI Responses 兼容的 SSE**（走你自己的代理）产生 `assistant.delta`
- 工具调用闭环：工具注册表 → 权限门禁 → 工具执行器（tool runner）
- “shadow workspace”：所有 AI 相关文件都落在 `user://` 的存档目录里（不做 import/commit 工作流）
- **DeepSeek / OpenAI 兼容 Chat Completions Provider**：不经过代理直连（`OpenAgentic.configure_deepseek(...)`）
- **`OAMemoryBank` 通用游戏 Agent 记忆**：可配置半衰期的衰减事件、永久里程碑、限流主动笔记

## 截图

![VR Offices](screenshots/screenshot.png)

## 视频

- YouTube 演示：https://www.youtube.com/watch?v=TEJn4F2ivYg

## 状态

**v0.2.0（2026-12-16）**。Godot Asset Library 上已过审的条目仍是 `0.1.0`（指向旧提交）；本仓库是当前源码。核心运行时与 demo 在 **Godot 4.7.2** 上测试通过（项目最初在 Godot 4.6 上开发）。API 仍可能调整。

### 0.2.0 新增

- `OADeepSeekChatProvider`：OpenAI 兼容 Chat Completions 直连 Provider（DeepSeek 及兼容服务），无需本地 proxy。`OpenAgentic.configure_deepseek(base_url, model_name, api_key, temperature=1.0, max_tokens=260)` 即可配置。
- `OAHttpConnect`：Godot 4.7.2 `HTTPClient` 的 IPv4 优先 + TLS SNI/原域名证书校验 + `Host` 头助手；DeepSeek Provider 和 OpenAI Responses Provider 共用它，后者也补了连接超时与 TLS 错误处理。
- `OAMemoryBank`：通用游戏 Agent 记忆库——衰减事件、永久里程碑、主动笔记（每日上限、5 分钟去重）、剪枝/渲染预算、自定义标签与时钟、可选 JSON 或宿主存档 Dictionary 持久化。
- 运行时：`OpenAgentic.memory = bank` 后自动把 `render_context()` 拼进 system preamble；`OAAgentRuntime` 构造参数新增可选 `memory`。
- 修复：provider 回调里给局部 `String` 赋的错误值因 GDScript lambda 按值捕获而丢失，之前统一显示成 `no_output`；现在返回 `provider_error` 并保留原文。

## 仓库内容（包含什么）

- **OpenAgentic 运行时插件**（`addons/openagentic/`）：Agent runtime loop + session store + tools + workspace FS 沙盒（不提供 Bash tool）
- **Provider**（`addons/openagentic/providers/`）：`OAOpenAIResponsesProvider`（经代理的 Responses SSE）与 `OADeepSeekChatProvider`（直连 OpenAI 兼容 Chat Completions）
- **记忆库**（`addons/openagentic/memory/`）：`OAMemoryBank`
- **VR Offices（3D demo）**（`vr_offices/`）：多 NPC 编排、技能安装/教学、持久化、media/IRC 集成
- **IRC demo**（`demo_irc/`）：一个最小的 IRC 相关示例工程
- **可选本地服务**：
  - `proxy/`：无依赖 Node.js SSE 代理（兼容 OpenAI Responses API）
  - `media_service/`：VR Offices 媒体链路的辅助服务
  - `remote_daemon/`：demo 使用的远程工具/daemon 实验

## 安装

把 `addons/openagentic/` 复制到你的 Godot 项目，然后添加 Autoload 单例：

- 名称：`OpenAgentic`
- 脚本：`res://addons/openagentic/OpenAgentic.gd`

## 从 Godot Asset Library 使用

这个仓库本身就是一个完整的 Godot 工程：

- 如果你只想要 **插件本体**：把 `addons/openagentic/` 复制进你的项目并添加 Autoload。
- 如果你想直接跑 **demo**：打开本工程，运行“Demo”章节里列出的场景即可。
- Asset Library / GitHub 源码 ZIP 已用 `.gitattributes` 裁剪为只含 `addons/openagentic/` 与许可证；demo、测试、文档、截图以及 IRC demo 用的独立 `addons/irc_client` 仍留在 git 里，但不会进入插件包。

## 运行环境

- Godot **4.7.2** 推荐（当前测试版本；项目最初在 4.6 上开发）
- 如需使用内置本地 proxy：Node.js 18+

## 落盘结构（按存档隔离）

所有持久化都限定在：

`user://openagentic/saves/<save_id>/`

每个 NPC 一条“持续一生”的会话（不分 session_id）：

- `.../npcs/<npc_id>/session/events.jsonl`
- `.../npcs/<npc_id>/session/meta.json`

可选“记忆文件”（会注入到 prompt 的 system 前言里）：

- `.../shared/world_summary.txt`（世界/全局摘要）
- `.../npcs/<npc_id>/memory/summary.txt`（NPC 摘要）

## 快速开始（运行时）

```gdscript
OpenAgentic.set_save_id("slot1")

# 指向你自己的代理（兼容 OpenAI Responses API，支持 SSE 流式）。
OpenAgentic.configure_proxy_openai_responses(
	"https://your-proxy.example/v1",
	"gpt-5.2",
	"authorization",
	"<token>",
	true
)

# 工具权限策略（v1：用回调允许/拒绝）。
OpenAgentic.set_approver(func(_q: Dictionary, _ctx: Dictionary) -> bool:
	return true
)

# 注册允许模型调用的工具（用于驱动 NPC/Actor 行为）。
OpenAgentic.register_tool(OATool.new(
	"echo",
	"回显输入",
	func(input: Dictionary, _ctx: Dictionary):
		return input
))

await OpenAgentic.run_npc_turn("npc_blacksmith_001", "你好", func(ev: Dictionary) -> void:
	# 这里会收到 assistant.delta/tool.use/tool.result/assistant.message/result 等事件
	print(ev)
)
```

### DeepSeek / OpenAI 兼容 Chat Completions Provider

文件：`addons/openagentic/providers/OADeepSeekChatProvider.gd`（`class_name OADeepSeekChatProvider`）。直连 `POST .../chat/completions`，不走本地 Responses proxy；适用于 DeepSeek（`https://api.deepseek.com/chat/completions`，如 `deepseek-flash` / `deepseek-chat`）及其他 OpenAI 兼容供应商。

```gdscript
# 一行配置 provider + model：
OpenAgentic.configure_deepseek(
	"https://api.deepseek.com/chat/completions",
	"deepseek-flash",
	api_key,
	1.0,   # temperature
	260    # max_tokens
)
```

- `base_url` 可给完整 `/chat/completions`、`/v1` 基地址或域名；缺少 `/chat/completions` 会自动补上。API Key 只保存在内存，用 `Authorization: Bearer ...` 发送，宿主要自己负责不打印它。
- `max_tokens` 默认 260（构造参数或 `provider.max_tokens` 可改）。推理模型的 reasoning + 正式回答共用这个额度；若经常出现 `empty_output(finish=...,reasoning_chars=...)`，可调大。`temperature` 默认 1.0。
- 输入转换：`instructions` → `system` 消息；user/assistant 文本 → 对应 role；Responses `function_call` → `assistant.tool_calls`（同一轮多个调用合并在一条）；`function_call_output` → `role: "tool"` + `tool_call_id`；Responses 工具 schema → `{type:"function", function:{...}}`。
- 流式回复：`delta.content` → `text_delta`；`delta.tool_calls` 分片累积参数后 → `tool_call`；结束发送 `done`；也支持非流式 JSON fallback。
- 错误原因（`done.error`，runtime 现在会原样带回 `stop_reason: "provider_error"` + `error`）：`missing_api_key`、`connect_failed`、`connection_error`（含 TLS 握手失败）、`connect_timeout`、`request_failed`、`no_response`、`http_<status>: ...`、上游 API 错误、`invalid_response`、`empty_output(...)`。
- 任何实现 `stream(req: Dictionary, on_event: Callable)` 的对象都可以赋给 `OpenAgentic.provider`。

**`OAHttpConnect`（`core/OAHttpConnect.gd`）**：Godot 4.7.2 的 `HTTPClient` 直接用域名连接 `api.deepseek.com` 时可能先选到不可达 IPv6，卡在 `CONNECTING` 直到 15 秒超时。现在 `resolve_ipv4(host)` 优先解析 IPv4，连接 IPv4 地址；`tls_options()` 保留原域名做 TLS SNI/证书校验（`TLSOptions.client(null, hostname)`），`host_header()` 生成带原域名的 `Host` 头。两个内置 Provider 共用它；`OAOpenAIResponsesProvider` 也补了 15 秒连接超时和 TLS 握手错误处理。

### 通用记忆库 `OAMemoryBank`

文件：`addons/openagentic/memory/OAMemoryBank.gd`（`class_name OAMemoryBank`）。不依赖具体游戏的类/存档/模型；宿主决定“记什么、什么时候保存、怎么措辞、渲染成什么语言”，库负责衰减、里程碑、笔记、剪枝和渲染。**记录记忆绝不调用 LLM，不会触发轮次或回复。**

```gdscript
# 推荐：数据放在宿主自己的存档 Dictionary 里（随存档回滚）。bank 会原地修改它。
var bank := OAMemoryBank.new(character_save.get("memory", {}))
bank.record_event("combat", "击败了第一个首领", 4, {"area": "洞穴"})
bank.record_milestone("boss_first_cave", "首次击败首领：洞穴领主", 4, "洞穴")
bank.remember_note("玩家说他怕蜘蛛", 3)
character_save["memory"] = bank.data

# 可选：自动注入每次 system preamble 的 "Memory:\n..." 区块：
OpenAgentic.memory = bank
```

- 数据结构：`data.events` 是事件数组，字段 `kind`、`importance`（1..4）、`ts`（Unix 秒）、`text`（≤180 字）以及传入的 `extra`（如 `area`、`count`、`quest`，会平铺进事件）；`data.milestones` 是 `key -> {text, importance, area, ts}` 的字典，同 key 先到先得。`kind == "note"` 是主动笔记：`remember_note(text, importance=3, area="")` 会修剪/规范化文本（≤200 字）、限制 importance 到 `note_min_importance..4`、`note_dedupe_window` 秒内相同文本只刷新时间戳、受滚动 24 小时 `note_daily_cap` 限制。
- 衰减公式：`strength = 0.5 ^ (age_seconds / half_life[importance])`。默认半衰期：1 → 480 秒（8 分钟，琐事）；2 → 2700 秒（45 分钟，稀有掉落/升级等）；3 → 43200 秒（12 小时，精英/套装/重要约定）；4 → 2592000 秒（30 天，首领/暗金/符文之语/任务）。里程碑永久不衰减。
- 预算默认：强度 <0.05 剪掉；<0.12 不展示；事件最多 80 条、里程碑最多 80 个；每次渲染最多 12 条事件 + 10 条里程碑，最多 1400 字符。事件按强度→时间排序；里程碑按 importance→时间排序，先渲染。`labels` 可本地化标题/年龄/笔记前缀/区域格式。
- 配置键：`half_life`、`prune_below`、`render_below`、`max_events`、`max_milestones`、`max_render_events`、`max_render_milestones`、`max_render_chars`、`note_min_importance`、`note_daily_cap`、`note_dedupe_window`、`labels`、`clock`（可选 Callable，返回 Unix 秒，用于测试/游戏内时间）。
- API：`record_event(kind, text, importance=1, extra={}, ts=-1.0)`、`record_milestone(key, text, importance=3, area="", ts=-1.0)`、`has_milestone(key)`、`remember_note(...)`、`decay_strength(event, at=-1.0)`、`prune(at=-1.0)`、`render_context(max_chars=-1)`、`events()`、`milestones()`、`clear()`、`snapshot()`、`snapshot_milestones()`、`to_dict()`、`save_file(path)`、静态 `load_file(path, config={})`。不调用 `save_file`/`load_file` 时不做任何文件 I/O；传已有 Dictionary 给 `new()` 时数据留在宿主存档里。
- runtime 注入：`OpenAgentic.memory = bank` 后，`OAAgentRuntime._build_system_preamble()` 会在 system prompt、world/NPC 摘要之后、技能之前追加 `Memory:\n<render_context()>`。`OAAgentRuntime._init(store, runner, tools, provider, model, hooks = null, memory = null)` 也接受 memory。autoload 上只有一个 `memory`；多 NPC/多存档游戏请按当前 save/NPC 创建并切换 bank，或在宿主自己的 prompt builder 调用 `render_context()`（同时不要再设置 `OpenAgentic.memory`，避免重复）。旧的 `memory/summary.txt` 仍独立可用。

测试：`tests/addons/openagentic/test_memory_bank.gd`（事件/里程碑/笔记/衰减/自定义中文 labels/每日上限/JSON 往返/runtime preamble 注入）、`test_chat_completions_provider.gd`（消息与工具转换、`configure_deepseek`、`Host` 头）、`test_agent_runtime_provider_error.gd`（错误原文保留）；均通过。

## 代理要求（SSE）

客户端不保存长期 API Key；通过你的代理调用：

- `POST /v1/responses`（请求体含 `stream: true`）
- 响应为 SSE：`data: ...` 帧 + `[DONE]` 结束

本仓库内置了一个无依赖的 Node.js 代理（`proxy/`）：

```bash
export OPENAI_API_KEY=...
export OPENAI_BASE_URL=https://api.openai.com/v1  # 可选
node proxy/server.mjs
```

## 本地开发：一键启动 proxy + media + remote daemon

为减少每次手动启动多个进程的麻烦，仓库根目录提供了启动器脚本，并统一用 `.env` 管理配置/Key：

```bash
cp .env.example .env
# 编辑 .env（至少设置 OPENAI_API_KEY、OPENAGENTIC_MEDIA_BEARER_TOKEN 等）

bash dev-up.sh --no-daemon
```

Windows（PowerShell）：

```powershell
Copy-Item .env.example .env
# 编辑 .env（至少设置 OPENAI_API_KEY、OPENAGENTIC_MEDIA_BEARER_TOKEN 等）

pwsh -NoProfile -File dev-up.ps1 --no-daemon
```

注意：Rust remote daemon 会连接 IRC 服务器（默认 `127.0.0.1:6667`）。如果你本机没跑 IRC server，请用 `--no-daemon`。

如需在同一环境变量下直接启动某个命令：

```bash
bash dev-up.sh --no-daemon -- godot4 --path .
```

Windows（PowerShell）：

```powershell
pwsh -NoProfile -File dev-up.ps1 --no-daemon godot4 --path .
```

## 测试（本地）

仓库 `tests/` 里提供了 headless 测试脚本（本地需要 `godot4`）：

```bash
godot4 --headless --script tests/addons/openagentic/test_sse_parser.gd
godot4 --headless --script tests/addons/openagentic/test_session_store.gd
godot4 --headless --script tests/addons/openagentic/test_tool_runner.gd
godot4 --headless --script tests/addons/openagentic/test_agent_runtime.gd
```

WSL2 + Windows Godot 的便捷脚本：

```bash
scripts/run_godot_tests.sh
scripts/run_godot_tests.sh --suite openagentic
scripts/run_godot_tests.sh --suite vr_offices
```

## Demo（和第一个 NPC 对话）

1. 先启动上面的代理。
2. 运行 Godot 工程。
   - 默认主场景是 3D 的 VR Offices demo：`res://vr_offices/VrOffices.tscn`
   - IRC demo 场景：`res://demo_irc/Main.tscn`
   - RPG 风格 demo 仍保留在：`res://demo_rpg/World.tscn`
   - 旧的“聊天 UI” demo 仍保留在：`res://demo/Main.tscn`

## VR Offices（3D demo）

一个单独的 3D “办公室模拟”原型在 `vr_offices/` 下。

1. 解包素材（Kenney Mini Characters 1）：

```bash
scripts/setup_kenney_mini_characters.sh
```

2. 打开并运行：`res://vr_offices/VrOffices.tscn`

操作：

- 镜头环绕：按住鼠标右键拖动
- 缩放：滚轮
- 添加/移除 NPC：左上角 UI（点击 NPC 选中）

## 美术资源

RPG demo 使用 Kenney 的 CC0 资源。如果你的仓库里还没有素材，可以从本地 zip 一键解包导入：

```bash
scripts/import_kenney_roguelike_rpg_pack.sh
scripts/import_kenney_roguelike_characters.sh
```

见 `assets/CREDITS.md`。

## 碰撞 Mask（自动初稿）

对于“一张背景图”的地图，可以用一张 PNG mask 自动生成碰撞（mask 不透明区域 = 障碍）：

- 生成脚本：`python3 scripts/generate_collision_mask.py <background.png> --out <mask.png>`
- 运行时生成碰撞：`demo_rpg/collision/OACollisionFromMask.gd`

详细机制：`docs/collision_masks/README.md`

Demo 可通过环境变量配置：

- `OPENAGENTIC_PROXY_BASE_URL`（默认 `http://127.0.0.1:8787/v1`）
- `OPENAGENTIC_MODEL`（默认 `gpt-5.2`）
- `OPENAGENTIC_SAVE_ID`（默认 `slot1`）
- `OPENAGENTIC_NPC_ID`（默认 `npc_1`）

## 文档 / 计划

- `docs/plan/v1-index.md`
- `docs/plan/v2-index.md`
- `docs/plan/v2-rpg-demo.md`
- `docs/plan/v3-index.md`
- `docs/plan/v3-vr-offices.md`
- `docs/plans/2026-01-28-openagentic-godot4-runtime.md`

## 许可证

本仓库的代码以 **MIT + NO CLAUDE License（MITNC-1.0）** 许可协议发布（见 `LICENSE`；上游：https://github.com/the-shop/mitnc）。

第三方资源可能有各自的许可协议：

- `assets/kenney/` 下的 Kenney 美术资源为 **CC0**（见 `assets/CREDITS.md` 与 `assets/kenney/**/License.txt`）。


## OpenAgentic SDK 家族（兄弟项目）

本 Kotlin 仓库属于一个小型“SDK 家族”：大家共享同一套总体思想（可追溯的 sessions/events、默认安全的 tools、确定性的测试门禁），但分别面向不同的运行环境与产品形态。

### 1）`openagentic-sdk`（Python，最早的源头）

- 仓库：`https://github.com/lemonhall/openagentic-sdk`
- 家族最早的项目，也是**测试套件最强壮**的版本（据描述约 369 个测试）。
- 工具最全面，同时包含 CLI 工具等配套。
- 具备 TUI 的 sessions 观察窗（dashboard）用于查看 trace。

### 2）`openagentic-sdk-ts`（TypeScript，沙盒优先）

- 仓库：`https://github.com/lemonhall/openagentic-sdk-ts`
- 基于 Python 版本衍生，重点是**完整的沙盒系统**。
- 提供**浏览器内沙盒**；在 Linux 和浏览器环境下都非常安全。

基于 TS 项目进一步发展出的侧边栏助手：

- `WebMCP_Sidecar`：`https://github.com/lemonhall/WebMCP_Sidecar`
- 支持 WebMCP 的全功能浏览器侧边栏 AI 助手。

### 3）`openagentic-sdk-gdscript`（Godot 4.6，最复杂的一支）

- 仓库：`https://github.com/lemonhall/openagentic-sdk-gdscript`
- 面向 Godot 4.6 的 SDK，包含完整的 **VR Office（虚拟办公室）**、2D demo 等。
- 内置一整套 GDScript 的 **IRC client SDK**。
- 实现基于 IRC 的 RPC 协议，并在其上支持类似 OpenClaw 的多机架构。

### 4）`openagentic-sdk-kotlin`（面向 Android）

- 仓库：`https://github.com/lemonhall/openagentic-sdk-kotlin`
- 基于 Kotlin 的完整 Agent SDK 架构，主要面向 Android 的可复用核心。

### 未来计划（凑齐约 6 兄弟）

- Swift（Apple 平台）
- Rust（系统侧 + CLI/嵌入式方向）

功能分布未来可能会演进，但核心目标一致：**安全的 Agent runtime + 强可追溯测试**。
