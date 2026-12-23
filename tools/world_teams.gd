extends RefCounted
## Career-rosters mode for the headless balance tools (sim.gd, baseline_measure.gd).
## With PRESET set (e.g. PRESET=full, the 32-team world), the tools play the career rosters in data/career/rosters
## (depth charts filled the way a new career fills them) with the career's game options: regular-season overtime and
## the home team's stadium. Without PRESET they keep the six Quick Game teams of data/teams.json.
##   const WorldTeams = preload("res://tools/world_teams.gd")


## True when PRESET names a league preset: the tools then play that league's career rosters.
static func active() -> bool:
	return OS.get_environment("PRESET") != ""


## A label for the tool output: which teams were played.
static func label() -> String:
	return "career rosters, PRESET=%s" % OS.get_environment("PRESET") if active() else "Quick Game teams (data/teams.json)"


## Team id -> engine Team: the preset's career rosters when active(), else the Quick Game teams.
static func load_teams() -> Dictionary:
	if not active():
		return DataLoader.load_teams()
	var league: League = League.load_preset(OS.get_environment("PRESET"))
	var book: Dictionary = {}
	var out: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		out[String(tid)] = r.build_engine_team(book)
	return out


## The GameState.start() options for one game: in career-rosters mode the regular season's overtime.
static func game_options() -> Dictionary:
	return {"overtime": "regular"} if active() else {}


## After start(): in career-rosters mode the game is played in the home team's stadium (weather and wind), as in a career.
static func set_site(gs: GameState, home_id: String) -> void:
	if active():
		gs.set_stadium(home_id)


## The opponent of team `i` (of `ids`, sorted) in its g-th game: a rotation through every other team.
static func opponent(ids: Array, i: int, g: int) -> String:
	var n: int = ids.size()
	return String(ids[(i + 1 + g % (n - 1)) % n])


## Tuning runs only: TUNE='{"rules.pass_comp_shift": -0.02, "explosive.run.tail": 13}' sets playbook values for this process, so
## several settings can be measured side by side without editing data/playbook.json. Keys are dotted paths into the playbook's
## dictionaries (rules, explosive, situations, offense, ...); a list index is a number ("situations.rules.0.off.run").
static func apply_tune(pb: Playbook) -> void:
	var raw: String = OS.get_environment("TUNE")
	if raw == "":
		return
	var tune: Variant = JSON.parse_string(raw)
	if not (tune is Dictionary):
		push_error("TUNE is not a JSON object: " + raw)
		return
	for key in tune:
		var parts: PackedStringArray = String(key).split(".")
		var node: Variant = pb.get(parts[0])
		for i in range(1, parts.size() - 1):
			node = node[int(parts[i])] if node is Array else node[parts[i]]
		var last: String = parts[parts.size() - 1]
		if node is Array:
			node[int(last)] = tune[key]
		else:
			node[last] = tune[key]
	print("TUNE ", raw)
