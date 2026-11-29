class_name League
extends RefCounted
## The structure of a career league: which teams, in which conferences and divisions, the roster limits, the schedule
## rule and the playoff bracket. Pure data from data/career/league.json (a "preset"); the 8-team mini-league and the
## 32-team league are two presets of the same structure. A save keeps its own copy of the preset (to_dict / from_dict),
## so editing the data file later does not change a career in progress.

var id: String = ""
var label: String = ""
var teams: Dictionary = {}          # team id -> {city, nickname}   (only the teams of this league)
var conferences: Array = []         # [{id, label, divisions: [{id, teams: [ids]}]}]
var roster_active: int = 53
var roster_practice_squad: int = 16
var schedule: Dictionary = {}       # {type, games, bye_weeks, weeks}
var playoffs: Dictionary = {}       # {per_conference, overtime, rounds: [...]}
var draft_rounds: int = 7


static func load_preset(preset_id: String, path: String = "res://data/career/league.json") -> League:
	var raw: Dictionary = DataLoader.load_json(path)
	var presets: Dictionary = raw.get("presets", {})
	if not presets.has(preset_id):
		push_error("Unknown league preset: %s" % preset_id)
		return null
	var lg := League.new()
	lg._fill(preset_id, presets[preset_id], raw.get("teams", {}))
	return lg


func _fill(preset_id: String, p: Dictionary, all_teams: Dictionary) -> void:
	id = preset_id
	label = String(p.get("label", preset_id))
	conferences = (p.get("conferences", []) as Array).duplicate(true)
	teams = {}
	for c in conferences:
		for d in c["divisions"]:
			for t in d["teams"]:
				teams[String(t)] = (all_teams.get(String(t), {"city": String(t), "nickname": ""}) as Dictionary).duplicate()
	roster_active = int(p.get("roster", {}).get("active", 53))
	roster_practice_squad = int(p.get("roster", {}).get("practice_squad", 16))
	schedule = (p.get("schedule", {}) as Dictionary).duplicate(true)
	playoffs = (p.get("playoffs", {}) as Dictionary).duplicate(true)
	draft_rounds = int(p.get("draft", {}).get("rounds", 7))


# ------------------------------------------------------------------ queries

## Team ids in conference / division order.
func team_ids() -> Array:
	var out: Array = []
	for c in conferences:
		for d in c["divisions"]:
			for t in d["teams"]:
				out.append(String(t))
	return out


func team_count() -> int:
	return teams.size()


func conference_of(team_id: String) -> String:
	for c in conferences:
		for d in c["divisions"]:
			if (d["teams"] as Array).has(team_id):
				return String(c["id"])
	return ""


func division_of(team_id: String) -> String:
	for c in conferences:
		for d in c["divisions"]:
			if (d["teams"] as Array).has(team_id):
				return String(d["id"])
	return ""


func teams_in_conference(conf_id: String) -> Array:
	var out: Array = []
	for c in conferences:
		if String(c["id"]) == conf_id:
			for d in c["divisions"]:
				for t in d["teams"]:
					out.append(String(t))
	return out


func teams_in_division(div_id: String) -> Array:
	for c in conferences:
		for d in c["divisions"]:
			if String(d["id"]) == div_id:
				return (d["teams"] as Array).duplicate()
	return []


func conference_ids() -> Array:
	return conferences.map(func(c): return String(c["id"]))


func display_name(team_id: String) -> String:
	var t: Dictionary = teams.get(team_id, {})
	return ("%s %s" % [t.get("city", team_id), t.get("nickname", "")]).strip_edges()


## Weeks in the regular season calendar (games plus bye weeks).
func regular_season_weeks() -> int:
	return int(schedule.get("weeks", int(schedule.get("games", 14)) + int(schedule.get("bye_weeks", 1))))


func games_per_team() -> int:
	return int(schedule.get("games", 14))


func playoff_rounds() -> Array:
	return (playoffs.get("rounds", []) as Array)


func playoff_round_count() -> int:
	return playoff_rounds().size()


func playoff_overtime() -> bool:
	return bool(playoffs.get("overtime", true))


# --------------------------------------------------------------- validation

## A list of problems with this league definition (empty = valid).
func validate() -> Array:
	var errs: Array = []
	if conferences.is_empty():
		errs.append("no conferences")
	var seen: Dictionary = {}
	var sizes: Array = []
	for c in conferences:
		var n: int = 0
		for d in c["divisions"]:
			if (d["teams"] as Array).is_empty():
				errs.append("division %s has no teams" % String(d["id"]))
			for t in d["teams"]:
				n += 1
				if seen.has(String(t)):
					errs.append("team %s appears twice" % String(t))
				seen[String(t)] = true
		sizes.append(n)
	for s in sizes:
		if s != sizes[0]:
			errs.append("conferences have different sizes %s" % str(sizes))
			break
	var n_teams: int = team_count()
	if n_teams % 2 != 0:
		errs.append("an odd number of teams (%d) cannot all play every week" % n_teams)
	var per_conf: int = int(playoffs.get("per_conference", 0))
	if not sizes.is_empty() and per_conf > int(sizes[0]):
		errs.append("%d playoff seeds per conference but only %d teams" % [per_conf, int(sizes[0])])
	if playoff_round_count() == 0:
		errs.append("no playoff rounds")
	var kind: String = String(schedule.get("type", ""))
	var games: int = games_per_team()
	if kind == "double_round_robin" and games != 2 * (n_teams - 1):
		errs.append("a double round robin of %d teams is %d games, not %d" % [n_teams, 2 * (n_teams - 1), games])
	if kind == "division_rotation":
		for c2 in conferences:
			if (c2["divisions"] as Array).size() != 4:
				errs.append("the division rotation needs 4 divisions in each conference")
			for d2 in c2["divisions"]:
				if (d2["teams"] as Array).size() != 4:
					errs.append("the division rotation needs 4 teams in division %s" % String(d2["id"]))
		if games != 17:
			errs.append("the division rotation is 17 games")
	if regular_season_weeks() < games + int(schedule.get("bye_weeks", 0)):
		errs.append("%d weeks cannot hold %d games and %d bye(s)" % [regular_season_weeks(), games, int(schedule.get("bye_weeks", 0))])
	return errs


## Teams of this league that have no roster in `loaded` (a DataLoader.load_teams() dictionary) yet.
func missing_rosters(loaded: Dictionary) -> Array:
	var out: Array = []
	for t in team_ids():
		if not loaded.has(t):
			out.append(t)
	return out


# ------------------------------------------------------------------- save

func to_dict() -> Dictionary:
	return {
		"id": id, "label": label, "conferences": conferences.duplicate(true), "teams": teams.duplicate(true),
		"roster": {"active": roster_active, "practice_squad": roster_practice_squad},
		"schedule": schedule.duplicate(true), "playoffs": playoffs.duplicate(true), "draft": {"rounds": draft_rounds},
	}


static func from_dict(d: Dictionary) -> League:
	var lg := League.new()
	lg.id = String(d.get("id", ""))
	lg.label = String(d.get("label", ""))
	lg.conferences = (d.get("conferences", []) as Array).duplicate(true)
	lg.teams = (d.get("teams", {}) as Dictionary).duplicate(true)
	lg.roster_active = int(d.get("roster", {}).get("active", 53))
	lg.roster_practice_squad = int(d.get("roster", {}).get("practice_squad", 16))
	lg.schedule = (d.get("schedule", {}) as Dictionary).duplicate(true)
	lg.playoffs = (d.get("playoffs", {}) as Dictionary).duplicate(true)
	lg.draft_rounds = int(d.get("draft", {}).get("rounds", 7))
	# JSON turns whole numbers into floats: put the integers back
	lg.schedule = CareerJson.ints(lg.schedule)
	lg.playoffs = CareerJson.ints(lg.playoffs)
	return lg
