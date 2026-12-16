extends RefCounted
class_name OAMemoryBank
## Generic agent memory for Godot games.
##
## Two layers:
##   events     - timestamped moments that decay with an Ebbinghaus-style curve.
##                Importance 1..4 maps to configurable half-lives (defaults:
##                8 min / 45 min / 12 h / 30 days).
##   milestones - permanent first-time / story beats keyed by a unique key
##                (boss_first_<id>, quest_done_<id>, ...). Never decay.
##   notes      - deliberate "remember this" notes (kind == "note"), decay by
##                importance and are rate-limited per day.
##
## This class knows nothing about a specific game: who records what, wording,
## and when the bank is saved are host decisions. Pass an existing Dictionary as
## initial_data to keep the bank inside the host's own save data (recommended
## for games whose saves can be rolled back). Or use load_file()/save_file()
## for a standalone JSON store.
##
## Usage:
##   var bank := OAMemoryBank.new(host_save_dict.get("memory", {}))
##   bank.record_event("combat", "Defeated the first boss", 4, {"area": "Cave"})
##   bank.record_milestone("boss_first_cave", "First boss defeated", 4, "Cave")
##   var context := bank.render_context()
##   host_save_dict["memory"] = bank.data

const DEFAULT_HALF_LIFE := {1: 480.0, 2: 2700.0, 3: 43200.0, 4: 2592000.0}
const DEFAULT_LABELS := {
	"milestones_heading": "Milestones",
	"events_heading": "Recent memories",
	"note_prefix": "Note: ",
	"milestone_area_format": " (%s)",
	"just_now": "just now",
	"minutes_ago": "%d min ago",
	"hours_ago": "%d h ago",
	"days_ago": "%d d ago",
}

var data: Dictionary = {"events": [], "milestones": {}}
var half_life: Dictionary = DEFAULT_HALF_LIFE.duplicate()
var labels: Dictionary = DEFAULT_LABELS.duplicate()
var prune_below: float = 0.05
var render_below: float = 0.12
var max_events: int = 80
var max_milestones: int = 80
var max_render_events: int = 12
var max_render_milestones: int = 10
var max_render_chars: int = 1400
var note_min_importance: int = 2
var note_daily_cap: int = 8
var note_dedupe_window: float = 300.0
var _clock: Callable = Callable()


func _init(initial_data = null, config: Dictionary = {}) -> void:
	if initial_data is Dictionary:
		data = initial_data
	_ensure_data()
	if config.get("half_life") is Dictionary:
		for k in (config["half_life"] as Dictionary).keys():
			half_life[int(k)] = float(config["half_life"][k])
	if config.get("labels") is Dictionary:
		for k in (config["labels"] as Dictionary).keys():
			labels[str(k)] = config["labels"][k]
	for key in ["prune_below", "render_below", "max_events", "max_milestones", "max_render_events", "max_render_milestones", "max_render_chars", "note_min_importance", "note_daily_cap", "note_dedupe_window"]:
		if config.has(key):
			if key.begins_with("max_") or key in ["note_min_importance", "note_daily_cap"]:
				set(key, int(config[key]))
			else:
				set(key, float(config[key]))
	if config.get("clock") is Callable:
		_clock = config["clock"]


func _ensure_data() -> void:
	if not (data.get("events") is Array):
		data["events"] = []
	if not (data.get("milestones") is Dictionary):
		data["milestones"] = {}


func now() -> float:
	if _clock.is_valid():
		return float(_clock.call())
	return Time.get_unix_time_from_system()


## Strength in [0, 1]; 0.5 means half forgotten.
func decay_strength(ev: Dictionary, at: float = -1.0) -> float:
	if at < 0.0:
		at = now()
	var imp: int = clampi(int(ev.get("importance", 1)), 1, 4)
	var age: float = maxf(0.0, at - float(ev.get("ts", at)))
	var half: float = maxf(0.001, float(half_life.get(imp, half_life[1])))
	return pow(0.5, age / half)


func prune(at: float = -1.0) -> void:
	if at < 0.0:
		at = now()
	var events: Array = data["events"]
	var keep: Array = []
	for ev in events:
		if ev is Dictionary and decay_strength(ev, at) >= prune_below:
			keep.append(ev)
	if keep.size() > max_events:
		keep.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa := decay_strength(a, at)
			var sb := decay_strength(b, at)
			if is_equal_approx(sa, sb):
				return float(a.get("ts", 0.0)) > float(b.get("ts", 0.0))
			return sa > sb
		)
		keep = keep.slice(0, max_events)
	events.clear()
	events.append_array(keep)
	_prune_milestones()


func _prune_milestones() -> void:
	var ms: Dictionary = data["milestones"]
	if ms.size() <= max_milestones:
		return
	var keys: Array = ms.keys()
	keys.sort_custom(func(a, b) -> bool:
		var ma = ms[a]
		var mb = ms[b]
		if not (ma is Dictionary) or not (mb is Dictionary):
			return false
		var ia := int(ma.get("importance", 3))
		var ib := int(mb.get("importance", 3))
		if ia != ib:
			return ia > ib
		return float(ma.get("ts", 0.0)) > float(mb.get("ts", 0.0))
	)
	for k in keys.slice(max_milestones, keys.size()):
		ms.erase(k)


## Record a decaying event. `extra` fields are merged into the event dictionary
## (e.g. {"area": "Cave", "count": 2}). Returns the stored event.
func record_event(kind: String, text: String, importance: int = 1, extra: Dictionary = {}, ts: float = -1.0) -> Dictionary:
	_ensure_data()
	if ts < 0.0:
		ts = now()
	var ev: Dictionary = {"kind": kind, "importance": clampi(importance, 1, 4), "ts": ts, "text": text.substr(0, 180)}
	for k in extra.keys():
		if k != "kind" and k != "importance" and k != "ts" and k != "text":
			ev[k] = extra[k]
	(data["events"] as Array).append(ev)
	prune(ts)
	return ev


## Record a permanent milestone. Keys are unique: the first call wins and later
## calls return false. Use namespaced keys like "boss_first_<id>".
func record_milestone(key: String, text: String, importance: int = 3, area: String = "", ts: float = -1.0) -> bool:
	_ensure_data()
	var ms: Dictionary = data["milestones"]
	if ms.has(key):
		return false
	if ts < 0.0:
		ts = now()
	ms[key] = {"text": text.substr(0, 180), "importance": clampi(importance, 1, 4), "area": area, "ts": ts}
	_prune_milestones()
	return true


func has_milestone(key: String) -> bool:
	_ensure_data()
	return (data["milestones"] as Dictionary).has(key)


func events() -> Array:
	_ensure_data()
	return data["events"]


func milestones() -> Dictionary:
	_ensure_data()
	return data["milestones"]


func clear() -> void:
	_ensure_data()
	data["events"] = []
	data["milestones"] = {}


## Deliberately remember a player-shared fact/promise/joke. Importance 2..4.
## Identical text within `note_dedupe_window` seconds refreshes the timestamp;
## at most `note_daily_cap` notes per rolling 24 h.
func remember_note(text: String, importance: int = 3, area: String = "") -> bool:
	_ensure_data()
	var t := text.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ").substr(0, 200)
	if t == "":
		return false
	var at := now()
	var events: Array = data["events"]
	for i in range(events.size() - 1, -1, -1):
		var ev = events[i]
		if ev is Dictionary and str(ev.get("kind", "")) == "note" and str(ev.get("text", "")) == t:
			if at - float(ev.get("ts", 0.0)) <= note_dedupe_window:
				ev["ts"] = at
				return true
	var recent := 0
	for ev2 in events:
		if ev2 is Dictionary and str(ev2.get("kind", "")) == "note" and at - float(ev2.get("ts", 0.0)) < 86400.0:
			recent += 1
	if recent >= note_daily_cap:
		return false
	var imp := clampi(importance, note_min_importance, 4)
	record_event("note", t, imp, {"area": area}, at)
	return true


func _format_age(age: float) -> String:
	if age < 60.0:
		return str(labels.get("just_now", "just now"))
	if age < 3600.0:
		return str(labels.get("minutes_ago", "%d min ago")) % int(age / 60.0)
	if age < 86400.0:
		return str(labels.get("hours_ago", "%d h ago")) % int(age / 3600.0)
	return str(labels.get("days_ago", "%d d ago")) % int(age / 86400.0)


func _format_event(ev: Dictionary, at: float) -> String:
	var age: float = maxf(0.0, at - float(ev.get("ts", at)))
	var parts := PackedStringArray([_format_age(age)])
	var area := str(ev.get("area", ""))
	if area != "":
		parts.append(area)
	var txt := str(ev.get("text", ""))
	if str(ev.get("kind", "")) == "note":
		txt = str(labels.get("note_prefix", "Note: ")) + txt
	parts.append(txt)
	return "- " + " · ".join(parts)


func _format_milestone(m: Dictionary) -> String:
	var txt := str(m.get("text", ""))
	var area := str(m.get("area", ""))
	if area != "":
		txt += str(labels.get("milestone_area_format", " (%s)")) % area
	return "- " + txt


## Render the memory block for a system prompt. Permanent milestones come
## first, then decaying events, within line/character budgets.
func render_context(max_chars: int = -1) -> String:
	_ensure_data()
	if max_chars < 0:
		max_chars = max_render_chars
	var at := now()
	var events: Array = data["events"]
	prune(at)
	var evs: Array = []
	for ev in events:
		if ev is Dictionary and decay_strength(ev, at) >= render_below:
			evs.append(ev)
	evs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := decay_strength(a, at)
		var sb := decay_strength(b, at)
		if is_equal_approx(sa, sb):
			return float(a.get("ts", 0.0)) > float(b.get("ts", 0.0))
		return sa > sb
	)
	if evs.size() > max_render_events:
		evs = evs.slice(0, max_render_events)
	var ms: Array = []
	var ms_all: Dictionary = data["milestones"]
	for k in ms_all.keys():
		var m = ms_all[k]
		if m is Dictionary:
			ms.append(m)
	ms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ia := int(a.get("importance", 3))
		var ib := int(b.get("importance", 3))
		if ia != ib:
			return ia > ib
		return float(a.get("ts", 0.0)) > float(b.get("ts", 0.0))
	)
	if ms.size() > max_render_milestones:
		ms = ms.slice(0, max_render_milestones)
	var lines := PackedStringArray()
	var used := 0
	if not ms.is_empty():
		var heading := str(labels.get("milestones_heading", "Milestones"))
		lines.append(heading)
		used += heading.length() + 1
		for m in ms:
			var line := _format_milestone(m)
			if line == "":
				continue
			if used + line.length() + 1 > max_chars and lines.size() > 1:
				break
			lines.append(line)
			used += line.length() + 1
	if not evs.is_empty():
		var heading2 := str(labels.get("events_heading", "Recent memories"))
		lines.append(heading2)
		used += heading2.length() + 1
		for ev in evs:
			var line2 := _format_event(ev, at)
			if line2 == "":
				continue
			if used + line2.length() + 1 > max_chars and lines.size() > 1:
				break
			lines.append(line2)
			used += line2.length() + 1
	return "\n".join(lines)


func snapshot() -> Array:
	_ensure_data()
	return (data["events"] as Array).duplicate(true)


func snapshot_milestones() -> Dictionary:
	_ensure_data()
	return (data["milestones"] as Dictionary).duplicate(true)


func to_dict() -> Dictionary:
	_ensure_data()
	return data


## Standalone JSON persistence helpers (optional; hosts may instead keep
## `data` inside their own save). Returns true on a successful write.
func save_file(path: String) -> bool:
	_ensure_data()
	var abs := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs.get_base_dir())
	var f := FileAccess.open(abs, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


## Load a bank from a JSON file. A missing/invalid file yields an empty bank.
## `config` is the same configuration dictionary accepted by _init().
static func load_file(path: String, config: Dictionary = {}):
	var parsed = null
	var abs := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs) or FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else FileAccess.open(abs, FileAccess.READ)
		if f != null:
			var txt := f.get_as_text()
			f.close()
			parsed = JSON.parse_string(txt)
	var script: GDScript = load("res://addons/openagentic/memory/OAMemoryBank.gd")
	return script.new(parsed if parsed is Dictionary else {}, config)
