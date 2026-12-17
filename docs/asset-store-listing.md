# Godot Asset Store listing pack — OpenAgentic for Godot 0.2.1

## Fields

- **Title**: OpenAgentic for Godot
- **URL slug**: openagentic-godot
- **Publisher**: LemonHall (`lemonhall`)
- **Type**: Addon (tools, assets, etc.)
- **License**: Apache-2.0
- **Source**: https://github.com/lemonhall/openagentic-sdk-gdscript
- **Documentation URL**: https://github.com/lemonhall/openagentic-sdk-gdscript#readme
- **Minimum required Godot version**: 4.7.2
- **Maximum compatible Godot version**: None
- **Version name**: 0.2.1
- **Price**: Free (store beta is free-only)

## Summary (copy into the store form)

Runtime-first agent framework for Godot 4: event-sourced sessions, tool calling with permission gates, streaming AI providers and reusable game-agent memory, all in pure GDScript.

## Detailed description (copy into the store form)

**OpenAgentic for Godot** is a runtime-first Godot 4 addon that ports the core agent loop of `openagentic-sdk-ts` into GDScript. Use it to build NPCs and in-game agents that remember, call tools and stream responses.

**Included in the addon**

- Event-sourced, per-save and per-NPC **continuous sessions** stored as JSONL.
- **Streaming assistant output** (`assistant.delta`) through an OpenAI Responses-compatible SSE proxy, or directly through the bundled DeepSeek / OpenAI-compatible Chat Completions provider (`OADeepSeekChatProvider`).
- **Tool calling loop**: tool registry → permission gate → tool runner, designed for driving in-game Actors.
- A save-scoped **shadow workspace** under `user://` for NPC and world memory files.
- **`OAMemoryBank`**: reusable game-agent memory with decaying events, permanent milestones, deliberate notes, rate limits, pruning budgets and optional JSON persistence.
- **Hooks** and typed tool registries; standard tools and web tools are included.
- Pure GDScript with no compiled extension.

**Installation**

1. Copy `addons/openagentic/` into your Godot project.
2. Add an Autoload singleton named `OpenAgentic` pointing to `res://addons/openagentic/OpenAgentic.gd` (Project Settings → Globals → Autoload).
3. Configure a provider and run turns from your scripts. Plugin activation is optional and adds no editor UI.

**Quick start**

```gdscript
# Configure the bundled DeepSeek / OpenAI-compatible Chat Completions provider.
OpenAgentic.set_save_id("slot1")
OpenAgentic.configure_deepseek(
    "https://api.deepseek.com/chat/completions",
    "deepseek-flash",
    api_key,
    1.0,   # temperature
    260    # max_tokens
)

# Decide tool permissions.
OpenAgentic.set_approver(func(_q: Dictionary, _ctx: Dictionary) -> bool:
    return true
)

# Register a tool.
OpenAgentic.register_tool(OATool.new(
    "echo", "Echo input",
    func(input: Dictionary, _ctx: Dictionary): return input
))

await OpenAgentic.run_npc_turn("npc_blacksmith_001", "Hello", func(ev: Dictionary) -> void:
    print(ev)   # assistant.delta / tool.use / tool.result / assistant.message / result
)
```

An OpenAI Responses-compatible SSE provider is also included for use with your own proxy. Full API details, memory examples and optional local demos are in the repository README.

**Requirements**

Godot 4.7.2 or newer. API-key based providers need network access; no key is bundled. The source repository additionally contains optional Godot demos (VR Offices, IRC) and a small Node.js proxy, but those are not part of the downloadable addon.

**License**

Apache-2.0. Third-party assets used only by the repository demos (for example Kenney CC0 art) are not included in the addon archive.

## Tags

Use existing store tags: **AI**, **Behaviour** (select from the store's tag suggestions). Avoid duplicates and do not use the asset name as a tag.

## Media

- Thumbnail: `screenshots/store-thumbnail.webp` — 1920×1080 WebP, 73 KB, 16:9 branded icon card.
- Screenshot 1: `screenshots/store-screenshot-1.webp` — in-engine 2D RPG demo with the NPC chat overlay (1920×1080 WebP).
- Screenshot 2: `screenshots/store-screenshot-2.webp` — VR Offices 3D multi-NPC demo (1920×1080 WebP).
- Optional video URL: https://www.youtube.com/watch?v=TEJn4F2ivYg

## Version 0.2.1 changelog

> Asset Store packaging: adds plugin.cfg and a no-op editor plugin marker so the addon installs cleanly from the Godot Asset Store. Runtime is unchanged from 0.2.0, which added the direct DeepSeek / OpenAI-compatible Chat Completions provider, the HTTP/IPv4 helper, OAMemoryBank and the provider-error fix.

## AI usage disclosure

Checked "This asset uses AI generated assets and/or code."

AI usage explanation (≤256 characters):

> AI-assisted: the framework code, docs and store thumbnail were produced with AI assistance (DeepSeek Harness) and reviewed, run and tested by the publisher. All bundled code is original under Apache-2.0.

## Upload package

`dist/openagentic-0.2.1.zip` contains `addons/openagentic/` only (including plugin.cfg, README.md, LICENSE and the runtime scripts; demo screenshots are not included). The archive is built from the addon directory; repository demos, tests, proxy and docs are not shipped to keep the addon download small. The addon's README includes the link back to the full repository.

## Submission state

- Asset URL: https://store.godotengine.org/asset/lemonhall/openagentic-godot
- Submitted: 2026-12-17; asset state **Pending**, version `0.2.1` (Stable) **Pending Approval**.
- The Godot Asset Store is currently free-only and reviews submissions manually.
