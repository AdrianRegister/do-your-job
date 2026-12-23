class_name CareerState
extends RefCounted
## The whole of a career, and the unit that is saved: the league definition, where the calendar is, every player record,
## and a seeded random generator whose state is saved too (so a loaded career continues exactly as an unbroken one would).
##
## Later phases add to this the things they own (rosters and depth charts, the schedule and standings, the draft class,
## awards); `rosters` and `standings` are already here, empty, so adding them is not a format change.

const SAVE_VERSION: int = 1
const LOG_LIMIT: int = 400
const COACH_NEWS_LIMIT: int = 400

var id: String = ""
var label: String = "My career"
var created_at: int = 0
var seed_value: int = 0
var league: League
var calendar: CareerCalendar
var players: Dictionary = {}        # player id -> PlayerRecord
var user_player_id: String = ""
var user_history: Array = []        # the ids of the user's earlier players, oldest first (a retired career: the world goes on and he creates another)
var fallen: Dictionary = {}         # id -> {name, position}: players wiped from memory long after they retired (the league history still names them)
var id_seq: int = 0                 # counter for the ids of generated players (prospects)
var rosters: Dictionary = {}        # team id -> TeamRoster (active and practice squad ids, depth chart)
var season: Dictionary = {}         # the current season (see CareerSeason): schedule, user results, week
var ledger: Dictionary = {}         # this season's all-player ledger: player id -> counters (see GameLedger)
var history: Array = []             # one record per finished season: {year, champion, awards (see CareerAwards), standings order}
var hall: Dictionary = {"inducted": []}   # the Hall of Fame: [{id, name, year, score}]
var picks: Array = []               # draft pick ownership (see PickBook)
var gms: Dictionary = {}            # team id -> its general manager (see GeneralManager)
var coaches: Dictionary = {}        # coach id -> the coach (see CoachingStaff); TeamRoster.staff holds each team's ids
var coach_pool: Array = []          # the ids of the coaches without a job
var reviews: Dictionary = {}        # season -> team id -> the season's review (see PerformanceReview)
var transactions: Array = []        # the league's trades, signings and cuts, newest last (see Transactions)
var draft: Dictionary = {}          # the current draft (see DraftEngine.to_dict); empty outside the draft
var standings: Dictionary = {}      # season -> standings (Phase 1)
var settings: Dictionary = {}       # user options (sim speed, ticker, ...)
var log: Array = []                 # [{season, step, kind, text}] the career's news, newest last
var _rng: RandomNumberGenerator


## A new career in the given league preset (see data/career/league.json), at the start of the intro.
static func new_career(preset_id: String, seed: int, career_label: String = "My career", first_year: int = 2026) -> CareerState:
	var lg: League = League.load_preset(preset_id)
	if lg == null:
		return null
	var st := CareerState.new()
	st.id = "career_%d" % seed
	st.label = career_label
	st.created_at = int(Time.get_unix_time_from_system())
	st.seed_value = seed
	st.league = lg
	st.calendar = CareerCalendar.create(lg, first_year)
	st.settings = {"ticker": true, "sim_speed": 1}
	st.log_event("career", "A new career begins in the %s." % lg.label)
	return st


## The career's random generator. Use this (never the global one) for anything that must replay after a load.
func rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.seed = seed_value
	return _rng


# ------------------------------------------------------------------ players

func add_player(rec: PlayerRecord) -> void:
	players[rec.id] = rec


## A fresh id for a generated player: P2027-0042.
func new_player_id(year: int) -> String:
	id_seq += 1
	return "P%d-%04d" % [year, id_seq]


func user_player() -> PlayerRecord:
	return players.get(user_player_id, null)


## Is the user's current career over (he retired)? The world goes on; he creates a new player.
func career_over() -> bool:
	var u: PlayerRecord = user_player()
	return u != null and u.status == "retired"


## Every player the user ever made, oldest first (the current one last).
func all_user_ids() -> Array:
	var out: Array = user_history.duplicate()
	if user_player_id != "" and not out.has(user_player_id):
		out.append(user_player_id)
	return out


## A player's name and position, even one wiped from memory (the league history still names the award winners of long ago).
func person(id: String) -> Dictionary:
	var p: PlayerRecord = players.get(id, null)
	if p != null:
		return {"name": p.name, "position": p.position}
	return fallen.get(id, {"name": "?", "position": ""})


## Who is in a given status, optionally on one team (cheap scans: the mini-league has about 550 players).
func players_where(status: String, team: String = "") -> Array:
	var out: Array = []
	for pid in players:
		var p: PlayerRecord = players[pid]
		if p.status == status and (team == "" or p.team_id == team):
			out.append(p)
	return out


# --------------------------------------------------------------------- time

## Moves the calendar one step and notes it in the log. Returns the new step ({} when something blocks the calendar).
func advance() -> Dictionary:
	var done_phase: String = ""
	if calendar.step_index >= 0 and calendar.step_index < calendar.steps.size():
		done_phase = String(calendar.steps[calendar.step_index]["phase"])
	var st: Dictionary = calendar.advance()
	if done_phase != "":
		InjuryCare.step_done(self, done_phase)          # the step is over: injured players heal, rosters are topped up
	if not st.is_empty():
		log_event("calendar", String(st["title"]))
	return st


func log_event(kind: String, text: String) -> void:
	var step_title: String = ""
	if calendar != null and not calendar.steps.is_empty():
		step_title = String(calendar.current()["title"])
	log.append({"season": calendar.season if calendar != null else 0, "step": step_title, "kind": kind, "text": text})
	if log.size() > LOG_LIMIT:
		log = log.slice(log.size() - LOG_LIMIT)
	if kind == "coaching" or kind == "front_office":
		# (kept apart too, longer: the coaching carousel's news would soon be pushed out of the log by the contracts)
		var cn: Array = settings.get("coach_news", [])
		cn.append({"year": calendar.year() if calendar != null else 0, "step": step_title, "kind": kind, "text": text})
		if cn.size() > COACH_NEWS_LIMIT:
			cn = cn.slice(cn.size() - COACH_NEWS_LIMIT)
		settings["coach_news"] = cn


## What a save slot list shows about this career.
func summary() -> Dictionary:
	var up: PlayerRecord = user_player()
	return {"label": label, "league": league.label, "season": calendar.season, "when": calendar.describe(),
			"player": up.name if up != null else "", "position": up.position if up != null else "", "team": up.team_id if up != null else ""}


# --------------------------------------------------------------------- save

func to_dict() -> Dictionary:
	var pd: Dictionary = {}
	for pid in players:
		pd[pid] = (players[pid] as PlayerRecord).to_dict()
	return {
		"id": id, "label": label, "created_at": created_at, "seed": CareerJson.big_to_text(seed_value),
		"rng_state": CareerJson.big_to_text(rng().state),
		"league": league.to_dict(), "calendar": calendar.to_dict(), "players": pd, "user_player_id": user_player_id, "user_history": user_history.duplicate(), "fallen": fallen.duplicate(true), "id_seq": id_seq,
		"rosters": _rosters_dict(), "picks": picks.duplicate(true), "gms": gms.duplicate(true), "coaches": coaches.duplicate(true), "coach_pool": coach_pool.duplicate(), "reviews": reviews.duplicate(true), "transactions": transactions.duplicate(true), "draft": draft.duplicate(true), "history": history.duplicate(true), "hall": hall.duplicate(true), "season": season.duplicate(true), "ledger": ledger.duplicate(true), "standings": standings.duplicate(true), "settings": settings.duplicate(true), "log": log.duplicate(true),
	}


func _rosters_dict() -> Dictionary:
	var out: Dictionary = {}
	for tid in rosters:
		out[tid] = (rosters[tid] as TeamRoster).to_dict()
	return out


static func from_dict(d: Dictionary) -> CareerState:
	var st := CareerState.new()
	st.id = String(d.get("id", ""))
	st.label = String(d.get("label", "My career"))
	st.created_at = int(d.get("created_at", 0))
	st.seed_value = CareerJson.big_from_text(d.get("seed", "0"))
	st.league = League.from_dict(d.get("league", {}))
	st.calendar = CareerCalendar.from_dict(CareerJson.ints(d.get("calendar", {})), st.league)
	for pid in d.get("players", {}):
		st.players[String(pid)] = PlayerRecord.from_dict(d["players"][pid])
	st.user_player_id = String(d.get("user_player_id", ""))
	for uh in d.get("user_history", []):
		st.user_history.append(String(uh))
	st.fallen = d.get("fallen", {}).duplicate(true)
	st.id_seq = int(d.get("id_seq", 0))
	for tid in d.get("rosters", {}):
		st.rosters[String(tid)] = TeamRoster.from_dict(d["rosters"][tid])
	st.picks = CareerJson.ints(d.get("picks", []))
	st.gms = CareerJson.ints(d.get("gms", {}))
	st.coaches = CareerJson.ints(d.get("coaches", {}))
	st.reviews = CareerJson.ints(d.get("reviews", {}))
	for cp in d.get("coach_pool", []):
		st.coach_pool.append(String(cp))
	st.transactions = CareerJson.ints(d.get("transactions", []))
	st.draft = CareerJson.ints(d.get("draft", {}))
	st.history = CareerJson.ints(d.get("history", []))
	st.hall = CareerJson.ints(d.get("hall", {"inducted": []}))
	st.season = CareerJson.ints(d.get("season", {}))
	st.ledger = CareerJson.ints(d.get("ledger", {}))
	st.standings = CareerJson.ints(d.get("standings", {}))
	st.settings = CareerJson.ints(d.get("settings", {}))
	st.log = CareerJson.ints(d.get("log", []))
	st._rng = RandomNumberGenerator.new()
	st._rng.seed = st.seed_value
	if d.has("rng_state"):
		st._rng.state = CareerJson.big_from_text(d["rng_state"])
	if not st.rosters.is_empty():
		Contracts.ensure(st)      # an older save gets its contracts (a no-op when everyone has one)
		PickBook.ensure(st)
		GeneralManager.ensure(st)
		if (st.gms.values() as Array).any(func(g): return not (g as Dictionary).has("window")):
			GeneralManager.declare_windows(st, st.calendar.year())      # a save from before the GMs' windows
		CoachingStaff.ensure(st)      # a save from before the coaches as people: they are made from the roster's coordinators
		CoachContracts.ensure(st)     # (and from before their contracts)
		CoachingStaff.sync_all(st)    # the engine's blocks follow the staff (who calls the plays)
	return st
