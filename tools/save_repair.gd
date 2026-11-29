extends SceneTree
## Repairs a save whose checksum no longer matches only because of float digits (the 0.8240000000000001 problem): reads the file
## without the checksum test, makes sure the state loads and re-saves it (rounded). Keeps a copy first.
##   CAREER_SLOT=career_1 godot --headless --path . --script res://tools/save_repair.gd
func _initialize() -> void:
	var slot: String = OS.get_environment("CAREER_SLOT")
	var path: String = CareerSave.path_for(slot)
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(payload) != TYPE_DICTIONARY or typeof(payload.get("state")) != TYPE_DICTIONARY:
		print("REPAIR: cannot read ", path)
		quit(1)
		return
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path) + ".before_repair")
	var st: CareerState = CareerState.from_dict(payload["state"])
	var r: Dictionary = CareerSave.save(st, slot)
	var chk: Dictionary = CareerSave.load_slot(slot)
	print("REPAIR: saved ", r["ok"], ", loads again: ", chk["ok"], " ", chk["error"])
	quit(0)
