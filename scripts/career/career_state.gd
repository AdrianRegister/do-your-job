class_name CareerState
extends RefCounted
## The whole of a career, and the unit that is saved: the league definition, where the calendar is, every player record,
## and a seeded random generator whose state is saved too (so a loaded career continues exactly as an unbroken one would).
##
## Later phases add to this the things they own (rosters and depth charts, the schedule and standings, the draft class,
## awards); `rosters` and `standings` are already here, empty, so adding them is not a format change.

const SAVE_VERSION: int = 1
const LOG_LIMIT: int = 400

var id: String = ""
var label: String = "My career"
var created_at: int = 0
var seed_value: int = 0
var league: League
var calendar: CareerCalendar
var players: Dictionary = {}        # player id -> PlayerRecord
var user_player_id: String = ""
var rosters: Dictionary = {}        # team id -> roster / depth chart (Phase 1)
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


func user_player() -> PlayerRecord:
	return players.get(user_player_id, null)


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
	var st: Dictionary = calendar.advance()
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
		"league": league.to_dict(), "calendar": calendar.to_dict(), "players": pd, "user_player_id": user_player_id,
		"rosters": rosters.duplicate(true), "standings": standings.duplicate(true), "settings": settings.duplicate(true), "log": log.duplicate(true),
	}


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
	st.rosters = CareerJson.ints(d.get("rosters", {}))
	st.standings = CareerJson.ints(d.get("standings", {}))
	st.settings = CareerJson.ints(d.get("settings", {}))
	st.log = CareerJson.ints(d.get("log", []))
	st._rng = RandomNumberGenerator.new()
	st._rng.seed = st.seed_value
	if d.has("rng_state"):
		st._rng.state = CareerJson.big_from_text(d["rng_state"])
	return st
