extends SceneTree
## A created nickel corner (CB / slot CB3 / detail NB) through a career season: he is graded by NickelRole at CB3 (or CornerbackRole
## if his stats win him an outside spot), the coaches' tier rule compares him with the corners who are not starting outside, and his
## home spot is CB3.
##   CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/nickel_user_check.gd -- [weeks] [seed] [archetype] [letter]

var passed: int = 0
var failed: int = 0


func ok(c: bool, what: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var weeks: int = int(a[0]) if a.size() > 0 else 6
	var seed: int = int(a[1]) if a.size() > 1 else 11
	var arch: String = a[2] if a.size() > 2 else "slot_blitzer"
	var letter: String = a[3] if a.size() > 3 else "A"
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "CB", "slot": "CB3", "archetype": arch, "points": {}, "letter": letter, "name": "Nickel Tester", "number": 24, "height_in": 71, "weight_lb": 195}
	var made: Dictionary = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())
	ok(bool(made["ok"]), "the nickel is created: %s" % str(made.get("error", "")))
	var rec: PlayerRecord = made["record"]
	ok(rec.position == "CB" and rec.detail == "NB" and DepthRules.detail_of(rec) == "NB", "CB / NB")
	ok(CoachEval._home_slot(rec) == "CB3", "his home spot is CB3 (%s)" % CoachEval._home_slot(rec))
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
		CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
	CareerSeason.preseason_step(st)
	ok(st.calendar.is_phase("regular_season"), "the regular season starts (%s)" % st.calendar.phase_id() if st.calendar.has_method("phase_id") else "the regular season starts")
	var r: TeamRoster = st.rosters[rec.team_id]
	print("drafted by %s | tier %s slot %s | CB ovr %.1f NB ovr %.1f" % [rec.team_id, rec.squad_tier, rec.slot, DepthRules.overall_at(rec.stats, "CB"), DepthRules.overall_at(rec.stats, "NB")])
	for t in ["starter", "role", "backup"]:
		var rv: PlayerRecord = CoachEval.rival_for(rec, st.players, r, t)
		print("  %-8s gap %+5.1f vs %s" % [t, CoachEval.gap_for(rec, st.players, r, t), "nobody" if rv == null else "%s (%s, NB ovr %.1f)" % [rv.name, DepthRules.detail_of(rv), DepthRules.overall_at(rv.stats, "NB")]])
		if rv != null:
			ok(rv.id != r.depth.get("CB_L", "") and rv.id != r.depth.get("CB_R", ""), "his %s rival is not an outside starter" % t)
	print("  depth: CB_L %s | CB_R %s | CB3 %s | CB4 %s" % [_nm(st, r, "CB_L"), _nm(st, r, "CB_R"), _nm(st, r, "CB3"), _nm(st, r, "CB4")])
	var n: int = 0
	while st.calendar.is_phase("regular_season") and n < weeks:
		n += 1
		var week: int = st.calendar.week()
		CareerSeason.begin(st)
		for i in Practice.blocks_per_week():
			CareerSeason.do_block(st, "install", "")
		var setup: Dictionary = CareerSeason.prepare_user_game(st, week)
		var line: String = "wk %2d tier %-14s slot %-5s" % [week, rec.squad_tier, rec.slot]
		if not bool(setup.get("bye", false)):
			var role: PlayerRole = setup["role"]
			var want: String = "NickelRole" if (role.slot == "CB3" or role.slot == "CB4") else ("CornerbackRole" if role.slot.begins_with("CB_") else "?")
			var cls: String = "NickelRole" if role is NickelRole else ("CornerbackRole" if role is CornerbackRole else "other")
			ok(cls == want, "week %d: role %s at %s" % [week, cls, role.slot])
			CareerSeason.bot_play(setup)
			var res: Dictionary = CareerSeason.finish_user_game(st, setup)
			line += " %-14s at %-4s snaps %2d grade %5.1f" % [cls, role.slot, int(res["snaps"]), float(res["grade"])]
			if role is NickelRole:
				var pg: Dictionary = (role as NickelRole).part_grades()
				line += " | cov %.0f run %.0f blitz %.0f | blitz %d press %d sacks %.1f tkl %d" % [float(pg["coverage"][0]), float(pg["run"][0]), float(pg["blitz"][0]),
						int(role.tally["blitz_reps"]), int(role.tally["blitz_wins"]), float(role.tally["sacks"]), int(role.tally["tackles"])]
		else:
			line += " bye"
		print(line)
		CareerSeason.finish_week(st, week, false, true)
	print("nickel_user_check: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _nm(st: CareerState, r: TeamRoster, s: String) -> String:
	var id: String = String(r.depth.get(s, ""))
	return "-" if id == "" else "%s (%s)" % [(st.players[id] as PlayerRecord).name, DepthRules.detail_of(st.players[id])]
