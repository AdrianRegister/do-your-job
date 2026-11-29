extends SceneTree
## Injuries through a career season: game and practice injuries land on the records, moderate and worse go to injured reserve, the
## rosters are topped up (53 active, 16 on the practice squad, every position covered), the depth chart skips the hurt, players
## heal and come back, and the free-agent pool / street free agents cover a crisis.
## CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/injury_career_check.gd -- [weeks, default 14] [seed]
var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var weeks: int = int(a[0]) if a.size() > 0 else 14
	var seed: int = int(a[1]) if a.size() > 1 else 3
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {}, "letter": "B", "name": "Injury Tester", "number": 21, "height_in": 72, "weight_lb": 190}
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
	st.advance()
	CareerSeason.begin(st)
	for i in 3:
		CareerSeason.offseason_block(st, "install", "")
	for i in 4:
		CareerSeason.offseason_block(st, "technique", "man_coverage")
	CareerSeason.preseason_step(st)
	InjuryCare.tally = {}
	var pool0: int = 0
	for id in st.players:
		if (st.players[id] as PlayerRecord).status == "free_agent":
			pool0 += 1
	var max_ir: int = 0
	var short_roster: int = 0
	var bad_depth: int = 0
	var user_hurt_weeks: int = 0
	var rehab_blocks: int = 0
	for w in weeks:
		if not st.calendar.is_phase("regular_season"):
			break
		var rc: PlayerRecord = st.user_player()
		var hurt: bool = not InjuryCare.available(rc)
		if hurt:
			user_hurt_weeks += 1
		var plan: Array = ["rehab", "rehab", "rehab"] if hurt else ["technique", "install", "film"]
		CareerSeason.begin(st)
		var week: int = st.calendar.week()
		for i2 in Practice.blocks_per_week():
			var opt: String = String(plan[i2 % plan.size()])
			if opt == "film" and CareerSeason.user_game(st, week).is_empty():
				opt = "install"
			if opt == "rehab":
				rehab_blocks += 1
			CareerSeason.do_block(st, opt, "man_coverage" if opt == "technique" else "")
		var setup: Dictionary = CareerSeason.prepare_user_game(st, week)
		if not bool(setup.get("bye", false)):
			CareerSeason.bot_play(setup)
			CareerSeason.finish_user_game(st, setup)
		elif bool(setup.get("inactive", false)):
			ok(hurt, "only a hurt player is inactive")
		CareerSeason.finish_week(st, week)
		for tid in st.rosters:
			var r: TeamRoster = st.rosters[tid]
			max_ir = maxi(max_ir, r.ir_ids.size())
			if r.active_ids.size() != 53 or r.practice_ids.size() > 16:
				short_roster += 1
			if not (r.validate_depth(st.players) as Array).is_empty():
				bad_depth += 1
	var total: int = 0
	for t in InjuryCare.tally:
		total += int(InjuryCare.tally[t])
	var team_games: float = float(weeks) * float(st.rosters.size())
	var tl: float = float(int(InjuryCare.tally.get("light", 0)) + int(InjuryCare.tally.get("moderate", 0)) + int(InjuryCare.tally.get("season_ending", 0)))
	print("weeks %d | injuries applied %s | time-loss per team-game %.2f | max on IR for one team %d | user hurt weeks %d, rehab blocks %d" % [weeks, str(InjuryCare.tally), tl / team_games * 2.0 / 2.0, max_ir, user_hurt_weeks, rehab_blocks])
	ok(total > 0, "injuries happened")
	ok(short_roster == 0, "every team kept 53 active and at most 16 on the practice squad (%d bad team-weeks)" % short_roster)
	ok(bad_depth == 0, "every depth chart stayed valid (%d bad)" % bad_depth)
	var healed: int = 0
	var on_ir: int = 0
	var hurt_active: int = 0
	var fa_now: int = 0
	for id2 in st.players:
		var r2: PlayerRecord = st.players[id2]
		if r2.status == "ir":
			on_ir += 1
			ok(not r2.injury.is_empty(), "a player on IR has an injury record")
		if r2.status == "active" and not r2.injury.is_empty():
			hurt_active += 1
		if r2.status == "free_agent":
			fa_now += 1
		if r2.injury.is_empty() and r2.reinjury > 0:
			healed += 1
	print("on IR now %d, hurt but active %d, recently back %d, free agents %d (was %d), players total %d" % [on_ir, hurt_active, healed, fa_now, pool0, st.players.size()])
	ok(on_ir > 0, "some players are on injured reserve")
	# a depth chart has nobody hurt in it
	var leak: int = 0
	for tid2 in st.rosters:
		var r3: TeamRoster = st.rosters[tid2]
		for slot in r3.depth:
			if not InjuryCare.available(st.players[r3.depth[slot]]):
				leak += 1
	ok(leak == 0, "nobody hurt is in a depth chart (%d)" % leak)
	var odd: int = 0
	for tid3 in st.rosters:
		var r4: TeamRoster = st.rosters[tid3]
		for slot4 in r4.depth:
			var rc4: PlayerRecord = st.players[r4.depth[slot4]]
			if rc4.engine_group() == "QB" and slot4 != "QB":
				odd += 1
	ok(odd == 0, "a quarterback never plays another position (%d)" % odd)
	CareerSave.delete_slot(CareerSave.main_slot())
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
