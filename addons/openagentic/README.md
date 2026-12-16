# OpenAgentic (Godot 4 runtime addon)

**v0.2.0 (2026-12-16)** — runtime-first Agent plugin for Godot 4 (GDScript). Tested on **Godot 4.7.2**.

- Event-sourced per-NPC sessions (JSONL), replay and tool loop
- Tool registry + permission gate + tool runner + workspace sandbox (no Bash tool)
- Streaming assistant text (`assistant.delta`)
- **Two providers**:
  - `providers/OAOpenAIResponsesProvider.gd` — OpenAI Responses-compatible SSE via your own proxy
  - `providers/OADeepSeekChatProvider.gd` — direct OpenAI-compatible **Chat Completions** (DeepSeek and compatible vendors), no proxy needed
- **`memory/OAMemoryBank.gd`** — game-agent memory: decaying events, permanent milestones, deliberate notes
- `core/OAHttpConnect.gd` — shared IPv4-first connect + TLS SNI + Host header helper for providers (Godot 4.7.2 workaround)
- Hooks: before/after turn and before/after tool use (`hooks/OAHookEngine.gd`)
- Asset Library / GitHub source ZIPs ship only `addons/openagentic/` + `LICENSE`; demos, tests and the separate `addons/irc_client` stay in git but are not part of the asset archive.

## File map

- `OpenAgentic.gd` — autoload; configure providers, tools, memory, hooks, run a turn
- `runtime/OAAgentRuntime.gd` — agent loop; optional `memory` object added to the system preamble
- `providers/OAOpenAIResponsesProvider.gd` — Responses SSE provider (proxy endpoint)
- `providers/OADeepSeekChatProvider.gd` — Chat Completions provider (DeepSeek / OpenAI-compatible)
- `core/OAHttpConnect.gd` — shared HTTP connection helpers
- `memory/OAMemoryBank.gd` — generic memory engine (no game-specific dependencies)
- `tools/OAStandardTools.gd` — optional built-in tools (Read/Write/Edit/Glob/Grep/WebFetch/WebSearch/TodoWrite/Skill)

## Persistence layout

Everything is scoped under `user://openagentic/` (per-save “shadow workspace”):

- `user://openagentic/saves/<save_id>/npcs/<npc_id>/session/events.jsonl`
- `user://openagentic/saves/<save_id>/shared/world_summary.txt` (optional, injected)
- `user://openagentic/saves/<save_id>/npcs/<npc_id>/memory/summary.txt` (optional, injected)
- `user://openagentic/saves/<save_id>/npcs/<npc_id>/workspace/` (per-NPC private workspace)
  - `skills/<skill-name>/SKILL.md` (optional; injected into the system preamble when present)

`OAMemoryBank` does **not** choose a path automatically. You can keep its `data` inside your own save dictionary (recommended when the game can roll saves back), or call `bank.save_file("user://...")` to store a standalone JSON file (for example `user://openagentic/saves/<save_id>/npcs/<npc_id>/memory/events.json`).

## Quick start (runtime)

1. Add `res://addons/openagentic/OpenAgentic.gd` as an Autoload singleton named `OpenAgentic`.
2. Configure it at runtime:

```gdscript
OpenAgentic.set_save_id("slot1")

# Option A: OpenAI Responses-compatible SSE through your own proxy.
OpenAgentic.configure_proxy_openai_responses("https://your-proxy.example/v1", "gpt-4.1-mini", "authorization", "<token>", true)

# Option B: direct DeepSeek / OpenAI-compatible Chat Completions (no proxy).
OpenAgentic.configure_deepseek(
	"https://api.deepseek.com/chat/completions",
	"deepseek-flash",
	api_key,
	1.0,   # temperature
	260    # max_tokens
)

OpenAgentic.set_approver(func(_q, _ctx): return true) # or implement your own policy/UI
OpenAgentic.register_tool(OATool.new("echo", "echo input", func(input, _ctx): return input))
OpenAgentic.enable_default_tools() # optional: Read/Write/Edit/Glob/Grep/WebFetch/WebSearch/TodoWrite/Skill (no Bash)
```

3. Run a turn (stream events):

```gdscript
await OpenAgentic.run_npc_turn("npc_blacksmith_001", "Hello", func(ev: Dictionary) -> void:
	print(ev)  # assistant.delta / tool.use / tool.result / assistant.message / result
)
```

## Providers

Both bundled providers are optional and interchangeable: assign any object with `stream(req: Dictionary, on_event: Callable)` to `OpenAgentic.provider`. Runtime owns sessions/replay/tool loop; the provider only translates the request to its wire protocol and translates the response back into provider events (`text_delta`, `tool_call`, `done`). Errors are reported via `done(error="...")`; the runtime reports them as `result.stop_reason == "provider_error"` with the original error string (0.2.0 fix: provider callback String capture was previously lost and surfaced as `no_output`).

### `OADeepSeekChatProvider` (direct Chat Completions)

- File: `res://addons/openagentic/providers/OADeepSeekChatProvider.gd` (`class_name OADeepSeekChatProvider`)
- Constructor: `OADeepSeekChatProvider.new(base_url, api_key, temperature = 1.0, max_tokens = 260)`; `max_tokens` is also a mutable property.
- `OpenAgentic.configure_deepseek(base_url, model_name, api_key, temperature = 1.0, max_tokens = 260)` sets `provider` and `model`.
- `base_url` may be the full `/chat/completions` URL, a `/v1` base, or an origin; `/chat/completions` is appended when missing. Works with DeepSeek (`https://api.deepseek.com/chat/completions`, models such as `deepseek-flash` / `deepseek-chat`) and other OpenAI-compatible vendors. The API key is sent as `Authorization: Bearer ...`; host owns key storage and must never log it.
- Request translation: `instructions` → one `system` message; `input` role items → `user`/`assistant` messages; Responses `function_call` items → an `assistant` message with grouped `tool_calls`; `function_call_output` → `role: "tool"` with `tool_call_id`; `{type:"function", name, description, parameters}` tools → Chat Completions `{"type":"function","function":{...}}`.
- Response streaming: accumulates `delta.content` → `text_delta`; accumulates fragmented `tool_calls` arguments, JSON-parses them and emits `tool_call` objects (`tool_use_id`, `name`, `input`); emits `done` at the end. Supports both SSE streaming and a non-streaming JSON fallback.
- Error strings: `missing_api_key`, `connect_failed`, `connection_error` (also TLS handshake), `connect_timeout`, `request_failed`, `no_response`, `http_<status>: <upstream message>`, upstream API error, `invalid_response`, `empty_output(finish=...,reasoning_chars=...)`. `empty_output` means the model produced neither text nor a complete tool call (for example reasoning-only / finish_reason=length); raise `max_tokens` if this happens regularly. `reasoning_content` is counted for diagnostics but is not shown as assistant text.
- `max_tokens` covers reasoning + answer on reasoning models (default 260). Hosts can change `provider.max_tokens` after configuration.

### `OAOpenAIResponsesProvider` (proxy Responses SSE)

- File: `res://addons/openagentic/providers/OAOpenAIResponsesProvider.gd` (`class_name OAOpenAIResponsesProvider`)
- `OpenAgentic.configure_proxy_openai_responses(base_url, model_name, auth_header = "", auth_token = "", is_bearer = true)`.
- Wire protocol: `POST <base>/responses` with `stream: true`; SSE `data:` frames + `[DONE]`.
- Uses the same `OAHttpConnect` IPv4/SNI/Host connection path as the DeepSeek provider, plus a 15 s connect timeout and TLS-handshake error reporting (0.2.0).

### `OAHttpConnect`

- File: `res://addons/openagentic/core/OAHttpConnect.gd` (`class_name OAHttpConnect`)
- On Godot 4.7.2 `HTTPClient.connect_to_host("api.deepseek.com", ...)` could pick an unreachable IPv6 address and sit in `STATUS_CONNECTING` until timeout.
- `resolve_ipv4(host) -> String`: resolves `IP.TYPE_IPV4`, falls back to the hostname if resolution fails.
- `tls_options(scheme, hostname, connect_host)`: returns `null` for HTTP; for HTTPS keeps the original hostname as TLS common name/SNI (`TLSOptions.client(null, hostname)`) when connecting to the IPv4 address.
- `host_header(host, scheme, port) -> String`: omits default 80/443 ports, includes `:port` otherwise.
- Providers connect to the IPv4 address, send the original `host:` header, and still validate the certificate against the real hostname. Custom providers can reuse these helpers.

## Memory (`OAMemoryBank`)

`OAMemoryBank` is game-agnostic: the host decides what to record, when it is saved, the wording, and how to display it. It has no dependency on a game's classes and **never calls the model or triggers a turn when recording**.

```gdscript
# Recommended: keep data in your own save Dictionary; bank.data IS that dict.
var bank := OAMemoryBank.new(character_save.get("memory", {}))
bank.record_event("combat", "Defeated the first boss", 4, {"area": "Cave"})
bank.record_milestone("boss_first_cave", "First boss defeated", 4, "Cave")
bank.remember_note("Player is afraid of spiders", 3)
character_save["memory"] = bank.data

# Optional automatic injection into every system preamble:
OpenAgentic.memory = bank
```

Data shape (`bank.data`):

- `events`: Array of `{kind, importance (1..4), ts (Unix seconds), text, ...extra}`. `record_event(kind, text, importance=1, extra={}, ts=-1.0)` merges `extra` fields at top level (e.g. `area`, `count`, `quest`) and returns the stored event.
- `milestones`: Dictionary keyed by a unique string (e.g. `boss_first_<id>`, `quest_done_<id>`), values `{text, importance, area, ts}`. `record_milestone(key, text, importance=3, area="", ts=-1.0)` is first-wins (`false` if key exists). `has_milestone(key)` checks.
- Notes are events with `kind == "note"`. `remember_note(text, importance=3, area="")`: trims/normalizes text (≤200 chars), clamps importance to `note_min_importance..4`, deduplicates identical text within `note_dedupe_window` seconds (refreshes ts), and enforces a rolling 24 h `note_daily_cap`. Returns `false` for empty text / cap reached.

Decay: `strength = 0.5 ^ (age_seconds / half_life[importance])`. Defaults:

| Importance | Half-life | Suggested meaning |
|---|---|---|
| 1 | 480 s (8 min) | trivial events (ordinary kills, small talk) |
| 2 | 2700 s (45 min) | notable (rare drop, level-up, small self moments) |
| 3 | 43200 s (12 h) | important (elites, sets, promises/notes) |
| 4 | 2592000 s (30 days) | almost permanent (bosses, unique/runeword/quest milestones) |

Milestones never decay. `prune(at=-1)` removes events below `prune_below` (0.05), caps events at `max_events` (80), and caps milestones at `max_milestones` (80; highest importance, then newest). `render_context(max_chars=-1)` hides events below `render_below` (0.12), shows permanent milestones first (importance then newest, up to `max_render_milestones` 10), then visible events (strength then newest, up to `max_render_events` 12), within `max_render_chars` 1400. Headings, note prefix, age wording and milestone area suffix are all in `labels`; the default is English, pass `"labels": {...}` for another language.

Config (`OAMemoryBank.new(initial_data, config)`; all keys optional): `half_life` (per-importance seconds), `prune_below`, `render_below`, `max_events`, `max_milestones`, `max_render_events`, `max_render_milestones`, `max_render_chars`, `note_min_importance`, `note_daily_cap`, `note_dedupe_window`, `labels` (see `DEFAULT_LABELS`: `milestones_heading`, `events_heading`, `note_prefix`, `milestone_area_format`, `just_now`, `minutes_ago`, `hours_ago`, `days_ago`), and `clock` (optional `Callable` returning Unix seconds — useful for tests or in-game time).

Other methods: `events()`, `milestones()`, `clear()`, `decay_strength(event, at=-1.0)`, `now()`, `prune(at=-1)`, `render_context(max_chars=-1)`, `snapshot()`, `snapshot_milestones()`, `to_dict()`, `save_file(path)`, static `load_file(path, config={})` (missing/invalid file → empty bank). Passing an existing Dictionary to `new()` keeps the bank inside the host save (rolls back with saves); `save_file`/`load_file` are optional standalone JSON helpers.

Runtime injection: assign `OpenAgentic.memory = bank`; `OAAgentRuntime._build_system_preamble()` appends `Memory:\n<render_context()>` after system prompt, world/NPC summaries and before skills. A single autoload bank is shared across NPCs; for multi-NPC/multi-save games create the bank for the active save/NPC and reassign `OpenAgentic.memory`, or call `bank.render_context()` in your own prompt builder (and skip setting `OpenAgentic.memory` to avoid duplication). `OAAgentRuntime._init(store, runner, tools, provider, model, hooks = null, memory = null)` accepts the memory object directly too.

The existing optional `memory/summary.txt` and `shared/world_summary.txt` files still work and are independent of `OAMemoryBank`.

## Hooks

Attach hooks to rewrite/block tool calls or trigger gameplay:

```gdscript
OpenAgentic.add_pre_tool_hook("rewrite-read", "Read", func(payload: Dictionary) -> Dictionary:
	var ti: Dictionary = payload.get("tool_input", {})
	return {"override_tool_input": ti, "action": "noop"}
)
```

See `docs/plan/v5-hooks.md` for the full hook decision shape.

## Tests (headless)

Run from the repository root (Godot 4.7.2 console binary used here):

```bash
godot --headless --path . --script res://tests/addons/openagentic/test_agent_runtime.gd
godot --headless --path . --script res://tests/addons/openagentic/test_agent_runtime_provider_error.gd
godot --headless --path . --script res://tests/addons/openagentic/test_chat_completions_provider.gd
godot --headless --path . --script res://tests/addons/openagentic/test_memory_bank.gd
godot --headless --path . --script res://tests/addons/openagentic/test_turn_hooks.gd
```

`test_memory_bank` covers event/milestone/note behavior, decay math, custom Chinese labels, daily cap, JSON round-trip and runtime preamble injection. `test_chat_completions_provider` covers Chat Completions message/tool conversion, `configure_deepseek` and `OAHttpConnect.host_header`. Run `godot --headless --path . --import` first if new `class_name`s were just added. A `PASS` line and exit code 0 mean success.

## Local proxy

If you need a local OpenAI Responses-compatible SSE proxy, see `proxy/README.md`. The DeepSeek Chat Completions provider does not need it.
