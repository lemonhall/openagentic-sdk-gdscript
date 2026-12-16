extends SceneTree

const T := preload("res://tests/_test_util.gd")

func _init() -> void:
	var BankScript = load("res://addons/openagentic/memory/OAMemoryBank.gd")
	if BankScript == null:
		T.fail_and_quit(self, "Missing OAMemoryBank.gd")
		return

	var clock := {"t": 1000000.0}
	var host_data: Dictionary = {}
	var cfg: Dictionary = {
		"clock": func() -> float: return clock.t,
		"labels": {
			"milestones_heading": "【一直记得的事】",
			"events_heading": "【最近记得的事】",
			"note_prefix": "记下的事：",
			"milestone_area_format": "（%s）",
			"just_now": "刚刚",
			"minutes_ago": "%d 分钟前",
			"hours_ago": "%d 小时前",
			"days_ago": "%d 天前",
		},
		"note_daily_cap": 2,
	}
	var bank = BankScript.new(host_data, cfg)
	if not T.require_true(self, host_data.has("events") and host_data.has("milestones"), "bank must initialise the shared host dictionary in place"):
		return

	# trivial event, important event, milestone, note
	bank.record_event("kill", "击杀了 沉沦魔 ×3", 1, {"area": "冰冷之原"})
	var boss_ev: Dictionary = bank.record_event("boss", "击杀首领：安达利尔", 4, {"area": "地下墓穴"})
	if not T.require_true(self, bank.record_milestone("boss_andariel", "首次击败首领：安达利尔", 4, "地下墓穴"), "first milestone should be stored"):
		return
	if not T.require_true(self, not bank.record_milestone("boss_andariel", "duplicate", 4, ""), "milestone key must be unique"):
		return
	if not T.require_true(self, bank.remember_note("玩家说他怕蜘蛛", 3, "罗格营地"), "note should be stored"):
		return
	if not T.require_true(self, bank.remember_note("玩家说他怕蜘蛛", 3, "罗格营地"), "duplicate note should be accepted as refresh"):
		return
	var note_count := 0
	for e in host_data["events"]:
		if str(e.get("kind", "")) == "note":
			note_count += 1
	if not T.require_true(self, note_count == 1, "duplicate note must not create another event"):
		return

	# decay math: importance 1 half-life 480 s, importance 4 half-life 30 days
	if not T.require_true(self, absf(bank.decay_strength({"importance": 1, "ts": 0.0}, 480.0) - 0.5) < 0.0001, "importance 1 half-life should be 480 s"):
		return
	if not T.require_true(self, bank.decay_strength({"importance": 4, "ts": 0.0}, 480.0) > 0.99, "importance 4 should barely decay in 8 min"):
		return

	# rendering now: Chinese headings + all three memories
	var ctx0: String = bank.render_context()
	for needle in ["【一直记得的事】", "【最近记得的事】", "首次击败首领：安达利尔", "击杀首领：安达利尔", "击杀了 沉沦魔 ×3", "记下的事：玩家说他怕蜘蛛"]:
		if not T.require_true(self, ctx0.contains(needle), "render should contain " + needle):
			return

	# after one hour: trivial kill is pruned, boss milestone/event + note remain
	clock.t += 3600.0
	var ctx1: String = bank.render_context()
	if not T.require_true(self, not ctx1.contains("沉沦魔"), "trivial kill should be forgotten after an hour"):
		return
	if not T.require_true(self, ctx1.contains("首次击败首领：安达利尔") and ctx1.contains("击杀首领：安达利尔"), "boss memory should survive an hour"):
		return
	if not T.require_true(self, ctx1.contains("记下的事：玩家说他怕蜘蛛"), "note importance 3 should survive an hour"):
		return
	if not T.require_true(self, ctx1.contains("30 分钟前") or ctx1.contains("1 小时前"), "custom relative time labels should be used"):
		return

	# note daily cap (configured to 2)
	if not T.require_true(self, bank.remember_note("第二件事", 3), "second note in day should be stored"):
		return
	if not T.require_true(self, not bank.remember_note("第三件事", 3), "third note in day should hit the daily cap"):
		return

	# shared dictionary is updated in place and round-trips through JSON
	var before_n: int = (host_data["events"] as Array).size()
	var temp_path := "user://oa_memory_bank_test_%s_%s.json" % [str(OS.get_process_id()), str(int(Time.get_unix_time_from_system() * 1000.0))]
	if not T.require_true(self, bank.save_file(temp_path), "save_file should succeed"):
		return
	var loaded = BankScript.load_file(temp_path, {"clock": func() -> float: return clock.t})
	if not T.require_true(self, loaded != null and loaded.snapshot().size() == before_n, "loaded bank should contain the same number of events"):
		return
	if not T.require_true(self, loaded.has_milestone("boss_andariel") and loaded.render_context().contains("首次击败首领：安达利尔"), "milestone should round-trip through JSON"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))

	# runtime integration: an injected memory bank contributes to the system preamble
	var RuntimeScript = load("res://addons/openagentic/runtime/OAAgentRuntime.gd")
	var rt = RuntimeScript.new(null, null, null, null, "gpt-test", null, bank)
	rt.set_system_prompt("base prompt")
	var preamble: String = rt._build_system_preamble("slot_memory_test", "npc_memory_test")
	if not T.require_true(self, preamble.contains("base prompt") and preamble.contains("Memory:") and preamble.contains("首次击败首领：安达利尔"), "runtime preamble should include the injected memory bank"):
		return
	T.pass_and_quit(self)
