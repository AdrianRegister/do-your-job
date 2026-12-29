class_name CareerPlayoffs
extends RefCounted
## The playoffs of the mini-league: the top two teams of each conference by the standings, a playoff rounds (the higher
## seed hosts) in each conference, then the Super Bowl (neutral site; the AFC champion is listed first). Sudden-death overtime, so
## every game has a winner. The user plays his game when his team is in it and he is on the active roster; everything else is
## simulated by the engine. Results live in st.season["playoffs"], the playoff ledger in st.season["po_ledger"].
##
## One calendar step is one round: begin() -> (user plays) -> sim_round() -> finish_round() which moves the calendar on.

static func data(st: CareerState) -> Dictionary:
	return st.season.get("playoffs", {})


## Seeds from the final standings (called once, when the playoffs start). Returns {conf: [team ids, best first]}.
static func begin(st: CareerState) -> Dictionary:
	if st.season.has("playoffs"):
		return (st.season["playoffs"] as Dictionary)["seeds"]
	var s: Standings = CareerSeason.standings(st)
	var seeds: Dictionary = {}
	for conf in st.league.conference_ids():
		seeds[conf] = s.seeds(st.league, String(conf), int(st.league.playoffs.get("per_conference", 2)))
	st.season["playoffs"] = {"seeds": seeds, "rounds": [], "champion": ""}
	st.season["po_ledger"] = {}
	var uteam: String = CareerSeason.user_team_id(st)
	for conf2 in seeds:
		if (seeds[conf2] as Array).has(uteam):
			st.log_event("playoffs", "%s make the playoffs as the No. %d seed in the %s." % [(st.rosters[uteam] as TeamRoster).display_name(), (seeds[conf2] as Array).find(uteam) + 1, conf2])
	return seeds


## The games of a round: [{home, away, label, conference}], or [] for teams that are out. Within a conference the teams still
## alive (the seeds in round 0, then the winners of the round before) are paired best seed against worst seed, the better seed
## hosts; the last round is the Super Bowl between the conference champions.
static func round_games(st: CareerState, idx: int) -> Array:
	var po: Dictionary = data(st)
	var rounds: Array = st.league.playoff_rounds()
	var rd: Dictionary = rounds[idx]
	var out: Array = []
	if String(rd["id"]) == "super_bowl":
		var champs: Array = []
		for conf in st.league.conference_ids():
			var alive0: Array = _alive(po, idx, String(conf), _byes(st))
			champs.append(String(alive0[0]) if alive0.size() == 1 else "")
		if champs.size() == 2 and champs[0] != "" and champs[1] != "":
			out.append({"home": champs[0], "away": champs[1], "label": String(rd["label"])})
		return out
	for conf2 in st.league.conference_ids():
		var alive: Array = _alive(po, idx, String(conf2), _byes(st))
		var n: int = alive.size()
		for i in n / 2:
			out.append({"home": alive[i], "away": alive[n - 1 - i], "label": "%s %s" % [conf2, String(rd["label"])], "conference": conf2})
	return out


## The seeds that skip the first round (data: bye_seeds of the first playoff round).
static func _byes(st: CareerState) -> Array:
	var rounds: Array = st.league.playoff_rounds()
	return (rounds[0] as Dictionary).get("bye_seeds", []) if not rounds.is_empty() else []


## The teams of a conference still alive going into round `idx`, best seed first.
static func _alive(po: Dictionary, idx: int, conf: String, byes: Array = []) -> Array:
	var seeds: Array = (po["seeds"] as Dictionary).get(conf, [])
	var bye_teams: Array = []
	for bs in byes:
		if int(bs) - 1 < seeds.size():
			bye_teams.append(seeds[int(bs) - 1])
	if idx == 0:
		var play: Array = seeds.duplicate()
		for bt in bye_teams:
			play.erase(bt)
		return play
	var rounds: Array = po["rounds"]
	if idx - 1 >= rounds.size():
		return []
	var won: Array = []
	var games: Array = (rounds[idx - 1] as Dictionary)["games"]
	var expected: int = _alive(po, idx - 1, conf, byes).size() / 2
	var found: int = 0
	for g in games:
		if String(g.get("conference", "")) == conf:
			won.append(String(g["winner"]))
			found += 1
	if found < expected or expected == 0:
		return []
	if idx == 1:
		won.append_array(bye_teams)       # the top seeds that sat out the first round join in the second
	won.sort_custom(func(x, y): return seeds.find(x) < seeds.find(y))
	return won


## The user's game in a round: {home, away, opp, is_home, label} or {} when he does not play in it.
static func user_game(st: CareerState, idx: int) -> Dictionary:
	var rec: PlayerRecord = st.user_player()
	if rec.status != "active" or not InjuryCare.available(rec):
		return {}      # practice squads (and the injured) do not play in the playoffs
	for g in round_games(st, idx):
		if g["home"] == rec.team_id or g["away"] == rec.team_id:
			return {"home": g["home"], "away": g["away"], "opp": g["away"] if g["home"] == rec.team_id else g["home"], "is_home": g["home"] == rec.team_id, "label": g["label"]}
	return {}


static func _seed(st: CareerState, idx: int, home: String) -> int:
	return (int(st.season["seed"]) * 2003 + 500 + idx * 211 + home.hash() % 7919) % 2000000000 + 1


## Plays every game of the round except (optionally) the user's, and records the round once every game is in.
## Returns the number of games played.
static func sim_round(st: CareerState, idx: int, skip_user: bool = false) -> int:
	begin(st)
	var po: Dictionary = st.season["playoffs"]
	var rounds: Array = _ensure_round(st, idx)
	var rd: Dictionary = rounds[idx]
	var done: Dictionary = {}
	for g in rd["games"]:
		done["%s>%s" % [g["home"], g["away"]]] = true
	var ug: Dictionary = user_game(st, idx)
	var played: int = 0
	for g2 in round_games(st, idx):
		var key: String = "%s>%s" % [g2["home"], g2["away"]]
		if done.has(key):
			continue
		if skip_user and not ug.is_empty() and g2["home"] == ug["home"]:
			continue
		var res: Dictionary = GameRunner.play(st.players, st.rosters[g2["home"]], st.rosters[g2["away"]], CareerSeason.pb(), _seed(st, idx, String(g2["home"])), true, 810, true, true,
				"none" if String(st.league.playoff_rounds()[idx]["id"]) == "super_bowl" else "")
		_record(st, idx, g2, int(res["home_score"]), int(res["away_score"]), bool(res["ot"]))
		var pl: Dictionary = st.season.get("po_ledger", {})
		GameLedger.merge_lines(pl, res["lines"])
		Contracts.note_grades(st, res["lines"])
		st.season["po_ledger"] = pl
		played += 1
	return played


## The round records of the playoffs up to and including round `idx` (created when the first game of a round is in).
static func _ensure_round(st: CareerState, idx: int) -> Array:
	var po: Dictionary = st.season["playoffs"]
	var rounds: Array = po["rounds"]
	while rounds.size() <= idx:
		rounds.append({"label": String(st.league.playoff_rounds()[rounds.size()]["label"]), "games": []})
	po["rounds"] = rounds
	st.season["playoffs"] = po
	return rounds


static func _record(st: CareerState, idx: int, g: Dictionary, hs: int, a_s: int, ot: bool) -> void:
	var po: Dictionary = st.season["playoffs"]
	var rounds: Array = _ensure_round(st, idx)
	var game: Dictionary = {"home": g["home"], "away": g["away"], "home_score": hs, "away_score": a_s, "ot": ot, "winner": g["home"] if hs > a_s else g["away"], "label": g["label"]}
	if g.has("conference"):
		game["conference"] = g["conference"]
	((rounds[idx] as Dictionary)["games"] as Array).append(game)
	st.season["playoffs"] = po


## The user's playoff game (his side of prepare_user_game).
static func prepare_user_game(st: CareerState, idx: int) -> Dictionary:
	var info: Dictionary = user_game(st, idx)
	if info.is_empty():
		return {"bye": true}
	var setup: Dictionary = CareerSeason.prepare_user_game(st, 100 + idx, info, true)
	setup["round"] = idx
	return setup


## After the user's playoff game: the result goes into the round, his experience and grade count.
static func finish_user_game(st: CareerState, setup: Dictionary) -> Dictionary:
	var gs: GameState = setup["gs"]
	var role: PlayerRole = setup["role"]
	var rec: PlayerRecord = st.user_player()
	var info: Dictionary = setup["info"]
	var idx: int = int(setup["round"])
	var us: int = int(gs.score[gs.user_team.id])
	var them: int = int(gs.score[gs.opp_team.id])
	var hs: int = us if bool(info["is_home"]) else them
	var a_s: int = them if bool(info["is_home"]) else us
	var g: Dictionary = {"home": info["home"], "away": info["away"], "label": info["label"]}
	for rg in round_games(st, idx):
		if rg["home"] == info["home"]:
			g = rg
	_record(st, idx, g, hs, a_s, gs.ended_in_ot)
	var ledger: GameLedger = setup["ledger"]
	ledger.absorb_box(gs)
	var po_snaps: int = int(role.tally.get("snaps", 0))
	var po_grade: float = role.grade() if po_snaps > 0 else 0.0
	if po_grade > 0.0:
		CareerSeason._use_real_grade(ledger, rec.id, po_grade)
	InjuryCare.apply_events(st, gs.injury_events)
	var pl: Dictionary = st.season.get("po_ledger", {})
	GameLedger.merge_lines(pl, ledger.lines)
	Contracts.note_grades(st, ledger.lines)
	st.season["po_ledger"] = pl
	var snaps: int = int(role.tally.get("snaps", 0))
	var grade: float = role.grade() if snaps > 0 else 0.0
	var gained: Dictionary = Practice.after_game(rec, snaps, grade if grade > 0.0 else float(Practice.data()["game_xp"]["grade_center"]), 1.0)
	var won: bool = us > them
	st.log_event("playoffs", "%s: %s %d - %d." % [String(info["label"]), "win" if won else "loss", us, them])
	return {"week": 100 + idx, "opp": info["opp"], "kind": "playoff", "us": us, "them": them, "snaps": snaps, "grade": CareerJson.q(grade, 1), "xp": CareerJson.q(float(gained["xp"]), 1), "tier": rec.squad_tier,
			"readiness": CareerJson.q(float(setup["readiness"]), 1), "bonus": CareerJson.q(float(setup["bonus"]), 1), "won": won, "label": info["label"]}


## Ends the round: the rest of it is simulated, the champion is crowned after the last round, the calendar moves on.
static func finish_round(st: CareerState, idx: int) -> Dictionary:
	sim_round(st, idx, false)
	var po: Dictionary = st.season["playoffs"]
	var champion: String = ""
	if idx == st.league.playoff_round_count() - 1:
		var games: Array = (po["rounds"][idx] as Dictionary)["games"]
		if not games.is_empty():
			champion = String((games[0] as Dictionary)["winner"])
			po["champion"] = champion
			st.season["playoffs"] = po
			st.log_event("playoffs", "%s win the %s." % [(st.rosters[champion] as TeamRoster).display_name(), String(st.league.playoff_rounds()[idx]["label"])])
	st.advance()
	return {"champion": champion}


## True while the user's team is still alive going into round `idx`.
static func user_alive(st: CareerState, idx: int) -> bool:
	return not user_game(st, idx).is_empty()


## Plays the whole postseason without a UI (the bot plays the user's snaps when his team is in a game).
static func auto(st: CareerState) -> Dictionary:
	begin(st)
	var user_results: Array = []
	while st.calendar.is_phase("playoffs"):
		var idx: int = int(st.calendar.current()["index"]) - 1
		var setup: Dictionary = prepare_user_game(st, idx)
		if not bool(setup.get("bye", false)):
			CareerSeason.bot_play(setup)
			user_results.append(finish_user_game(st, setup))
		finish_round(st, idx)
	return {"champion": String((st.season["playoffs"] as Dictionary)["champion"]), "user": user_results}
