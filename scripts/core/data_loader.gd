class_name DataLoader
extends RefCounted


static func load_json(path: String) -> Dictionary:
	var text: String = FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Could not parse JSON: %s" % path)
		return {}
	return parsed


## Returns { team_id: Team }
static func load_teams(path: String = "res://data/teams.json") -> Dictionary:
	var raw: Dictionary = load_json(path)
	var schema: Dictionary = raw["stat_schema"]
	var out: Dictionary = {}
	for td in raw["teams"]:
		var t: Team = Team.from_dict(td, schema)
		out[t.id] = t
	return out


## The league preset the tools use: the PRESET environment variable, else the 8-team "mini" league (tests stay fast).
static func preset_env() -> String:
	var p: String = OS.get_environment("PRESET")
	return p if p != "" else "mini"
