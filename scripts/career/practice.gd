class_name Practice
extends RefCounted
## The weekly practice menu (data/career/practice.json). One block is one choice; its effects are experience in the xp bank,
## scheme mastery, coach trust, fatigue (which sets game-day readiness), a film-study bonus for the coming game and a
## conditioning level. Everything the player has "in the week" lives in rec.prep.
##
## rec.prep: {fatigue, readiness, film_for (opponent id), film_bonus, conditioning (blocks), focus {stat: blocks},
##   grades [recent game grades], tier_weeks, blocks_done, last_note}

const DATA_PATH: String = "res://data/career/practice.json"
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader.load_json(DATA_PATH)
	return _data


static func options() -> Array:
	return data()["options"]


static func option(id: String) -> Dictionary:
	for o in options():
		if String(o["id"]) == id:
			return o
	return {}


static func clusters(position: String) -> Array:
	return (data()["clusters"] as Dictionary).get(position, [])


static func blocks_per_week() -> int:
	return int(data()["blocks_per_week"])


static func prep_of(rec: PlayerRecord) -> Dictionary:
	if rec.prep.is_empty():
		rec.prep = {"fatigue": 0.0, "readiness": 100.0, "film_for": "", "film_bonus": 0.0, "conditioning": 0, "focus": {}, "grades": [], "tier_weeks": 0, "blocks_done": 0}
		rec.scheme_mastery = CareerJson.q(maxf(rec.scheme_mastery, float(data()["mastery"]["start"])), 2)
	return rec.prep


## Is there a veteran at his position the player can study with?
static func has_vet(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> bool:
	var g: String = rec.position
	for id in roster.active_ids:
		var other: PlayerRecord = book[id]
		if other.id != rec.id and other.position == g and other.age >= 27 and CareerProgression.overall(other) >= CareerProgression.overall(rec) - 2.0:
			return true
	return false


## The options available this block (the film study only in a game week, the vet only with a vet on the roster).
static func available(rec: PlayerRecord, book: Dictionary, roster: TeamRoster, game_week: bool) -> Array:
	var out: Array = []
	var hurt: bool = not InjuryCare.available(rec)
	for o in options():
		if hurt != bool(o.get("injured_only", false)):
			continue          # injured: only rehabilitation; healthy: everything but rehabilitation
		if bool(o.get("weekly_only", false)) and not game_week:
			continue
		if bool(o.get("needs_vet", false)) and not has_vet(rec, book, roster):
			continue
		out.append(o)
	return out


## Does one block. `cluster_id` is the technique cluster (technique / scout team), `opponent` the film-study target.
## Returns {text}.
static func do_block(rec: PlayerRecord, option_id: String, cluster_id: String, opponent: String = "") -> Dictionary:
	var p: Dictionary = prep_of(rec)
	var o: Dictionary = option(option_id)
	if o.is_empty():
		return {"text": "Nothing happens."}
	var d: Dictionary = data()
	p["blocks_done"] = int(p["blocks_done"]) + 1
	if option_id == "rehab" and not rec.injury.is_empty():
		rec.injury["blocks_step"] = int(rec.injury.get("blocks_step", 0)) + 1
		rec.injury["rehab_blocks"] = int(rec.injury.get("rehab_blocks", 0)) + 1
	var xp: float = float(o["xp"])
	if option_id == "study_vet" and rec.age <= 22:
		xp *= 1.3
	rec.xp_bank = CareerJson.q(rec.xp_bank + xp, 2)
	var m: Dictionary = d["mastery"]
	var gain: float = float(o["mastery"]) * maxf(0.0, 1.0 - rec.scheme_mastery / float(m["diminish"]))
	rec.scheme_mastery = CareerJson.q(minf(100.0, rec.scheme_mastery + gain), 2)
	rec.coach_trust = CareerJson.q(clampf(rec.coach_trust + float(o["trust"]), 0.0, 100.0), 2)
	p["fatigue"] = CareerJson.q(maxf(0.0, float(p["fatigue"]) + float(o["fatigue"])), 2)
	if float(o["film"]) > 0.0 and opponent != "":
		p["film_for"] = opponent
		p["film_bonus"] = float(o["film"])
	if option_id == "conditioning":
		p["conditioning"] = int(p["conditioning"]) + 1
	if bool(o.get("needs_cluster", false)):
		var focus: Dictionary = p["focus"]
		for c in clusters(rec.position):
			if String(c["id"]) == cluster_id:
				for st in c["stats"]:
					focus[st] = float(focus.get(st, 0.0)) + float(o.get("focus_weight", 1.0))
				break
		p["focus"] = focus
	return {"text": "%s: +%d xp%s" % [String(o["label"]), roundi(xp), (", mastery +%.1f" % gain) if gain >= 0.5 else ""]}


## End of a game week's practice: readiness for the game from this week's fatigue.
static func ready_for_game(rec: PlayerRecord) -> float:
	var p: Dictionary = prep_of(rec)
	var r: Dictionary = data()["readiness"]
	var over: float = maxf(0.0, float(p["fatigue"]) - float(r["fatigue_free"]))
	var rd: float = clampf(100.0 - float(r["per_fatigue"]) * over, float(r["floor"]), 100.0)
	rd = CareerJson.q(rd, 2)
	p["readiness"] = rd
	return rd


## After the game week: fatigue carries over a little, film bonus is used up, mastery slips a little.
static func end_week(rec: PlayerRecord) -> void:
	var p: Dictionary = prep_of(rec)
	p["fatigue"] = CareerJson.q(float(p["fatigue"]) * float(data()["readiness"]["carry"]), 2)
	p["film_for"] = ""
	p["film_bonus"] = 0.0
	rec.scheme_mastery = CareerJson.q(maxf(0.0, rec.scheme_mastery - float(data()["mastery"]["weekly_decay"])), 2)
	rec.coach_trust = CareerJson.q(rec.coach_trust + (float(data()["trust"]["center"]) - rec.coach_trust) * float(data()["trust"]["decay"]) * 0.1, 2)


## Rating points on the user's own reps this game: a learning penalty below 80 mastery, plus the film bonus for the opponent.
static func game_bonus(rec: PlayerRecord, opponent: String) -> float:
	var p: Dictionary = prep_of(rec)
	var m: Dictionary = data()["mastery"]
	var pen: float = float(m["max_penalty"]) * clampf(1.0 - rec.scheme_mastery / float(m["full_at"]), 0.0, 1.0)
	var film: float = float(p["film_bonus"]) if String(p["film_for"]) == opponent and opponent != "" else 0.0
	return film - pen


## The drain multiplier from conditioning (below 1.0 is better).
static func stamina_mult(rec: PlayerRecord) -> float:
	var c: Dictionary = data()["conditioning"]
	var frac: float = clampf(float(prep_of(rec)["conditioning"]) / float(c["max_blocks"]), 0.0, 1.0)
	return 1.0 - float(c["max_effect"]) * frac


## After a game: experience, mastery from snaps, trust from the grade, recent grades for the coaches.
## `weight` is 1.0 for a league game, less for a practice squad game.
static func after_game(rec: PlayerRecord, snaps: int, grade: float, weight: float) -> Dictionary:
	var p: Dictionary = prep_of(rec)
	var g: Dictionary = data()["game_xp"]
	var xp: float = 0.0
	if snaps > 0:
		xp = game_xp(snaps, grade) * weight
	xp = CareerJson.q(xp, 2)
	rec.xp_bank = CareerJson.q(rec.xp_bank + xp, 2)
	p["game_xp"] = CareerJson.q(float(p.get("game_xp", 0.0)) + xp, 2)     # this season's share of the bank earned in games
	var m: Dictionary = data()["mastery"]
	rec.scheme_mastery = CareerJson.q(minf(100.0, rec.scheme_mastery + float(snaps) * float(m["per_snap"]) * maxf(0.0, 1.0 - rec.scheme_mastery / float(m["diminish"]))), 2)
	if snaps > 0:
		rec.coach_trust = CareerJson.q(clampf(rec.coach_trust + (grade - float(g["grade_center"])) * float(data()["trust"]["per_grade_point"]), 0.0, 100.0), 2)
		var grades: Array = p["grades"]
		grades.append({"g": CareerJson.q(grade, 1), "w": weight})
		if grades.size() > 6:
			grades = grades.slice(grades.size() - 6)
		p["grades"] = grades
	return {"xp": xp}


## Experience from one game's snaps at a grade (before the practice squad weight): a full game counts about like a hard
## practice week, a little less per snap past the knee.
static func game_xp(snaps: int, grade: float) -> float:
	var g: Dictionary = data()["game_xp"]
	var knee: float = float(g["knee_snaps"])
	var n: float = float(snaps)
	var base: float = minf(n, knee) * float(g["base_per_snap"]) + maxf(0.0, n - knee) * float(g["tail_per_snap"])
	var f: float = clampf(1.0 + (grade - float(g["grade_center"])) / (2.0 * float(g["grade_scale"])), float(g["grade_min"]), float(g["grade_max"]))
	return clampf(base * f, 0.0, float(g["max"]))


## Each stat's focus share (for CareerProgression): its weighted training count over `focus_full`, at most 1 ({stat: 0..1}).
static func focus_shares(rec: PlayerRecord) -> Dictionary:
	var p: Dictionary = prep_of(rec)
	var focus: Dictionary = p["focus"]
	var full: float = maxf(1.0, float(data().get("focus_full", 60.0)))
	var out: Dictionary = {}
	for k in focus:
		out[k] = minf(1.0, float(focus[k]) / full)
	return out
