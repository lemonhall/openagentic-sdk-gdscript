# OpenAgentic Godot (GDScript)

[中文](README.zh-CN.md)

![Screenshot](screenshots/screenshot2.png)

Runtime-first **Godot 4** addon that ports the core loop of `openagentic-sdk-ts` into GDScript — plus an IRC demo + multiple in-engine prototypes that exercise real orchestration patterns.

- Event-sourced, per-save + per-NPC **continuous sessions** (JSONL)
- Streaming assistant output (**`assistant.delta`**) via **OpenAI Responses-compatible SSE** (through your own proxy) **or direct DeepSeek / OpenAI-compatible Chat Completions**
- Tool calling loop (**tool registry → permission gate → tool runner**) for driving in-game Actors
- Save-scoped “shadow workspace” under `user://` for NPC/world memory files (no import/commit workflow)
- **`OAMemoryBank`**: reusable game-agent memory — decaying events, permanent milestones, rate-limited notes

## Screenshots

![VR Offices](screenshots/screenshot.png)

## Video

- YouTube demo: https://www.youtube.com/watch?v=TEJn4F2ivYg

## Status

**v0.2.1 (2026-12-17)**. Submitted to the new **Godot Asset Store** as [OpenAgentic for Godot](https://store.godotengine.org/asset/lemonhall/openagentic-godot) (pending review). v0.2.1 only adds `plugin.cfg` and a no-op editor plugin marker for the store package; the runtime is unchanged from 0.2.0. The old Asset Library entry is still version `0.1.0` (pinned to an older commit); this repository is the current source. Core runtime and demos are tested on **Godot 4.7.2** (the project was originally developed on Godot 4.6). API is still evolving.

### What's new in 0.2.0

- `OADeepSeekChatProvider` — direct OpenAI-compatible Chat Completions provider (DeepSeek, etc.), no proxy needed; `OpenAgentic.configure_deepseek(...)` configures it.
- `OAHttpConnect` — shared Godot 4.7.2 `HTTPClient` workaround: prefer IPv4, keep the real hostname for TLS SNI/certificate validation and send the `Host` header. Used by both bundled providers; the OpenAI Responses provider also gained connect timeout and TLS-error handling.
- `OAMemoryBank` — generic memory engine for game agents: decaying events, permanent milestones, deliberate notes with daily caps/dedupe, prune/render budgets, custom labels/clock, optional JSON persistence or host-owned save Dictionary.
- Runtime: `OAAgentRuntime` accepts an optional memory object and appends its `render_context()` to the system preamble (`OpenAgentic.memory = bank`).
- Fix: provider errors emitted inside the stream callback were lost because GDScript lambdas capture local `String`s by value; they now surface as `provider_error` with the original error text instead of a misleading `no_output`.

## What’s included

- **OpenAgentic runtime addon** (`addons/openagentic/`): agent runtime loop + session store + tools + workspace FS sandbox (no Bash tool)
- **Providers** (`addons/openagentic/providers/`): `OAOpenAIResponsesProvider` (OpenAI Responses SSE via proxy) and `OADeepSeekChatProvider` (direct OpenAI-compatible Chat Completions: DeepSeek and compatible vendors)
- **Memory** (`addons/openagentic/memory/`): `OAMemoryBank` generic game-agent memory engine
- **VR Offices (3D demo)** (`vr_offices/`): multi-NPC orchestration, installs/teaches skills, persistence, media/IRC integrations
- **IRC demo** (`demo_irc/`): minimal IRC-oriented example project code
- **Local services (optional)**:
  - `proxy/`: tiny dependency-free Node.js SSE proxy for OpenAI Responses API
  - `media_service/`: helper service used by VR Offices media flows
  - `remote_daemon/`: remote tool/daemon experiments used by demos

## Installation

Copy `addons/openagentic/` into your Godot project and enable it by adding an Autoload singleton:

- Autoload name: `OpenAgentic`
- Script: `res://addons/openagentic/OpenAgentic.gd`

## Using from the Godot Asset Store / Asset Library

This repository is a full Godot project.

- If you want **only the addon**, copy `addons/openagentic/` into your own project and add the Autoload.
- If you want the **demos**, open this project and run one of the scenes listed in the “Demo” section.
- The Godot Asset Store package is `addons/openagentic/` only (plugin marker, runtime, README and LICENSE). The demos, tests, docs, screenshots and the separate `addons/irc_client` (used by the IRC demo) stay in git but are not shipped in the asset archive. GitHub source ZIP archives are trimmed by `.gitattributes` the same way.
- The addon is a runtime library: adding the `OpenAgentic` Autoload is required; enabling the plugin in Project Settings is optional and adds no editor UI.

## Requirements

- Godot **4.7.2** recommended (tested on 4.7.2; the project was originally developed/tested on 4.6)
- If using the built-in local proxy: Node.js 18+

## Persistence layout (per save slot)

Everything is scoped to:

`user://openagentic/saves/<save_id>/`

Per NPC (single continuous “lifetime” session):

- `.../npcs/<npc_id>/session/events.jsonl`
- `.../npcs/<npc_id>/session/meta.json`

Optional memory files injected into the prompt:

- `.../shared/world_summary.txt`
- `.../npcs/<npc_id>/memory/summary.txt`

## Quick start (runtime)

```gdscript
OpenAgentic.set_save_id("slot1")

# Point to your own proxy that speaks OpenAI Responses API (SSE streaming).
OpenAgentic.configure_proxy_openai_responses(
	"https://your-proxy.example/v1",
	"gpt-5.2",
	"authorization",
	"<token>",
	true
)

# Decide tool permissions (v1: allow/deny via callback).
OpenAgentic.set_approver(func(_q: Dictionary, _ctx: Dictionary) -> bool:
	return true
)

# Register tools that the model is allowed to call.
OpenAgentic.register_tool(OATool.new(
	"echo",
	"Echo input",
	func(input: Dictionary, _ctx: Dictionary):
		return input
))

await OpenAgentic.run_npc_turn("npc_blacksmith_001", "Hello", func(ev: Dictionary) -> void:
	# You’ll see assistant.delta/tool.use/tool.result/assistant.message/result events here.
	print(ev)
)
```

### DeepSeek / OpenAI-compatible Chat Completions provider

File: `addons/openagentic/providers/OADeepSeekChatProvider.gd` (`class_name OADeepSeekChatProvider`). Use this for any endpoint that accepts `POST .../chat/completions` with a DeepSeek-like OpenAI-compatible API — DeepSeek itself (`https://api.deepseek.com/chat/completions`) and other compatible vendors. It talks to the endpoint **directly**; the local Responses proxy is not involved.

```gdscript
# Convenience helper on the OpenAgentic autoload:
OpenAgentic.configure_deepseek(
	"https://api.deepseek.com/chat/completions",
	"deepseek-flash",
	api_key,
	1.0,   # temperature
	260    # max_tokens
)
```

Equivalent manual setup (same thing the helper does):

```gdscript
const DeepSeekProvider := preload("res://addons/openagentic/providers/OADeepSeekChatProvider.gd")
OpenAgentic.provider = DeepSeekProvider.new(base_url, api_key, temperature, max_tokens)
OpenAgentic.model = "deepseek-flash"
```

**Configuration**

- `base_url`: full `/chat/completions` URL, a `/v1` base such as `https://api.deepseek.com/v1`, or an origin; missing `/chat/completions` is appended automatically. Hosts own defaults (which model name to use, where the API key lives, UI/settings). The API key is kept in memory and sent as `Authorization: Bearer ...`; never log it.
- `model`: any model name accepted by the endpoint (`deepseek-flash`, `deepseek-chat`, compatible-vendor models).
- `temperature`: default `1.0`.
- `max_tokens`: default `260`; assign `provider.max_tokens` to change it later. Reasoning models spend part of this budget on `reasoning_content` before final text/tool calls; if you often need longer reasoning or answers, raise it. A response that finishes with no text and no tool calls reports `empty_output(finish=...,reasoning_chars=...)`.
- Any object with `stream(req: Dictionary, on_event: Callable)` can be assigned to `OpenAgentic.provider` instead.

**Wire protocol / event contract**

OpenAgentic sends Responses-style requests (`{model, input, tools, instructions, stream}`). The provider converts them to Chat Completions:

- `instructions` → a `system` message;
- `input` user/assistant text items → `user`/`assistant` messages;
- `function_call` items → an `assistant` message with grouped `tool_calls` (`id`, `type: "function"`, `function: {name, arguments}`);
- `function_call_output` items → `role: "tool"` messages with the matching `tool_call_id`;
- Responses-style `{type: "function", name, description, parameters}` tools → `{type: "function", function: {name, description, parameters}}`.

It streams both `delta.content` and tool-call argument fragments and emits OpenAgentic provider events:

- `{"type": "text_delta", "delta": "..."}` for streamed answer text;
- `{"type": "tool_call", "tool_call": {"tool_use_id": "...", "name": "...", "input": {...}}}` after arguments are accumulated and JSON-parsed;
- `{"type": "done"}` on success, or `{"type": "done", "error": "..."}` on failure.

Known error values: `missing_api_key`, `connect_failed`, `connection_error`, `connect_timeout`, `connection_error` (also used for TLS handshake failures), `request_failed`, `no_response`, `http_<status>: <upstream message>`, `invalid_response`, upstream API error text, `empty_output(finish=...,reasoning_chars=...)`. The runtime now preserves these strings as `stop_reason: "provider_error"` plus `error: "..."` (see 0.2.0 fix above).

> The provider is in `providers/`, the history/message conversion is its own; the runtime still owns sessions, tool loop, permission gate and replay. If you need a different wire format, implement the same `stream()` contract and point `OpenAgentic.provider` at it.

### Shared HTTP connection helper (`OAHttpConnect`)

`addons/openagentic/core/OAHttpConnect.gd` is used by both bundled providers. On Godot 4.7.2 `HTTPClient.connect_to_host("api.deepseek.com", ...)` could resolve to an unreachable IPv6 address first and remain in `STATUS_CONNECTING` until timeout; `resolve_ipv4(host)` resolves an IPv4 address and providers connect to that address while keeping the original hostname as TLS SNI/certificate common name (`TLSOptions.client(null, host)`) and sending `host: <original host>`. It also exposes `host_header(host, scheme, port)` (omits default ports) and `tls_options(scheme, hostname, connect_host)`. The OpenAI Responses provider uses the same helper and now has a 15 s connect timeout and TLS-handshake error handling. This is a Godot 4.7.x workaround; it gracefully falls back to the hostname when IPv4 resolution fails.

### Agent memory (`OAMemoryBank`)

File: `addons/openagentic/memory/OAMemoryBank.gd` (`class_name OAMemoryBank`). A game-agnostic memory engine for game agents. It has no dependency on a specific game, save format, UI, or model. Hosts decide **what** to remember and **when**; the bank handles decay, milestones, notes, pruning and prompt rendering. Recording never calls an LLM and never triggers a turn or a reply.

```gdscript
# Recommended: keep the data inside your own save Dictionary so it rolls back
# with the save. The bank mutates that dictionary in place.
var bank := OAMemoryBank.new(character_save.get("memory", {}))

bank.record_event("combat", "Defeated the first boss", 4, {"area": "Cave"})
bank.record_event("loot", "Found a golden sword", 3, {"area": "Cave", "count": 1})
bank.record_milestone("boss_first_cave", "First boss defeated", 4, "Cave")
bank.remember_note("Player is afraid of spiders", 3)  # 2..4 importance, rate-limited
character_save["memory"] = bank.data

# Optional: automatically append the rendered block to every system preamble.
OpenAgentic.memory = bank
```

**Data model**

- `bank.data.events` — `Array` of event dictionaries: `kind`, `importance` (1..4), `ts` (Unix seconds, float), `text` (≤180 chars), plus any `extra` fields you passed (e.g. `area`, `count`, `quest`). `record_event()` merges `extra` top-level into the event and returns the stored event.
- `bank.data.milestones` — `Dictionary` keyed by a unique string (e.g. `boss_first_<id>`, `quest_done_<id>`); each value has `text`, `importance`, `area`, `ts`. First call wins; later calls for an existing key return `false`.
- Notes are events with `kind == "note"`; `remember_note(text, importance=3, area="")` stores one via `record_event`. Identical text within `note_dedupe_window` refreshes its timestamp instead of adding another event; a rolling 24 h cap `note_daily_cap` applies. Importance is clamped to `note_min_importance..4`. Text is trimmed/newline-normalized and capped at 200 chars; empty text returns `false`.

**Forgetting / decay**

Each event has strength `0.5 ^ (age_seconds / half_life[importance])`, where half-life depends only on importance (Ebbinghaus-style; no wall-clock state besides `ts`). Defaults:

| Importance | Default half-life | Meaning (suggested use) |
|---|---|---|
| 1 | 480 s = 8 min | trivial: ordinary kills, small talk |
| 2 | 2700 s = 45 min | notable: rare drops, level-up, small self moments |
| 3 | 43200 s = 12 h | important: elites, sets, promises/notes |
| 4 | 2592000 s = 30 days | almost permanent: bosses, unique/runeword/quest milestones |

`prune()` removes events whose strength is below `prune_below` (default 0.05) and caps storage at `max_events` (80). `render_context()` hides events below `render_below` (default 0.12) and trims to `max_render_events` (12) plus up to `max_render_milestones` (10), all within `max_render_chars` (1400) characters. Milestones never decay but are capped at `max_milestones` (80), keeping the highest importance / newest first. Event rendering sorts by strength, then newest; milestone rendering sorts by importance, then newest. `render_context` renders permanent milestones first under `labels.milestones_heading`, then visible events under `labels.events_heading`. Notes are prefixed with `labels.note_prefix`. Age strings and the milestone area suffix are localizable labels. All limits are configurable.

**Configuration** (`OAMemoryBank.new(initial_data, config)`; every key is optional)

| Key | Default | Notes |
|---|---|---|
| `half_life` | `{1: 480.0, 2: 2700.0, 3: 43200.0, 4: 2592000.0}` | seconds per importance |
| `prune_below` / `render_below` | `0.05` / `0.12` | strength thresholds |
| `max_events` / `max_milestones` | `80` / `80` | storage caps |
| `max_render_events` / `max_render_milestones` | `12` / `10` | render line caps |
| `max_render_chars` | `1400` | render character budget |
| `note_min_importance` / `note_daily_cap` / `note_dedupe_window` | `2` / `8` / `300.0` s | note rules |
| `labels` | English defaults (`DEFAULT_LABELS`) | `milestones_heading`, `events_heading`, `note_prefix`, `milestone_area_format`, `just_now`, `minutes_ago`, `hours_ago`, `days_ago`; format strings accept `%d` / `%s` |
| `clock` | `Time.get_unix_time_from_system()` | optional `Callable` returning Unix seconds, for tests/custom game time |

**API summary**

- `record_event(kind, text, importance=1, extra={}, ts=-1.0) -> Dictionary`
- `record_milestone(key, text, importance=3, area="", ts=-1.0) -> bool`, `has_milestone(key) -> bool`
- `remember_note(text, importance=3, area="") -> bool`
- `decay_strength(event, at=-1.0) -> float`, `prune(at=-1.0)`, `now() -> float`
- `render_context(max_chars=-1) -> String`
- `events() -> Array`, `milestones() -> Dictionary`, `clear()`, `snapshot() -> Array`, `snapshot_milestones() -> Dictionary`, `to_dict() -> Dictionary`
- `save_file(path) -> bool`, static `load_file(path, config={}) -> OAMemoryBank` for standalone JSON storage (missing/invalid file yields an empty bank). No file I/O is done unless you call these; passing an existing Dictionary (`new(host_dict)`) keeps memory inside the host's save.

**Runtime injection**

Assign a bank to `OpenAgentic.memory`; `OAAgentRuntime._build_system_preamble()` appends `Memory:\n<render_context()>` after the system prompt, world/NPC summaries and before skills. The runtime takes an optional memory object as its 7th constructor argument (`_init(store, runner, tools, provider, model, hooks = null, memory = null)`) so hosts that instantiate the runtime directly can pass it too. A single autoload bank is shared; games with multiple NPCs/saves should create the bank for the active save/NPC and reassign `OpenAgentic.memory` as appropriate (or call `bank.render_context()` in their own prompt builder, as diablo2-reborn does with a thin game adapter). Existing `summary.txt` files are still supported and are independent of `OAMemoryBank`.

The game-specific policy (which killed monster, loot rarity, quest hooks, wording, "hired & alive" rules) stays in the host game. See `tests/addons/openagentic/test_memory_bank.gd` for a full example of events, milestones, notes, decay, custom labels, JSON round-trip and runtime preamble injection.

## Proxy requirement (SSE)

The client does **not** store a long-lived OpenAI API key. It calls your proxy endpoint:

- `POST /v1/responses` with `stream: true`
- Response is SSE with `data: ...` frames and `[DONE]` terminator

This repo includes a tiny dependency-free Node.js proxy in `proxy/`:

```bash
export OPENAI_API_KEY=...
export OPENAI_BASE_URL=https://api.openai.com/v1  # optional
node proxy/server.mjs
```

## Local dev: start proxy + media + remote daemon

To reduce startup friction, this repo includes a root launcher script and a unified `.env`:

```bash
cp .env.example .env
# edit .env (set OPENAI_API_KEY, OPENAGENTIC_MEDIA_BEARER_TOKEN, etc.)

bash dev-up.sh --no-daemon
```

Windows (PowerShell):

```powershell
Copy-Item .env.example .env
# edit .env (set OPENAI_API_KEY, OPENAGENTIC_MEDIA_BEARER_TOKEN, etc.)

pwsh -NoProfile -File dev-up.ps1 --no-daemon
```

Note: the Rust remote daemon connects to an IRC server (defaults to `127.0.0.1:6667`). If you don’t have one running, use `--no-daemon`.

To run a command with the same environment:

```bash
bash dev-up.sh --no-daemon -- godot4 --path .
```

Windows (PowerShell):

```powershell
pwsh -NoProfile -File dev-up.ps1 --no-daemon godot4 --path .
```

## Tests (local)

This repo includes headless test scripts under `tests/` (requires `godot4` locally):

```bash
godot4 --headless --script tests/addons/openagentic/test_sse_parser.gd
godot4 --headless --script tests/addons/openagentic/test_session_store.gd
godot4 --headless --script tests/addons/openagentic/test_tool_runner.gd
godot4 --headless --script tests/addons/openagentic/test_agent_runtime.gd
godot4 --headless --script tests/addons/openagentic/test_memory_bank.gd
godot4 --headless --script tests/addons/openagentic/test_chat_completions_provider.gd
godot4 --headless --script tests/addons/openagentic/test_agent_runtime_provider_error.gd
```

WSL2 + Windows Godot helper script:

```bash
scripts/run_godot_tests.sh
scripts/run_godot_tests.sh --suite openagentic
scripts/run_godot_tests.sh --suite vr_offices
```

WSL2 + Linux Godot (recommended):

If you have a Linux Godot 4.6 binary available, you can run all tests without WSL interop.
In some sandboxed setups, Godot may not be able to write to your real `$HOME`, so point `HOME`/`XDG_*` to a writable temp dir (otherwise `user://` init can crash).

```bash
export HOME=/tmp/oa-home
export XDG_DATA_HOME=/tmp/oa-xdg-data
export XDG_CONFIG_HOME=/tmp/oa-xdg-config
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME"

while IFS= read -r t; do
  echo "--- RUN $t"
  /tmp/godot-4.6/Godot_v4.6-stable_linux.x86_64 --headless --rendering-driver dummy --path "$(pwd)" --script "res://$t"
done < <(find tests -type f -name 'test_*.gd' | LC_ALL=C sort)
```

## Demo (talk to the first NPC)

1. Start the proxy (above).
2. Run the Godot project.
   - Default main scene is the 3D VR Offices demo: `res://vr_offices/VrOffices.tscn`
   - The IRC demo scene: `res://demo_irc/Main.tscn`
   - The RPG-style demo remains at: `res://demo_rpg/World.tscn`
   - The older “chat UI” demo remains at `res://demo/Main.tscn`

## VR Offices (3D demo)

A separate 3D “office sim” prototype lives under `vr_offices/`.

1. Extract assets (Kenney Mini Characters 1):

```bash
scripts/setup_kenney_mini_characters.sh
```

2. Open and run: `res://vr_offices/VrOffices.tscn`

Controls:

- Orbit: hold **Right Mouse** and drag
- Zoom: mouse wheel
- Add/remove NPC: UI panel (click NPC to select)

## Assets

The RPG demo uses Kenney CC0 art. If you didn't clone with assets already present, you can import them from a local zip:

```bash
scripts/import_kenney_roguelike_rpg_pack.sh
scripts/import_kenney_roguelike_characters.sh
```

See `assets/CREDITS.md`.

## Collision masks (auto draft)

For “painted background” maps, collisions can be generated from a PNG mask (opaque = obstacle). This repo includes:

- Generator: `python3 scripts/generate_collision_mask.py <background.png> --out <mask.png>`
- Runtime collider: `demo_rpg/collision/OACollisionFromMask.gd`

Details: `docs/collision_masks/README.md`

Optional environment variables for the demo:

- `OPENAGENTIC_PROXY_BASE_URL` (default `http://127.0.0.1:8787/v1`)
- `OPENAGENTIC_MODEL` (default `gpt-5.2`)
- `OPENAGENTIC_SAVE_ID` (default `slot1`)
- `OPENAGENTIC_NPC_ID` (default `npc_1`)

## Docs / Plans

- `docs/plan/v1-index.md`
- `docs/plan/v2-index.md`
- `docs/plan/v2-rpg-demo.md`
- `docs/plan/v3-index.md`
- `docs/plan/v3-vr-offices.md`
- `docs/plans/2026-01-28-openagentic-godot4-runtime.md`

## License

Code in this repository is licensed under the **MIT + NO CLAUDE License (MITNC-1.0)** (see `LICENSE`; upstream: https://github.com/the-shop/mitnc).

Third-party assets may have their own licenses:

- Kenney art under `assets/kenney/` is **CC0** (see `assets/CREDITS.md` and `assets/kenney/**/License.txt`).



## The OpenAgentic SDK family

This Kotlin repo is part of a small “SDK family” that shares the same overall philosophy (traceable sessions/events + safe tools + deterministic gates), but targets different runtimes and product surfaces.

### 1) `openagentic-sdk` (Python, the origin)

- Repo: `https://github.com/lemonhall/openagentic-sdk`
- The earliest project in the family, and the **most battle-tested test suite** (reported ~369 tests).
- The most complete tool set, plus CLI utilities.
- Includes a TUI dashboard for observing sessions/traces.

### 2) `openagentic-sdk-ts` (TypeScript, sandbox-first)

- Repo: `https://github.com/lemonhall/openagentic-sdk-ts`
- Derived from the Python lineage, with a strong focus on a **complete sandbox system**.
- Provides a **browser sandbox**; designed to be extremely safe in Linux and browser environments.

Side project built on top of the TS stack:

- `WebMCP_Sidecar`: `https://github.com/lemonhall/WebMCP_Sidecar`
- A full-featured **browser sidebar AI assistant** with WebMCP support.

### 3) `openagentic-sdk-gdscript` (Godot 4.6, the most complex)

- Repo: `https://github.com/lemonhall/openagentic-sdk-gdscript`
- A Godot 4.6 SDK that ships multiple demos, including a **VR Office** and a 2D demo.
- Contains a full-featured **IRC client SDK** for GDScript.
- Implements an IRC-based RPC protocol and supports a multi-machine architecture (OpenClaw-like).

### 4) `openagentic-sdk-kotlin` (Android-oriented)

- Repo: `https://github.com/lemonhall/openagentic-sdk-kotlin`
- A full Kotlin SDK architecture intended as a reusable core for Android apps.

### Planned siblings (to make ~6)

- Swift (Apple platforms)
- Rust (systems + embedded/CLI)

The exact feature distribution may evolve, but the goal is consistent: **safe agent runtimes with strong, traceable tests**.
