class_name CareerCalendar
extends RefCounted
## Where a career is in time: a flat list of STEPS (one OTA block, one week, one playoff round, the draft ...) that
## repeats every season. A new career starts in the INTRO (create player, combine, draft, signing); after it comes
## season 1, then season 2, and so on. The step list comes from data/career/calendar.json and the league (how many
## weeks and playoff rounds), so a different league just makes a different list.
##
## Systems never move the calendar by themselves: whatever owns a step (the practice screen, the game runner, ...)
## calls advance() when its step is done. block(reason) stops advance() until unblock() (for example while a decision
## is pending), so a step cannot be skipped by accident.

signal step_changed(step: Dictionary)
signal season_changed(season: int)

const DATA_PATH: String = "res://data/career/calendar.json"

var league: League
var template: Dictionary = {}
var start_year: int = 2026        # the calendar year of the first draft / season
var season: int = 1               # the career's season number (1 = the first season after the draft)
var in_intro: bool = true
var step_index: int = 0
var blocked_by: String = ""
var advances: int = 0             # total steps taken (for the log and the tests)
var steps: Array = []             # the steps of the current segment (the intro, or one season)


static func create(lg: League, first_year: int = 2026, path: String = DATA_PATH) -> CareerCalendar:
	var cal := CareerCalendar.new()
	cal.league = lg
	cal.template = DataLoader.load_json(path)
	cal.start_year = first_year
	cal.season = 1
	cal.in_intro = true
	cal.step_index = 0
	cal._build_steps()
	return cal


# ------------------------------------------------------------------- steps

func _count(v: Variant) -> int:
	if typeof(v) == TYPE_STRING or typeof(v) == TYPE_STRING_NAME:
		match String(v):
			"regular_season_weeks":
				return league.regular_season_weeks()
			"playoff_rounds":
				return league.playoff_round_count()
		push_error("Unknown step count: %s" % String(v))
		return 1
	return int(v)


func _build_steps() -> void:
	steps = []
	var phases: Array = template.get("intro" if in_intro else "year", [])
	for ph in phases:
		if not in_intro and season == 1 and bool(ph.get("skip_first_year", false)):
			continue   # the first season starts after the draft: no review, league draft or free agency yet
		var n: int = _count(ph.get("steps", 1))
		for i in n:
			var st: Dictionary = {"phase": String(ph["id"]), "label": String(ph["label"]), "index": i + 1, "count": n, "unit": String(ph.get("unit", ""))}
			if String(ph["id"]) == "playoffs" and i < league.playoff_round_count():
				st["round_id"] = String(league.playoff_rounds()[i].get("id", ""))
				st["round_label"] = String(league.playoff_rounds()[i].get("label", ""))
			steps.append(st)


func current() -> Dictionary:
	var st: Dictionary = (steps[step_index] as Dictionary).duplicate()
	st["season"] = season
	st["year"] = year()
	st["intro"] = in_intro
	st["title"] = _title(st)
	return st


func _title(st: Dictionary) -> String:
	var unit: String = String(st.get("unit", ""))
	if st.has("round_label"):
		return String(st["round_label"])
	if int(st["count"]) > 1:
		return "%s: %s %d of %d" % [st["label"], unit if unit != "" else "step", int(st["index"]), int(st["count"])]
	return String(st["label"])


## The calendar year of the current season (the intro belongs to the year of the first draft).
func year() -> int:
	return start_year + season - 1


func is_phase(phase_id: String) -> bool:
	return String(steps[step_index]["phase"]) == phase_id


## The regular-season week of the current step (1-based), or 0 outside the regular season.
func week() -> int:
	return int(steps[step_index]["index"]) if is_phase("regular_season") else 0


func phase_ids() -> Array:
	var out: Array = []
	for st in steps:
		if out.is_empty() or out[out.size() - 1] != String(st["phase"]):
			out.append(String(st["phase"]))
	return out


func describe() -> String:
	var st: Dictionary = current()
	if in_intro:
		return "Before the draft, %d: %s" % [year(), st["title"]]
	return "Season %d (%d): %s" % [season, year(), st["title"]]


## How far through the current segment (0 to 1).
func progress() -> float:
	return float(step_index) / float(maxi(steps.size(), 1))


# ----------------------------------------------------------------- moving

func block(reason: String) -> void:
	blocked_by = reason


func unblock() -> void:
	blocked_by = ""


func is_blocked() -> bool:
	return blocked_by != ""


## Moves to the next step (the next season's first step after the last step of a season). Returns the new current
## step, or an empty dictionary when something is blocking the calendar.
func advance() -> Dictionary:
	if is_blocked():
		return {}
	advances += 1
	step_index += 1
	if step_index >= steps.size():
		if in_intro:
			in_intro = false   # the intro is over: season 1 begins
		else:
			season += 1
			season_changed.emit(season)
		step_index = 0
		_build_steps()
	var cur: Dictionary = current()
	step_changed.emit(cur)
	return cur


# -------------------------------------------------------------------- save

func to_dict() -> Dictionary:
	return {"start_year": start_year, "season": season, "in_intro": in_intro, "step_index": step_index,
			"blocked_by": blocked_by, "advances": advances}


static func from_dict(d: Dictionary, lg: League, path: String = DATA_PATH) -> CareerCalendar:
	var cal := CareerCalendar.new()
	cal.league = lg
	cal.template = DataLoader.load_json(path)
	cal.start_year = int(d.get("start_year", 2026))
	cal.season = int(d.get("season", 1))
	cal.in_intro = bool(d.get("in_intro", true))
	cal.blocked_by = String(d.get("blocked_by", ""))
	cal.advances = int(d.get("advances", 0))
	cal._build_steps()
	cal.step_index = clampi(int(d.get("step_index", 0)), 0, maxi(cal.steps.size() - 1, 0))
	return cal
