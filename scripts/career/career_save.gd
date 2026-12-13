class_name CareerSave
extends RefCounted
## Saving and loading careers: JSON files in user://career/<slot>.json.
##
## A file is {format, version, saved_at, meta, checksum, state}. Saving is careful: the new file is written to
## <slot>.tmp, the previous good file is kept as <slot>.bak, and only then does the new file take its place, so a crash
## at any point leaves a loadable file. Loading checks the format, the version and a checksum of the state; if the main
## file is damaged it falls back to the finished temp file and then the backup and says so. Older versions are upgraded
## one version at a time by migration functions (register_migration); a file from a NEWER version is refused.

const DIR: String = "user://career"
const FORMAT: String = "dyj-career"

## from_version -> Callable(state_dict) -> state_dict for the next version. Phase 0 has none (version 1 is the first);
## the tests register one to prove the hook works.
static var migrations: Dictionary = {}


static func register_migration(from_version: int, fn: Callable) -> void:
	migrations[from_version] = fn


static func clear_migrations() -> void:
	migrations = {}


static func safe_slot(slot: String) -> String:
	var out: String = ""
	for ch in slot.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-" else "_"
	return out if out != "" else "slot"


static func path_for(slot: String, ext: String = "json") -> String:
	return "%s/%s.%s" % [DIR, safe_slot(slot), ext]


static func _ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))


# --------------------------------------------------------------------- save

## Returns {ok, error, path, bytes}.
static func save(state: CareerState, slot: String) -> Dictionary:
	flush()
	return _write(state.to_dict(), state.summary(), slot)


## Saves without making the player wait: the state is copied now (about a tenth of a second) and the slow part (rounding,
## checksum, text, file) runs on a background thread. Every other save and load waits for it first (flush), so they never overlap.
static var _bg: Thread = null
static var _bg_result: Dictionary = {"ok": true, "error": ""}


static func save_async(state: CareerState, slot: String) -> void:
	flush()
	var snap: Dictionary = state.to_dict().duplicate(true)      # (isolated from the game, which goes on changing)
	var meta: Dictionary = state.summary()
	_bg = Thread.new()
	_bg.start(func() -> Dictionary: return _write(snap, meta, slot))


## Waits for a background save to finish; returns its result.
static func flush() -> Dictionary:
	if _bg != null:
		_bg_result = _bg.wait_to_finish()
		_bg = null
		if not bool(_bg_result.get("ok", true)):
			push_error("background save failed: %s" % String(_bg_result.get("error", "")))
	return _bg_result


static func _write(raw_state: Dictionary, meta: Dictionary, slot: String) -> Dictionary:
	_ensure_dir()
	var state_dict: Dictionary = CareerJson.tidy(raw_state)
	var payload: Dictionary = {
		"format": FORMAT, "version": CareerState.SAVE_VERSION, "saved_at": int(Time.get_unix_time_from_system()),
		"meta": meta, "checksum": CareerJson.canon(state_dict).sha256_text(), "state": state_dict,
	}
	var text: String = JSON.stringify(payload, "", true, true)
	var main: String = path_for(slot)
	var tmp: String = path_for(slot, "tmp")
	var bak: String = path_for(slot, "bak")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "cannot write %s (error %d)" % [tmp, FileAccess.get_open_error()], "path": main, "bytes": 0}
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(main):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(bak))
		DirAccess.rename_absolute(ProjectSettings.globalize_path(main), ProjectSettings.globalize_path(bak))
	var err: int = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(main))
	if err != OK:
		return {"ok": false, "error": "cannot move %s into place (error %d)" % [tmp, err], "path": main, "bytes": 0}
	return {"ok": true, "error": "", "path": main, "bytes": text.length()}


# --------------------------------------------------------------------- load

## Returns {ok, state, error, source ("main" | "temp" | "backup"), recovered (bool), migrated_from (int)}.
static func load_slot(slot: String) -> Dictionary:
	flush()
	var tried: Array = []
	for pair in [["main", "json"], ["temp", "tmp"], ["backup", "bak"]]:
		var path: String = path_for(slot, String(pair[1]))
		if not FileAccess.file_exists(path):
			continue
		var res: Dictionary = _read(path)
		if bool(res["ok"]):
			res["source"] = String(pair[0])
			res["recovered"] = String(pair[0]) != "main"
			return res
		tried.append("%s: %s" % [pair[0], res["error"]])
		if String(pair[0]) == "main" and String(res["error"]).begins_with("newer"):
			return res   # a file from a newer game: do not fall back to an older copy behind the player's back
	if tried.is_empty():
		return {"ok": false, "state": null, "error": "no save in slot '%s'" % slot, "source": "", "recovered": false, "migrated_from": 0}
	return {"ok": false, "state": null, "error": "; ".join(tried), "source": "", "recovered": false, "migrated_from": 0}


## JSON text to data, or null when it is not valid JSON (no error message on the console: a damaged save is expected).
static func _parse(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


static func _read(path: String) -> Dictionary:
	var bad: Dictionary = {"ok": false, "state": null, "error": "", "migrated_from": 0}
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		bad["error"] = "empty or unreadable file"
		return bad
	var parsed: Variant = _parse(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		bad["error"] = "not valid JSON (the file is damaged)"
		return bad
	var payload: Dictionary = parsed
	if String(payload.get("format", "")) != FORMAT:
		bad["error"] = "not a career save"
		return bad
	var version: int = int(payload.get("version", 0))
	if version > CareerState.SAVE_VERSION:
		bad["error"] = "newer save version %d (this game reads up to %d)" % [version, CareerState.SAVE_VERSION]
		return bad
	var state_dict: Variant = payload.get("state", null)
	if typeof(state_dict) != TYPE_DICTIONARY:
		bad["error"] = "the save has no state"
		return bad
	if CareerJson.canon(state_dict).sha256_text() != String(payload.get("checksum", "")):
		bad["error"] = "checksum mismatch (the file was changed or damaged)"
		return bad
	var d: Dictionary = state_dict
	var v: int = version
	while v < CareerState.SAVE_VERSION:
		if not migrations.has(v):
			bad["error"] = "no migration from version %d" % v
			return bad
		d = (migrations[v] as Callable).call(d)
		v += 1
	return {"ok": true, "state": CareerState.from_dict(d), "error": "", "migrated_from": version if version < CareerState.SAVE_VERSION else 0}


# ----------------------------------------------------------- slots and files

## [{slot, label, when, player, position, team, season, saved_at, version, league}] newest first.
static func list_slots() -> Array:
	flush()
	var out: Array = []
	var dir := DirAccess.open(DIR)
	if dir == null:
		return out
	for fn in dir.get_files():
		if not fn.ends_with(".json"):
			continue
		var parsed: Variant = _parse(FileAccess.get_file_as_string("%s/%s" % [DIR, fn]))
		if typeof(parsed) != TYPE_DICTIONARY or String(parsed.get("format", "")) != FORMAT:
			continue
		var meta: Dictionary = (parsed.get("meta", {}) as Dictionary).duplicate()
		meta["slot"] = fn.get_basename()
		meta["saved_at"] = int(parsed.get("saved_at", 0))
		meta["version"] = int(parsed.get("version", 0))
		out.append(meta)
	out.sort_custom(func(a, b) -> bool:
		if int(a["saved_at"]) != int(b["saved_at"]):
			return int(a["saved_at"]) > int(b["saved_at"])
		var sa: String = String(a["slot"])      # saved in the same second: the later slot number is the newer career
		var sb: String = String(b["slot"])
		return sa.length() > sb.length() or (sa.length() == sb.length() and sa > sb))
	return out


static func delete_slot(slot: String) -> void:
	flush()
	for ext in ["json", "tmp", "bak"]:
		var p: String = path_for(slot, ext)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


const MAX_SLOTS: int = 20

## The career the game is playing now (set when a career is loaded or created).
static var active_slot: String = "career_1"


## The slot the game itself uses. Tests set the CAREER_SLOT environment variable so they never touch a real career.
static func main_slot() -> String:
	var s: String = OS.get_environment("CAREER_SLOT")
	return s if s != "" else active_slot


## The most recently saved career ("" when there is none); a test slot when CAREER_SLOT is set.
static func latest_slot() -> String:
	var s: String = OS.get_environment("CAREER_SLOT")
	if s != "":
		return s if FileAccess.file_exists(path_for(s)) else ""
	var slots: Array = list_slots()
	return String(slots[0]["slot"]) if not slots.is_empty() else ""


## The first slot name that is not used yet (career_1, career_2, ...).
static func new_slot_name() -> String:
	var i: int = 1
	while FileAccess.file_exists(path_for("career_%d" % i)) or FileAccess.file_exists(path_for("career_%d" % i, "bak")):
		i += 1
	return "career_%d" % i


## A new career goes into its own slot, so no saved career is ever overwritten: makes it the active one and returns its name.
static func begin_new_slot() -> String:
	if OS.get_environment("CAREER_SLOT") == "":
		active_slot = new_slot_name()
	return main_slot()


static func slot_count() -> int:
	return list_slots().size()


## "Nov 28, 15:21" for a save time.
static func when_text(saved_at: int) -> String:
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(saved_at + int(Time.get_time_zone_from_system()["bias"]) * 60)
	var months: Array = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d, %02d:%02d" % [months[int(d["month"]) - 1], int(d["day"]), int(d["hour"]), int(d["minute"])]


## For tools that write or delete the main slot: refuses to run against the real career unless CAREER_SLOT names another slot.
static func test_slot_or_quit(tree: SceneTree) -> bool:
	if OS.get_environment("CAREER_SLOT") == "":
		print("Refusing to run: this tool writes the career slot. Set CAREER_SLOT=dyj_test (a slot that is not your real career).")
		tree.quit(2)
		return false
	return true
