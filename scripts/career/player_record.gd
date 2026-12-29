class_name PlayerRecord
extends RefCounted
## One persistent player of the career league: the user's player and every AI player alike. It carries everything that
## has to survive from season to season (identity, the engine's stat block, potential, squad status, experience,
## accolades, history). The engine itself plays with `Player` objects; to_engine_player() builds one from a record.
##
## Placeholders for the features that come later (contracts, injuries) are real fields with real defaults, so adding the
## features later does not change the save format.

## The eight positions a user can play. The engine's stat groups are coarser (cornerbacks and safeties are both "DB").
const PLAYABLE: Array = ["OL", "TE", "WR", "RB", "DL", "LB", "CB", "S", "K", "P", "LS"]
const ENGINE_GROUP: Dictionary = {"OL": "OL", "QB": "QB", "RB": "RB", "FB": "FB", "WR": "WR", "TE": "TE", "DL": "DL", "DE": "DL",
		"DT": "DL", "LB": "LB", "CB": "DB", "NB": "DB", "S": "DB"}
const STATUSES: Array = ["prospect", "active", "practice_squad", "ir", "free_agent", "retired"]
const TIERS: Array = ["starter", "role", "backup", "practice_squad", "none"]

var id: String = ""
var name: String = ""
var age: int = 21
var position: String = "OL"          # OL, TE, WR, RB, DL, LB, CB, S (and QB, FB for the AI)
var slot: String = ""                # the engine slot he plays: LT, LG, C, RG, RT, WR1, CB_L, S_F, ...
var home_slot: String = ""            # the slot he chose at creation (where he plays when he starts)
var detail: String = ""              # his finer position: T, G, C, DE, DT, MLB, OLB, CB, S (empty = same as position)
var archetype: String = ""
var number: int = 0
var height_in: int = 74
var weight_lb: int = 220
var college: String = ""
var stats: Dictionary = {}           # the engine's stat block for his group: stat name -> 0..99
var potential: Dictionary = {}       # {letter, ceiling (hidden), growth (hidden profile id), scouted_letter}
var xp_bank: float = 0.0             # experience not yet spent on stats
var scheme_mastery: float = 0.0      # 0..100: how well he knows the playbook (weekly install choices)
var coach_trust: float = 50.0        # 0..100: the coaches' confidence in him
var team_id: String = ""
var status: String = "prospect"      # one of STATUSES
var squad_tier: String = "none"      # one of TIERS: his place on the depth chart
var contract: Dictionary = {"years": 0, "level": "", "team": ""}    # see Contracts: {years left (this season included), salary_k per year ($ thousands), level rookie|veteran, team, signed (season), length}
var recent_grades: Array = []        # his last 10 game grades (across seasons), newest last: feeds his market rating (see Contracts)
var prep: Dictionary = {}            # weekly loop state: fatigue, readiness, film study, focus, recent grades, weeks in tier
var combine: Dictionary = {}         # combine results and draft-stock inputs (see Combine)
var injury: Dictionary = {}          # the current injury (see InjuryCare; empty = healthy): id, name, type, weeks_total, weeks_left, ir, ...
var rust: int = 0                    # games left of rust after coming back from an injury (a little less ready)
var reinjury: int = 0                # games left of higher injury risk after coming back
var reinjury_mult: float = 1.0       # ...and how much higher
var weeks_out: float = 0.0           # regular-season weeks he spent injured this season (an injured player does not practise or play, so he grows less: see CareerProgression)
var draft: Dictionary = {"season": 0, "round": 0, "pick": 0, "team": "", "undrafted": false}
var career_stats: Dictionary = {}    # season (as text) -> that season's totals and grade summary
var accolades: Array = []            # [{season, award, team, detail}]
var history: Array = []              # [{season, event, text}]
var retired_season: int = 0


## A new prospect (age 21, no team). `letter` is the TRUE potential letter; the ceiling inside its band and the growth
## profile are drawn from `rng`, and a scout's letter is drawn too (for AI prospects it can be off; the user's own
## player sees his chosen letter).
static func new_prospect(rec_id: String, player_name: String, pos: String, player_slot: String, arch: String, stat_block: Dictionary,
		letter: String, rng: RandomNumberGenerator) -> PlayerRecord:
	var r := PlayerRecord.new()
	r.id = rec_id
	r.name = player_name
	r.position = pos
	r.slot = player_slot
	r.archetype = arch
	r.stats = stat_block.duplicate()
	r.potential = {"letter": letter, "ceiling": CareerPotential.pick_ceiling(letter, rng), "growth": CareerPotential.pick_growth(rng),
			"scouted_letter": CareerPotential.scouted_letter(letter, rng)}
	r.add_history(0, "created", "%s, %s, potential %s" % [player_name, pos, letter])
	return r


# ------------------------------------------------------------------ queries

func engine_group() -> String:
	return String(ENGINE_GROUP.get(position, position))


func is_playable_position() -> bool:
	return PLAYABLE.has(position)


## A placeholder overall: the mean of his stats. The real per-position formula (the engine's own weights) arrives with
## progression in Phase 2; nothing depends on this number yet except the tests.
func simple_overall() -> float:
	if stats.is_empty():
		return 0.0
	var total: float = 0.0
	for k in stats:
		total += float(stats[k])
	return total / float(stats.size())


## The stat names a player of this group must have (from the engine's schema).
static func schema_for(group: String, path: String = "res://data/teams.json") -> Array:
	var raw: Dictionary = DataLoader.load_json(path)
	return (raw.get("stat_schema", {}) as Dictionary).get(group, [])


func has_complete_stats() -> bool:
	for k in schema_for(engine_group()):
		if not stats.has(String(k)):
			return false
	return true


func add_accolade(season: int, award: String, team: String, detail: String = "") -> void:
	accolades.append({"season": season, "award": award, "team": team, "detail": detail})


## award -> how many times he won it.
func accolade_counts() -> Dictionary:
	var out: Dictionary = {}
	for a in accolades:
		out[String(a["award"])] = int(out.get(String(a["award"]), 0)) + 1
	return out


func add_history(season: int, event: String, text: String) -> void:
	history.append({"season": season, "event": event, "text": text})


## The engine's `Player` for this record (used when a game is played).
func to_engine_player() -> Player:
	var p := Player.new()
	p.full_name = name
	p.pos = engine_group()
	p.slot = slot
	p.number = number
	p.team_id = team_id
	p.uid = id
	p.stats = stats.duplicate()
	p.age = age
	p.fragility = InjuryCare.fragility(self)
	p.reinjury_mult = reinjury_mult if reinjury > 0 else 1.0
	return p


# -------------------------------------------------------------------- save

func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "age": age, "position": position, "detail": detail, "home_slot": home_slot, "slot": slot, "archetype": archetype, "number": number,
		"height_in": height_in, "weight_lb": weight_lb, "college": college, "stats": stats.duplicate(),
		"potential": potential.duplicate(), "xp_bank": xp_bank, "scheme_mastery": scheme_mastery, "coach_trust": coach_trust,
		"team_id": team_id, "status": status, "squad_tier": squad_tier, "contract": contract.duplicate(), "injury": injury.duplicate(true), "rust": rust, "weeks_out": weeks_out, "reinjury": reinjury, "reinjury_mult": reinjury_mult, "combine": combine.duplicate(true), "prep": prep.duplicate(true),
		"draft": draft.duplicate(), "career_stats": career_stats.duplicate(true), "accolades": accolades.duplicate(true),
		"history": history.duplicate(true), "retired_season": retired_season, "recent_grades": recent_grades.duplicate(),
	}


static func from_dict(d: Dictionary) -> PlayerRecord:
	var r := PlayerRecord.new()
	r.id = String(d.get("id", ""))
	r.name = String(d.get("name", ""))
	r.age = int(d.get("age", 21))
	r.position = String(d.get("position", "OL"))
	r.slot = String(d.get("slot", ""))
	r.detail = String(d.get("detail", ""))
	r.home_slot = String(d.get("home_slot", ""))
	r.archetype = String(d.get("archetype", ""))
	r.number = int(d.get("number", 0))
	r.height_in = int(d.get("height_in", 74))
	r.weight_lb = int(d.get("weight_lb", 220))
	r.college = String(d.get("college", ""))
	r.stats = {}
	for k in d.get("stats", {}):
		r.stats[String(k)] = float(d["stats"][k])
	NickelRules.fill_missing(r)      # a save from before the defensive backs' pass_rush (2026-12-28)
	r.potential = CareerJson.ints(d.get("potential", {}))
	r.xp_bank = float(d.get("xp_bank", 0.0))
	r.weeks_out = float(d.get("weeks_out", 0.0))
	r.scheme_mastery = float(d.get("scheme_mastery", 0.0))
	r.coach_trust = float(d.get("coach_trust", 50.0))
	r.team_id = String(d.get("team_id", ""))
	r.status = String(d.get("status", "prospect"))
	r.squad_tier = String(d.get("squad_tier", "none"))
	r.contract = CareerJson.ints(d.get("contract", {"years": 0, "level": "", "team": ""}))
	r.injury = (d.get("injury", {}) as Dictionary).duplicate(true)
	r.rust = int(d.get("rust", 0))
	r.reinjury = int(d.get("reinjury", 0))
	r.reinjury_mult = float(d.get("reinjury_mult", 1.0))
	r.combine = CareerJson.ints(d.get("combine", {}))
	r.prep = CareerJson.ints(d.get("prep", {}))
	r.draft = CareerJson.ints(d.get("draft", {}))
	r.career_stats = CareerJson.ints(d.get("career_stats", {}))
	r.accolades = CareerJson.ints(d.get("accolades", []))
	r.history = CareerJson.ints(d.get("history", []))
	r.retired_season = int(d.get("retired_season", 0))
	r.recent_grades = []
	for g in d.get("recent_grades", []):
		r.recent_grades.append(float(g))
	return r
