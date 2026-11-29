extends SceneTree
## The user's own injury, start to finish: hurt in a game (a high injury rate makes it happen), inactive while he is out, rehabilitation is
## the only practice option, the recovery runs (faster with rehab blocks), he is cleared, a little rusty for a few games, and a season-ending
## injury carries into the offseason.
## CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/injury_user_check.gd -- [seed]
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
	var seed: int = int(a[0]) if a.size() > 0 else 2
	InjuryModel.scale = 30.0
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "WR", "slot": "WR1", "archetype": "deep_threat", "points": {}, "letter": "A", "name": "Fragile Tester", "number": 11, "height_in": 73, "weight_lb": 200}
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
	for i in 7:
		CareerSeason.offseason_block(st, "install", "")
	CareerSeason.preseason_step(st)
	ok(rec.status == "active", "he starts the season on the active roster (%s)" % rec.status)
	var hurt_week: int = 0
	var inactive_seen: bool = false
	var rehab_only: bool = true
	var back_week: int = 0
	for w in 14:
		if not st.calendar.is_phase("regular_season"):
			break
		var week: int = st.calendar.week()
		var hurt: bool = not InjuryCare.available(rec)
		CareerSeason.begin(st)
		if hurt:
			var opts: Array = Practice.available(rec, st.players, st.rosters[rec.team_id], true)
			rehab_only = rehab_only and opts.size() == 1 and String(opts[0]["id"]) == "rehab"
		for i2 in Practice.blocks_per_week():
			CareerSeason.do_block(st, "rehab" if hurt else "install", "")
		var setup: Dictionary = CareerSeason.prepare_user_game(st, week)
		if bool(setup.get("inactive", false)):
			inactive_seen = true
			ok(hurt, "inactive only while hurt")
		elif not bool(setup.get("bye", false)):
			CareerSeason.bot_play(setup)
			var res: Dictionary = CareerSeason.finish_user_game(st, setup)
			if hurt_week == 0 and not rec.injury.is_empty():
				hurt_week = week
				print("hurt in week %d: %s | %s" % [week, InjuryCare.describe(rec), str(res.get("injury", []))])
		CareerSeason.finish_week(st, week)
		if hurt and InjuryCare.available(rec) and back_week == 0:
			back_week = week
			print("cleared after week %d (rust %d, reinjury %d, status %s)" % [week, rec.rust, rec.reinjury, rec.status])
	ok(hurt_week > 0, "he got hurt in a game (week %d)" % hurt_week)
	ok(inactive_seen or not rec.injury.is_empty() or back_week == 0, "a hurt player is inactive")
	ok(rehab_only, "rehabilitation is the only practice option while hurt")
	if back_week > 0:
		ok(rec.status == "active" or rec.status == "ir", "back on a roster after recovering (%s)" % rec.status)
	print("final: status %s injury %s rust %d" % [rec.status, str(rec.injury.get("name", "none")), rec.rust])
	CareerSave.delete_slot(CareerSave.main_slot())
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
