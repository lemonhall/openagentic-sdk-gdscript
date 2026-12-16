extends SceneTree

const T := preload("res://tests/_test_util.gd")

func _init() -> void:
	var StoreScript := load("res://addons/openagentic/core/OAJsonlNpcSessionStore.gd")
	var RegistryScript := load("res://addons/openagentic/core/OAToolRegistry.gd")
	var GateScript := load("res://addons/openagentic/core/OAAskOncePermissionGate.gd")
	var RunnerScript := load("res://addons/openagentic/core/OAToolRunner.gd")
	var RuntimeScript := load("res://addons/openagentic/runtime/OAAgentRuntime.gd")
	if StoreScript == null or RegistryScript == null or GateScript == null or RunnerScript == null or RuntimeScript == null:
		T.fail_and_quit(self, "Missing runtime/core classes")
		return

	var save_id: String = "slot_provider_error_%s_%s" % [str(OS.get_process_id()), str(int(Time.get_unix_time_from_system() * 1000.0))]
	var store = StoreScript.new(save_id)
	var tools = RegistryScript.new()
	var gate = GateScript.new(func(_q: Dictionary, _ctx: Dictionary) -> bool:
		return true
	)
	var runner = RunnerScript.new(tools, gate, store)

	# A provider that only reports a done error must surface as provider_error
	# with the original error text, not be swallowed into no_output by the
	# callback's by-value String capture.
	var fake_provider := {"name": "fake"}
	fake_provider["stream"] = func(_req: Dictionary, on_event: Callable) -> void:
		on_event.call({"type": "done", "error": "connect_timeout"})

	var rt = RuntimeScript.new(store, runner, tools, fake_provider, "gpt-test")
	var npc_id := "npc_1"
	var observed: Array = []
	await rt.run_turn(npc_id, "hello", func(ev: Dictionary) -> void:
		observed.append(ev)
	)

	var events: Array = store.read_events(npc_id)
	var results: Array = events.filter(func(e): return typeof(e) == TYPE_DICTIONARY and e.get("type", "") == "result")
	if not T.require_true(self, results.size() == 1, "expected exactly one result event"):
		return
	var r0: Dictionary = results[0]
	if not T.require_true(self, str(r0.get("stop_reason", "")) == "provider_error", "provider error should use stop_reason=provider_error, got %s" % str(r0.get("stop_reason", ""))):
		return
	if not T.require_true(self, str(r0.get("error", "")) == "connect_timeout", "original provider error text should be preserved"):
		return
	if not T.require_true(self, observed.any(func(e): return typeof(e) == TYPE_DICTIONARY and e.get("type", "") == "result" and str(e.get("stop_reason", "")) == "provider_error"), "on_event should receive the provider_error result"):
		return
	T.pass_and_quit(self)
