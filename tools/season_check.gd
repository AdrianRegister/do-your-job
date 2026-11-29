extends SceneTree
## Phase 4 acceptance: godot --headless --path . --script res://tools/season_check.gd -- <mode> [seed]
## modes: unit (practice, evaluation and save checks), snaps (snap share by squad tier and position), season (full seasons for
## four careers: schedule, standings, promotions)

var passed: int = 0
var failed: int = 0
const POS: Array = ["OL", "TE", "WR", "RB", "DL", "LB", "CB", "S"]


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


## A career at the start of season 1 (after the draft), the user at the given position.
func _career(seed: int, pos: String, letter: String, arch_i: int = 0, slot_i: int = 0) -> CareerState:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var archs: Array = PlayerFactory.archetype_list(pos)
	var slots: Array = PlayerFactory.slots_for(pos)
	var req: Dictionary = {"position": pos, "slot": String(slots[slot_i % slots.size()]), "archetype": String(archs[arch_i % archs.size()]["id"]), "points": {},
			"letter": letter, "name": "Test Prospect", "number": 13, "height_in": 74, "weight_lb": 230}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()    # rookie signing -> season 1
	return st


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "unit"
	var seed: int = int(args[1]) if args.size() > 1 else 1
	match mode:
		"unit":
			_unit(seed)
		"snaps":
			_snaps(seed)
		"season":
			_seasons(seed)
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _unit(seed: int) -> void:
	var st: CareerState = _career(seed, "WR", "B", 1, 0)
	ok(st.calendar.is_phase("otas"), "the intro ends at the first OTA block (%s)" % st.calendar.describe())
	var rec: PlayerRecord = st.user_player()
	CareerSeason.begin(st)
	var p: Dictionary = Practice.prep_of(rec)
	var m0: float = rec.scheme_mastery
	print("start: mastery %.1f, trust %.1f, tier %s, team %s" % [m0, rec.coach_trust, rec.squad_tier, rec.team_id])
	# practice effects
	CareerSeason.offseason_block(st, "install", "")
	ok(rec.scheme_mastery > m0 + 5.0, "installing raises scheme mastery (%.1f -> %.1f)" % [m0, rec.scheme_mastery])
	var xp0: float = rec.xp_bank
	CareerSeason.offseason_block(st, "technique", String(Practice.clusters("WR")[0]["id"]))
	ok(rec.xp_bank > xp0 + 20.0 and (p["focus"] as Dictionary).has("route_man"), "technique work earns experience in the chosen cluster")
	var f0: float = float(p["fatigue"])
	CareerSeason.offseason_block(st, "scout_team", String(Practice.clusters("WR")[2]["id"]))
	ok(float(p["fatigue"]) > f0 + 4.0, "scout team reps tire you")
	CareerSeason.offseason_block(st, "conditioning", "")
	ok(Practice.ready_for_game(rec) < 100.0, "fatigue lowers readiness (%.1f)" % Practice.ready_for_game(rec))
	for i in 3:
		Practice.do_block(rec, "rest", "")
	ok(Practice.ready_for_game(rec) >= 99.0, "rest restores readiness")
	ok(Practice.stamina_mult(rec) < 1.0, "conditioning slows the drain")
	ok(st.calendar.is_phase("otas") == false and st.calendar.is_phase("training_camp"), "the calendar moved to camp after three OTA blocks")
	for i in 3:
		CareerSeason.offseason_block(st, "install", "")
	ok(st.calendar.is_phase("preseason"), "four camp blocks lead to the preseason")
	ok(rec.scheme_mastery > 40.0, "mastery after OTAs and camp of installing: %.1f" % rec.scheme_mastery)
	var pre: Dictionary = CareerSeason.preseason_step(st)
	print("preseason: %s (score %.1f)" % [pre["text"], float(pre["score"])])
	ok(st.calendar.is_phase("regular_season") and st.calendar.week() == 1, "week 1 follows the preseason")
	ok(["starter", "role", "backup", "practice_squad"].has(rec.squad_tier), "a tier was assigned: %s" % rec.squad_tier)
	# a game: film study bonus and mastery penalty
	var sched: LeagueSchedule = CareerSeason.schedule(st)
	ok(sched.validate(st.league).is_empty(), "the season's schedule is valid")
	var week: int = 1
	var info: Dictionary = CareerSeason.user_game(st, week)
	rec.scheme_mastery = 0.0
	var b0: float = Practice.game_bonus(rec, String(info.get("opp", "")))
	rec.scheme_mastery = 80.0
	var b1: float = Practice.game_bonus(rec, String(info.get("opp", "")))
	ok(b0 < -3.5 and absf(b1) < 0.01, "zero mastery costs about 4 rating points, 80 mastery costs none (%.1f, %.1f)" % [b0, b1])
	p["film_for"] = String(info.get("opp", ""))
	p["film_bonus"] = 1.5
	ok(Practice.game_bonus(rec, String(info.get("opp", ""))) > 1.0 and Practice.game_bonus(rec, "ZZZ") < 0.1, "film study helps against that opponent only")
	# a whole week through the real functions
	for i in 3:
		CareerSeason.do_block(st, "install", "")
	var setup: Dictionary = CareerSeason.prepare_user_game(st, week)
	ok(setup.has("gs") and (setup["role"] as PlayerRole).me.uid == rec.id, "the user's game is built with him as the role player (%s game)" % setup.get("kind", "?"))
	CareerSeason.bot_play(setup)
	var res: Dictionary = CareerSeason.finish_user_game(st, setup)
	print("week 1 result: ", res)
	var fin: Dictionary = CareerSeason.finish_week(st, week)
	var wk_games: int = CareerSeason.schedule(st).games_of_week(week).size()
	ok(fin["league_games"] == wk_games - 1, "the other games of the week were played (%d)" % fin["league_games"])
	var s: Standings = CareerSeason.standings(st)
	var played: int = 0
	for t in s.teams:
		played += s.games_played(t)
	ok(played == 2 * wk_games, "standings hold this week's games (%d team-games)" % played)
	ok(st.calendar.week() == 2, "the calendar is at week 2")
	# save and load mid-season
	var back: CareerState = CareerState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict(), "", true, true)))
	ok(CareerJson.canon(back.to_dict()) == CareerJson.canon(st.to_dict()), "a career mid-season saves and loads identically")
	ok(CareerSeason.schedule(back).total_games() == st.league.team_count() * st.league.games_per_team() / 2 and CareerSeason.standings(back).games.size() == CareerSeason.standings(st).games.size(), "schedule and standings survive")


func _snaps(seed: int) -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var tiers_run: Array = String(a[3]).split(",") if a.size() > 3 else ["starter", "role", "backup", "practice_squad"]
	var n_games: int = int(a[4]) if a.size() > 4 else 6
	print("== Snap share of the user's unit by squad tier (6 games each; main game for starter/role/backup, half game for practice squad) ==")
	print("pos  starter   role  backup  practice squad   (a tier that was not run shows 0)")
	var summary: Dictionary = {}
	var only: String = OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size() > 2 else ""
	for pos in POS:
		if only != "" and pos != only:
			continue
		var cells: Array = []
		for tier in tiers_run:
			var st: CareerState = _career(seed * 13 + POS.find(pos), String(pos), "B", 0, 0)
			var rec: PlayerRecord = st.user_player()
			var roster: TeamRoster = st.rosters[rec.team_id]
			CareerSeason.begin(st)
			var shares: Array = []
			var week: int = 1
			for g in n_games:
				CoachEval.move_to(rec, st.players, roster, tier)
				if st.calendar.week() == 0:
					# jump the calendar to the regular season
					while not st.calendar.is_phase("regular_season"):
						st.advance()
				week = st.calendar.week()
				var setup: Dictionary = CareerSeason.prepare_user_game(st, week)
				if bool(setup.get("bye", false)):
					CareerSeason.finish_week(st, week, false, false)
					continue
				CareerSeason.bot_play(setup)
				var gs: GameState = setup["gs"]
				var role: PlayerRole = setup["role"]
				var side_team: Team = gs.user_team if role.side == "offense" else gs.opp_team
				var unit_plays: float = float((gs.tracker.teams[side_team.id] as Dictionary)["plays"])
				if role.side == "offense":
					unit_plays = float((gs.tracker.teams[gs.user_team.id] as Dictionary)["plays"])
				else:
					unit_plays = float((gs.tracker.teams[gs.opp_team.id] as Dictionary)["plays"])
				shares.append(float(role.tally.get("snaps", 0)) / maxf(unit_plays, 1.0))
				CareerSeason.finish_user_game(st, setup)
				CareerSeason.finish_week(st, week, false, false)
			var avg: float = 0.0
			for v in shares:
				avg += float(v)
			avg /= maxf(float(shares.size()), 1.0)
			cells.append(avg)
			summary["%s/%s" % [pos, tier]] = avg
		var shown: Array = []
		for tr in ["starter", "role", "backup", "practice_squad"]:
			shown.append(100.0 * float(summary.get("%s/%s" % [pos, tr], 0.0)))
		print("%-3s  %6.0f%%  %5.0f%%  %5.0f%%  %6.0f%%" % [pos, shown[0], shown[1], shown[2], shown[3]])
	for pos2 in POS:
		if only != "" and pos2 != only:
			continue
		if tiers_run.size() < 4:
			continue
		var a2: float = float(summary["%s/starter" % pos2])
		var b2: float = float(summary["%s/role" % pos2])
		var c2: float = float(summary["%s/backup" % pos2])
		ok(a2 >= b2 - 0.02 and b2 >= c2 - 0.02, "%s: starter >= role >= backup in snaps (%.2f %.2f %.2f)" % [pos2, a2, b2, c2])


func _seasons(seed: int) -> void:
	var cases: Array = [["WR", "A", 0, 0], ["CB", "B", 1, 0], ["OL", "C", 2, 1], ["LB", "F", 0, 0]]
	for cs in cases:
		var t0: int = Time.get_ticks_msec()
		var st: CareerState = _career(seed * 7 + int(cases.find(cs)), String(cs[0]), String(cs[1]), int(cs[2]), int(cs[3]))
		var rec: PlayerRecord = st.user_player()
		print("\n== %s, potential %s: drafted %s, start tier %s ==" % [cs[0], cs[1], rec.draft, rec.squad_tier])
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		var pre: Dictionary = CareerSeason.preseason_step(st)
		print("preseason: tier %s | %s" % [rec.squad_tier, pre["text"]])
		var tiers: Array = []
		var weeks: int = 0
		while st.calendar.is_phase("regular_season"):
			var wk: int = st.calendar.week()
			var fin: Dictionary = CareerSeason.auto_week(st)
			weeks += 1
			tiers.append(rec.squad_tier[0].to_upper() + rec.squad_tier.substr(1, 1))
			if bool(fin["evaluation"]["changed"]):
				print("  week %d: %s (score %.0f)" % [wk, fin["evaluation"]["text"], float(fin["evaluation"]["score"])])
		var s: Standings = CareerSeason.standings(st)
		for t in s.teams:
			ok(s.games_played(t) == 14, "%s played 14 games (%d)" % [t, s.games_played(t)])
		ok(weeks == 15, "15 weeks were played (%d)" % weeks)
		ok(st.calendar.is_phase("playoffs"), "the season ends at the playoffs (%s)" % st.calendar.describe())
		var rows: Array = []
		for t2 in s.order(st.league.team_ids()):
			rows.append("%s %s" % [t2, s.record_text(t2)])
		print("standings: ", " | ".join(rows))
		var snaps: int = 0
		var games: int = 0
		var gsum: float = 0.0
		for r in st.season["results"]:
			if int(r["snaps"]) > 0:
				snaps += int(r["snaps"])
				games += 1
				gsum += float(r["grade"])
		print("%s: %d games with snaps, %.0f snaps in all, mean grade %.1f; xp bank %.0f, mastery %.0f, trust %.0f, tier path %s" % [rec.name, games, float(snaps), gsum / maxf(float(games), 1.0), rec.xp_bank, rec.scheme_mastery, rec.coach_trust, "".join(tiers)])
		ok(CareerJson.canon(CareerState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict(), "", true, true))).to_dict()) == CareerJson.canon(st.to_dict()), "the season-end career saves and loads identically")
		print("   (%.0f s)" % (float(Time.get_ticks_msec() - t0) / 1000.0))
