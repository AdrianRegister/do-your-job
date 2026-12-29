class_name CareerSeason
extends RefCounted
## One season of a career: the schedule and standings, the weekly loop (practice blocks, the user's game, the rest of the
## league's games, the coaches' evaluation), and a bot that plays the user's snaps for headless tests. The UI calls the same
## functions in the same order: begin() -> do_block() x3 -> prepare_user_game() -> (play) -> finish_user_game() -> finish_week().

static var _pb: Playbook


static func pb() -> Playbook:
	if _pb == null:
		_pb = Playbook.from_file()
	return _pb


# ------------------------------------------------------------------- the season

## Starts the season's books (schedule, standings, empty ledger). Safe to call again: it does nothing if this year exists.
static func begin(st: CareerState) -> void:
	var year: int = st.calendar.year()
	if int(st.season.get("year", 0)) == year:
		return
	var seed: int = (st.seed_value % 1000003) * 7 + st.calendar.season * 131
	var sched: LeagueSchedule = LeagueSchedule.generate(st.league, seed)
	if (st.season.get("roster_slopes", {}) as Dictionary).size() > 0 and float((st.season.get("norm", {}) as Dictionary).get("games", 0.0)) >= 10.0:
		st.settings["roster_slopes"] = st.season["roster_slopes"]      # last season's final slopes are the prior of the next
	st.season = {"year": year, "schedule": sched.to_dict(), "results": [], "seed": seed}
	st.standings[str(year)] = Standings.new(st.league.team_ids(), year, seed).to_dict()
	st.ledger = {}


static func schedule(st: CareerState) -> LeagueSchedule:
	return LeagueSchedule.from_dict(st.season["schedule"])


static func standings(st: CareerState) -> Standings:
	var s: Standings = Standings.from_dict(st.standings[str(int(st.season["year"]))])
	var seen: Dictionary = {}
	var dup: bool = false
	for g in s.games:
		for t in [String(g["home"]), String(g["away"])]:
			var k: String = "%d|%s" % [int(g["week"]), t]
			if seen.has(k):
				dup = true
			seen[k] = true
	if not dup:
		return s
	# a game recorded twice in one week (an old bug: the user got hurt in his game and his team played it again): keep the first
	var fixed := Standings.new(st.league.team_ids(), s.season, s.coin_seed)
	var kept: Dictionary = {}
	for g2 in s.games:
		var k1: String = "%d|%s" % [int(g2["week"]), String(g2["home"])]
		var k2: String = "%d|%s" % [int(g2["week"]), String(g2["away"])]
		if kept.has(k1) or kept.has(k2):
			continue
		kept[k1] = true
		kept[k2] = true
		fixed.add_game(st.league, int(g2["week"]), String(g2["home"]), String(g2["away"]), int(g2["home_score"]), int(g2["away_score"]), bool(g2.get("ot", false)))
	_save_standings(st, fixed)
	return fixed


static func _save_standings(st: CareerState, s: Standings) -> void:
	st.standings[str(int(st.season["year"]))] = s.to_dict()


static func user_team_id(st: CareerState) -> String:
	return st.user_player().team_id


## {home, away, opp, is_home} for the user's game in a week, or {} on his bye.
static func user_game(st: CareerState, week: int) -> Dictionary:
	var ut: String = user_team_id(st)
	for g in schedule(st).games_of_week(week):
		if g["home"] == ut or g["away"] == ut:
			return {"home": g["home"], "away": g["away"], "opp": g["away"] if g["home"] == ut else g["home"], "is_home": g["home"] == ut}
	return {}


static func game_seed(st: CareerState, week: int, home: String) -> int:
	return (int(st.season["seed"]) * 1009 + week * 131 + home.hash() % 9973) % 2000000000 + 1


const EPA_KEYS: Array = ["n_pass", "epa_pass", "succ_pass", "n_rush", "epa_rush", "succ_rush", "n_st", "epa_st", "epa_pen", "sp_pass", "e_pass", "sp_rush", "e_rush"]
## Pass protection (StatTracker): the offensive line's pass-pro snaps and the pressures it allowed.
const PP_KEYS: Array = ["ol_pp", "ol_pp_press"]
## 3rd and 4th down attempts and conversions (StatTracker.record_down_conversion).
const DOWN_KEYS: Array = ["third_att", "third_conv", "fourth_att", "fourth_conv"]
## Explosive plays (StatTracker.record): runs of 10+ and completions of 20+ (a scramble of 10+ is a pass-side one). Their rates are out of n_rush and n_pass.
const EXPL_KEYS: Array = ["explosive_run", "explosive_pass"]
## Penalties the team committed (StatTracker.record: charged to the team that fouled, with the real yards), pass interference apart.
const PEN_KEYS: Array = ["penalties", "pen_yds", "dpi", "dpi_yds", "opi"]


## Keeps what each team did in a regular-season game: its expected points added by kind of play (see EpModel) and the play counts, for
## the season's EPA table. {team id: StatTracker counters}. Stamped with the model version, so a recalibration is visible.
static func note_team_stats(st: CareerState, week: int, home: String, away: String, stats: Dictionary) -> void:
	var rows: Array = st.season.get("team_games", [])
	for tid in [home, away]:
		if not stats.has(tid):
			continue
		var ts: Dictionary = stats[tid]
		var row: Dictionary = {"week": week, "team": tid, "opp": away if tid == home else home, "home": tid == home, "ep_v": EpModel.version(), "dv_v": DvoaModel.version()}
		for k in EPA_KEYS:
			row[k] = CareerJson.q(float(ts.get(k, 0.0)), 3) if not String(k).begins_with("n_") and not String(k).begins_with("succ") else int(ts.get(k, 0))
		for k2 in PP_KEYS + DOWN_KEYS + EXPL_KEYS + PEN_KEYS:
			row[k2] = int(ts.get(k2, 0))
		rows.append(row)
	st.season["team_games"] = rows


## The season's DVOA-style ratings so far, in percent (see DvoaModel.table); rows saved before DVOA existed are left out.
static func dvoa_table(st: CareerState) -> Dictionary:
	var rows: Array = (st.season.get("team_games", []) as Array).filter(func(r): return r.has("sp_pass"))
	return DvoaModel.table(rows)


## The season's EPA table so far: team id -> {games, off_pass, off_rush, off_all (EPA per play on passes and rushes), def_all (what the
## opposing offenses got per play against it: lower is better), off_epa_game (all plays, per game), succ / succ_pass / succ_rush / succ_def (% of plays that added points: all, passes, runs,
## allowed), and the pressure, down conversion and explosive play rates}.
static func epa_table(st: CareerState) -> Dictionary:
	var rows: Array = st.season.get("team_games", [])
	var by_team: Dictionary = {}
	for r in rows:
		var t: Dictionary = by_team.get(String(r["team"]), {"games": 0, "np": 0, "ep": 0.0, "nr": 0, "er": 0.0, "sp": 0, "sr": 0, "est": 0.0, "epen": 0.0, "dn": 0, "de": 0.0, "olp": 0, "olpr": 0,
				"third_att": 0, "third_conv": 0, "fourth_att": 0, "fourth_conv": 0,
				"xr": 0, "xp": 0, "xn_r": 0, "xn_p": 0, "dx": 0, "dxn": 0, "ds": 0, "pen_games": 0, "penalties": 0, "pen_yds": 0, "dpi": 0, "dpi_yds": 0, "opi": 0})
		t["games"] += 1
		for dk in DOWN_KEYS:
			t[dk] += int(r.get(dk, 0))      # (rows saved before down conversions were kept add nothing)
		if r.has("explosive_run"):      # (rows saved before explosive plays were kept add nothing, their plays included)
			t["xr"] += int(r["explosive_run"])
			t["xp"] += int(r["explosive_pass"])
			t["xn_r"] += int(r["n_rush"])
			t["xn_p"] += int(r["n_pass"])
		if r.has("penalties"):      # (rows saved before penalties were kept by the team that fouled add nothing, their games included)
			t["pen_games"] += 1
			for pk in PEN_KEYS:
				t[pk] += int(r[pk])
		t["olp"] += int(r.get("ol_pp", 0))      # (rows saved before pass protection was kept add nothing)
		t["olpr"] += int(r.get("ol_pp_press", 0))
		t["np"] += int(r["n_pass"])
		t["ep"] += float(r["epa_pass"])
		t["nr"] += int(r["n_rush"])
		t["er"] += float(r["epa_rush"])
		t["sp"] += int(r["succ_pass"])
		t["sr"] += int(r["succ_rush"])
		t["est"] += float(r["epa_st"])
		t["epen"] += float(r["epa_pen"])
		by_team[String(r["team"])] = t
	for r2 in rows:      # the defense: the opponent's offense in the same game
		var o: Dictionary = by_team.get(String(r2["opp"]), {})
		if o.is_empty():
			continue
		o["dn"] += int(r2["n_pass"]) + int(r2["n_rush"])
		o["de"] += float(r2["epa_pass"]) + float(r2["epa_rush"])
		o["ds"] += int(r2["succ_pass"]) + int(r2["succ_rush"])      # the opposing offense's successes (its plays are dn)
		if r2.has("explosive_run"):      # the explosive plays it allowed
			o["dx"] += int(r2["explosive_run"]) + int(r2["explosive_pass"])
			o["dxn"] += int(r2["n_pass"]) + int(r2["n_rush"])
	var out: Dictionary = {}
	for tid in by_team:
		var t2: Dictionary = by_team[tid]
		var n: int = int(t2["np"]) + int(t2["nr"])
		out[tid] = {"games": t2["games"], "off_pass": float(t2["ep"]) / maxf(float(t2["np"]), 1.0), "off_rush": float(t2["er"]) / maxf(float(t2["nr"]), 1.0),
				"off_all": (float(t2["ep"]) + float(t2["er"])) / maxf(float(n), 1.0), "def_all": float(t2["de"]) / maxf(float(t2["dn"]), 1.0),
				"off_epa_game": (float(t2["ep"]) + float(t2["er"]) + float(t2["est"]) + float(t2["epen"])) / maxf(float(t2["games"]), 1.0),
				"st_epa_game": float(t2["est"]) / maxf(float(t2["games"]), 1.0),      # the kicking game's points added per game
				# success rates in % (EPA > 0; -1 = no plays): all, passes (dropbacks), runs, and allowed (the opposing offenses' rate)
				"succ": _pct(int(t2["sp"]) + int(t2["sr"]), n), "succ_pass": _pct(int(t2["sp"]), int(t2["np"])),
				"succ_rush": _pct(int(t2["sr"]), int(t2["nr"])), "succ_def": _pct(int(t2["ds"]), int(t2["dn"])),
				# the line's pressure rate allowed (-1 = no snaps kept): snaps per pressure (none allowed: the snaps) and pressures / snaps in %
				"ol_pp_per": float(t2["olp"]) / maxf(float(t2["olpr"]), 1.0) if int(t2["olp"]) > 0 else -1.0,
				"ol_pp_pct": 100.0 * float(t2["olpr"]) / float(t2["olp"]) if int(t2["olp"]) > 0 else -1.0,
				# 3rd and 4th down conversion rates in % (-1 = no attempts kept), with the counts behind them
				"third_pct": 100.0 * float(t2["third_conv"]) / float(t2["third_att"]) if int(t2["third_att"]) > 0 else -1.0,
				"fourth_pct": 100.0 * float(t2["fourth_conv"]) / float(t2["fourth_att"]) if int(t2["fourth_att"]) > 0 else -1.0,
				"third_att": t2["third_att"], "third_conv": t2["third_conv"], "fourth_att": t2["fourth_att"], "fourth_conv": t2["fourth_conv"],
				# explosive play rates in % (-1 = nothing kept): all plays, runs (10+ / runs), passes (20+ completions / dropbacks), and allowed
				"expl_pct": _pct(int(t2["xr"]) + int(t2["xp"]), int(t2["xn_r"]) + int(t2["xn_p"])), "expl_run_pct": _pct(int(t2["xr"]), int(t2["xn_r"])),
				"expl_pass_pct": _pct(int(t2["xp"]), int(t2["xn_p"])), "expl_def_pct": _pct(int(t2["dx"]), int(t2["dxn"])),
				# penalties a game (-1 = nothing kept): all flags, their yards, defensive and offensive pass interference
				"pen_g": _per_game(int(t2["penalties"]), int(t2["pen_games"])), "pen_yds_g": _per_game(int(t2["pen_yds"]), int(t2["pen_games"])),
				"dpi_g": _per_game(int(t2["dpi"]), int(t2["pen_games"])), "dpi_yds_g": _per_game(int(t2["dpi_yds"]), int(t2["pen_games"])),
				"opi_g": _per_game(int(t2["opi"]), int(t2["pen_games"]))}
	return out


## n a game, or -1 with no games kept.
static func _per_game(n: int, games: int) -> float:
	return float(n) / float(games) if games > 0 else -1.0


## part / whole in %, or -1 with nothing to divide by.
static func _pct(part: int, whole: int) -> float:
	return 100.0 * float(part) / float(whole) if whole > 0 else -1.0


## The week's games between AI teams (and the user's too when include_user). Updates standings and the ledger.
## Returns the results.
static func sim_league_week(st: CareerState, week: int, include_user: bool = false) -> Array:
	RosterExpect.refresh(st)      # the roster-expected model is recalibrated from the season so far, before every game week
	var s: Standings = standings(st)
	var ut: String = user_team_id(st)
	var out: Array = []
	var user_plays_league: bool = st.user_player().status == "active" and InjuryCare.available(st.user_player())   # a practice squad (or hurt) player's team plays its real game without him
	var played: Dictionary = {}      # teams that already have a result this week (the user's game, played before this call)
	for pg in s.games:
		if int(pg["week"]) == week:
			played[String(pg["home"])] = true
			played[String(pg["away"])] = true
	var todo: Array = []
	var jobs: Array = []
	for g in schedule(st).games_of_week(week):
		if not include_user and user_plays_league and (g["home"] == ut or g["away"] == ut):
			continue
		if played.has(String(g["home"])) or played.has(String(g["away"])):
			continue      # never record a game twice (the user got hurt in his game: his team must not play it again)
		todo.append(g)
		jobs.append({"book": st.players, "home": st.rosters[g["home"]], "away": st.rosters[g["away"]], "pb": pb(), "seed": game_seed(st, week, String(g["home"]))})
	# the games are independent (a team plays once a week): played on up to 4 threads, then recorded in schedule order
	var results: Array = GameRunner.play_many(jobs, 4)
	for gi in todo.size():
		var g: Dictionary = todo[gi]
		var res: Dictionary = results[gi]
		s.add_game(st.league, week, String(g["home"]), String(g["away"]), int(res["home_score"]), int(res["away_score"]), bool(res["ot"]))
		note_team_stats(st, week, String(g["home"]), String(g["away"]), res["team_stats"])
		GameLedger.merge_lines(st.ledger, res["lines"])
		Contracts.note_grades(st, res["lines"])
		InjuryCare.apply_events(st, res["injuries"])
		out.append(res)
	_save_standings(st, s)
	CoachCarousel.mid_season(st, week)      # an owner whose team is awful (and far under its roster) may fire his head coach now
	TradeEngine.weekly(st, week)      # the front offices make their deals (weeks 1 to the deadline)
	FreeAgency.weekly_market(st, week)      # teams with cap room sign the best free agents still out there
	if FreeAgency.weekly_cuts(st, week) != null:      # a team cuts a player who is playing badly (the user too)
		st.settings["user_cut"] = true
	return out


# ----------------------------------------------------------------------- practice

## One practice block (a calendar step in OTAs and camp, three a week in the season).
static func do_block(st: CareerState, option_id: String, cluster_id: String = "") -> Dictionary:
	var rec: PlayerRecord = st.user_player()
	var week: int = st.calendar.week()
	var opp: String = ""
	if week > 0:
		opp = String(user_game(st, week).get("opp", ""))
		var done: Dictionary = st.season.get("blocks_done", {})
		done[str(week)] = int(done.get(str(week), 0)) + 1       # kept in the save: reloading must not give the blocks back
		st.season["blocks_done"] = done
	var out: Dictionary = Practice.do_block(rec, option_id, cluster_id, opp)
	var hurt: String = InjuryCare.user_block(st, option_id)
	if hurt != "":
		out["text"] = String(out["text"]) + "\n" + hurt
	return out


## Practice blocks already used in the current game week (saved with the career).
static func blocks_done(st: CareerState) -> int:
	var week: int = st.calendar.week()
	if week <= 0 or not st.calendar.is_phase("regular_season"):
		return 0
	return int((st.season.get("blocks_done", {}) as Dictionary).get(str(week), 0))


## The OTAs and camp: one block per calendar step, then the step moves on.
static func offseason_block(st: CareerState, option_id: String, cluster_id: String = "") -> Dictionary:
	begin(st)
	var r: Dictionary = do_block(st, option_id, cluster_id)
	st.advance()
	return r


## The end of camp: the first tier assignment. Moves the calendar to the regular season.
static func preseason_step(st: CareerState) -> Dictionary:
	begin(st)
	FreeAgency.comply(st)      # every team starts the season under the cap
	var rec: PlayerRecord = st.user_player()
	var r: Dictionary = CoachEval.preseason(rec, st.players, st.rosters[rec.team_id])
	st.log_event("status", String(r["text"]))
	st.advance()
	return r


# --------------------------------------------------------------------- the user's game

## Builds everything for the user's game of a week. Returns {gs, role, ledger, kind, week, info, user_team, opp_team, readiness, bonus}
## or {bye: true}. kind is "league" (a normal game) or "practice_squad" (a half-length game against another practice squad).
static func prepare_user_game(st: CareerState, week: int, info_override: Dictionary = {}, playoff: bool = false) -> Dictionary:
	var info: Dictionary = info_override if not info_override.is_empty() else user_game(st, week)
	if info.is_empty():
		return {"bye": true, "week": week}
	var rec: PlayerRecord = st.user_player()
	if rec.status == "ir" or (rec.status == "active" and not InjuryCare.available(rec)):
		return {"bye": true, "inactive": true, "week": week, "info": info}      # hurt: he is inactive, his team plays without him
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed(st, week, String(info["home"]))
	var kind: String = "league" if (rec.status == "active" or playoff) else "practice_squad"
	var user_team: Team
	var opp_team: Team
	var options: Dictionary = {"seed": game_seed(st, week, String(info["home"])), "overtime": true if playoff else "regular", "injuries": kind == "league"}
	var ledger := GameLedger.new()
	if kind == "league":
		user_team = (st.rosters[rec.team_id] as TeamRoster).build_engine_team(st.players)
		opp_team = (st.rosters[info["opp"]] as TeamRoster).build_engine_team(st.players)
	else:
		user_team = ScoutTeam.build(st.rosters[rec.team_id], st.players, rng, rec.id)   # on the practice squad he is the starter
		opp_team = ScoutTeam.build(st.rosters[info["opp"]], st.players, rng)
		options["quarter_seconds"] = 405
	var gs := GameState.new()
	if kind == "league":
		gs.observer = Callable(ledger, "observe")
	gs.start(user_team, opp_team, pb(), options)
	var me: Player = null
	for p in user_team.all_players():
		if (p as Player).uid == rec.id:
			me = p
	if me == null:
		# a kicker or punter is not a field player: he is the team's specialist when he holds the job, else he is the backup who dresses no one
		for sp in [user_team.kicker, user_team.punter, user_team.long_snapper]:
			if sp != null and (sp as Player).uid == rec.id:
				me = sp
		if me == null:
			me = rec.to_engine_player()
	var slot: String = rec.slot if rec.slot != "" else CoachEval._home_slot(rec)
	if kind == "practice_squad":
		slot = CoachEval._home_slot(rec)
	var role: PlayerRole = RoleRegistry.create(RoleRegistry.group_for(rec.position, slot), user_team, slot)
	role.me = me
	role.strict_snaps = true
	role.sync_slot()
	gs.role = role
	var readiness: float = Practice.ready_for_game(rec)
	if rec.rust > 0:
		var rr: Array = (InjuryCare.cfg()["rehab"] as Dictionary)["rust_energy"]
		readiness = maxf(60.0, readiness - float(rr[clampi(rr.size() - rec.rust, 0, rr.size() - 1)]))      # back from an injury: a little rusty
	me.energy = readiness
	me.stamina_mult = Practice.stamina_mult(rec)
	var bonus: float = Practice.game_bonus(rec, String(info["opp"]))
	gs.user_bonus = bonus
	var snow: bool = false
	if playoff:
		var rounds: Array = st.league.playoff_rounds()
		var ridx: int = week - 100
		snow = Weather.snow_game(String(info["home"]), 0, st.league.regular_season_weeks(), String(rounds[ridx]["id"]) if (ridx >= 0 and ridx < rounds.size()) else "", int(st.season["seed"]))
	else:
		snow = Weather.snow_game(String(info["home"]), week, st.league.regular_season_weeks(), "", int(st.season["seed"]))
	var neutral: bool = false
	if playoff:
		var rounds2: Array = st.league.playoff_rounds()
		var ridx2: int = week - 100
		neutral = ridx2 >= 0 and ridx2 < rounds2.size() and String(rounds2[ridx2]["id"]) == "super_bowl"
	gs.set_stadium("" if neutral else String(info["home"]), snow)
	return {"snow": snow, "gs": gs, "role": role, "ledger": ledger, "kind": kind, "week": week, "info": info, "user_team": user_team, "opp_team": opp_team,
			"readiness": readiness, "bonus": bonus}


## Plays the user's snaps with default choices (tests and "sim my game").
static func bot_play(setup: Dictionary) -> void:
	var gs: GameState = setup["gs"]
	var guard: int = 0
	while not gs.game_over and guard < 900:
		guard += 1
		var ctx: PlayContext = gs.prepare_play()
		var res: PlayResult = gs.execute(ctx)
		gs.apply_result(ctx, res)


## The user's game rating is his real role grade, not the ledger's estimate.
static func _use_real_grade(ledger: GameLedger, uid: String, grade: float) -> void:
	if not ledger.lines.has(uid):
		return
	var line: Dictionary = ledger.lines[uid]
	line["rating_t"] = float(line.get("rating_t", 0.0)) - roundf(float(ledger.last_ratings.get(uid, 0.0)) * 10.0) + roundf(grade * 10.0)
	if not ledger.last_ratings.has(uid):
		line["rating_n"] = float(line.get("rating_n", 0.0)) + 1.0


## After the user's game: result, ledger, experience, grades, standings (league games). Returns the result record.
static func finish_user_game(st: CareerState, setup: Dictionary) -> Dictionary:
	var gs: GameState = setup["gs"]
	var role: PlayerRole = setup["role"]
	var rec: PlayerRecord = st.user_player()
	var info: Dictionary = setup["info"]
	var week: int = int(setup["week"])
	var kind: String = String(setup["kind"])
	var snaps: int = int(role.tally.get("snaps", 0))
	var grade: float = role.grade() if snaps > 0 else 0.0
	var graded: bool = grade > 0.0       # a role grade is -1 when he had no rep that counted
	if not graded and not role.has_method("kicks"):
		# a role player or backup whose only work is on the special teams (a returner, a gunner): graded on that
		var duty: Dictionary = gs.st_lines.get(rec.id, {})
		var dg: float = SpecialTeams.duty_grade(duty)
		if dg > 0.0:
			grade = dg
			graded = true
			snaps = roundi(float(duty.get("kr", 0.0)) + float(duty.get("pr", 0.0)) + float(duty.get("pr_fc", 0.0)) + float(duty.get("gun_reps", 0.0)))
	if not graded:
		grade = 0.0
	var us: int = int(gs.score[gs.user_team.id])
	var them: int = int(gs.score[gs.opp_team.id])
	if kind == "league":
		var home_score: int = us if bool(info["is_home"]) else them
		var away_score: int = them if bool(info["is_home"]) else us
		var s: Standings = standings(st)
		s.add_game(st.league, week, String(info["home"]), String(info["away"]), home_score, away_score, gs.ended_in_ot)
		var tstats: Dictionary = {}
		for tm in [gs.user_team, gs.opp_team]:
			tstats[String((tm as Team).id)] = gs.tracker.teams[(tm as Team).id]
		note_team_stats(st, week, String(info["home"]), String(info["away"]), tstats)
		_save_standings(st, s)
		var ledger: GameLedger = setup["ledger"]
		ledger.absorb_box(gs)
		if graded:
			_use_real_grade(ledger, rec.id, grade)
		GameLedger.merge_lines(st.ledger, ledger.lines)
		Contracts.note_grades(st, ledger.lines)
	var hurt_lines: Array = InjuryCare.apply_events(st, gs.injury_events) if kind == "league" else []
	var gained: Dictionary = Practice.after_game(rec, snaps, grade if graded else float(Practice.data()["game_xp"]["grade_center"]), 1.0 if kind == "league" else float(Practice.data()["game_xp"]["practice_squad_weight"]))
	var result: Dictionary = {"injury": hurt_lines, "week": week, "opp": String(info["opp"]), "kind": kind, "us": us, "them": them, "snaps": snaps, "grade": CareerJson.q(grade, 1), "xp": CareerJson.q(float(gained["xp"]), 1),
			"tier": rec.squad_tier, "readiness": CareerJson.q(float(setup["readiness"]), 1), "bonus": CareerJson.q(float(setup["bonus"]), 1)}
	var results: Array = st.season["results"]
	results.append(result)
	st.season["results"] = results
	return result


## His team's result in a week he did not play (hurt): the AI-played game of his team, kept in the season's results.
static func _inactive_result(st: CareerState, week: int, games: Array) -> Dictionary:
	var info: Dictionary = user_game(st, week)
	if info.is_empty():
		return {}
	for r in st.season["results"]:
		if int(r["week"]) == week:
			return {}      # he played it
	for g in games:
		if String(g["home"]) == String(info["home"]) and String(g["away"]) == String(info["away"]):
			var home: bool = bool(info["is_home"])
			var result: Dictionary = {"week": week, "opp": String(info["opp"]), "kind": "inactive", "us": int(g["home_score"]) if home else int(g["away_score"]),
					"them": int(g["away_score"]) if home else int(g["home_score"]), "snaps": 0, "grade": 0.0}
			var results: Array = st.season["results"]
			results.append(result)
			st.season["results"] = results
			return result
	return {}


## The rest of the week: the other games, the coaches' evaluation, the calendar. Returns {evaluation, league_games}.
static func finish_week(st: CareerState, week: int, include_user_in_sim: bool = false, sim_league: bool = true) -> Dictionary:
	var games: Array = sim_league_week(st, week, include_user_in_sim) if sim_league else []
	var rec: PlayerRecord = st.user_player()
	if bool(st.settings.get("user_cut", false)):
		st.settings.erase("user_cut")
		FreeAgency.user_offers(st)      # he was cut: the offers wait for him on the hub
		st.log_event("cut", "You have been released. Teams are interested: pick your next team.")
		rec.add_history(st.calendar.season, "cut", "Released for poor play; his contract is void.")
	var team_result: Dictionary = _inactive_result(st, week, games) if rec.team_id != "" else {}
	Practice.end_week(rec)
	var ev: Dictionary = {"changed": false, "text": ""}
	if rec.team_id != "" and InjuryCare.available(rec) and rec.status != "ir":
		ev = CoachEval.weekly(rec, st.players, st.rosters[rec.team_id])
	if bool(ev["changed"]):
		st.log_event("status", String(ev["text"]))
		var results: Array = st.season["results"]
		if not results.is_empty():
			(results[results.size() - 1] as Dictionary)["tier_after"] = rec.squad_tier
	st.advance()
	return {"evaluation": ev, "league_games": games.size(), "result": team_result}


## A whole week without the UI: three practice blocks from `plan` (option ids), the user's game by the bot, the rest of the week.
static func auto_week(st: CareerState, plan: Array = ["technique", "install", "film"], sim_league: bool = true) -> Dictionary:
	begin(st)
	var week: int = st.calendar.week()
	var rec: PlayerRecord = st.user_player()
	var cluster: String = ""
	var cl: Array = Practice.clusters(rec.position)
	if not cl.is_empty():
		cluster = String(cl[0]["id"])
	for i in Practice.blocks_per_week():
		var opt: String = String(plan[i % plan.size()])
		if opt == "film" and user_game(st, week).is_empty():
			opt = "install"
		if opt == "study_vet" and not Practice.has_vet(rec, st.players, st.rosters[rec.team_id]):
			opt = "install"
		do_block(st, opt, cluster)
	var setup: Dictionary = prepare_user_game(st, week)
	var result: Dictionary = {}
	if not bool(setup.get("bye", false)):
		bot_play(setup)
		result = finish_user_game(st, setup)
	var fin: Dictionary = finish_week(st, week, false, sim_league)
	fin["result"] = result
	if st.settings.has("fa_offers"):      # (headless) he was cut this week: he takes the best offer
		FreeAgency.user_accept(st, FreeAgency.user_best_index(st))
	return fin


## True once the regular season is over (the playoffs are the next phase of the build).
static func regular_season_over(st: CareerState) -> bool:
	return not st.calendar.is_phase("regular_season") and not st.calendar.is_phase("otas") and not st.calendar.is_phase("training_camp") and not st.calendar.is_phase("preseason")
