extends SceneTree
## Explosive play rate: sims Quick Game style games and prints the recap row ("7 of 64 (10.9%)") and the league-wide rates (NFL 2023-25: 9.7% of
## plays; 10.3% of runs go 10+, 8.9% of pass attempts complete for 20+), checks a separate count from the play loop agrees with the tracker,
## then sims 3 career weeks and prints the hub's team table (EXPL%, EXPL RUN%, EXPL PASS%, EXPL% ALLOWED).
## CAREER_SLOT=zz_xpl PRESET=full godot --headless --path . --script res://tools/explosive_rate_check.gd -- [games]

var ok: bool = true


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 20
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var tot := {"xr": 0, "xp": 0, "nr": 0, "np": 0}
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 3000 + g})
		var mine := {}      # an independent count from outside the engine, by team: [10+ runs, runs, 20+ completions, dropbacks]
		for t in [a, b]:
			mine[t.id] = [0, 0, 0, 0]
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var off: Team = gs.offense
			var conv_try: bool = gs.conv_team != null      # a two-point try is not a play for the stats (as in the NFL)
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage" or res.outcome == "penalty" or conv_try:
				continue
			if String(ctx.off_call["type"]) == "run":
				mine[off.id][1] += 1
				if res.outcome == "run" and res.yards >= 10:
					mine[off.id][0] += 1
			else:
				mine[off.id][3] += 1
				if (res.outcome == "complete" and res.yards >= 20) or (res.scramble and res.yards >= 10):      # (a 10+ scramble: pass side)
					mine[off.id][2] += 1
		for t in [a, b]:
			var ts: Dictionary = gs.tracker.teams[t.id]
			var got: Array = [int(ts["explosive_run"]), int(ts["n_rush"]), int(ts["explosive_pass"]), int(ts["n_pass"])]
			if got != mine[t.id] or int(ts["explosive"]) != got[0] + got[2]:
				ok = false
				print("  MISMATCH %s: tracker %s vs loop %s" % [t.id, str(got), str(mine[t.id])])
			tot["xr"] += got[0]
			tot["nr"] += got[1]
			tot["xp"] += got[2]
			tot["np"] += got[3]
		for r in gs.tracker.team_rows(a, b, gs.score):
			if String(r[0]).begins_with("Explosive plays"):
				print("game %2d %s-%s  %-20s | %-20s  (compare %.1f vs %.1f)" % [g + 1, a.id, b.id, r[1], r[2],
						RecapSummary.compare_value(String(r[0]), String(r[1])), RecapSummary.compare_value(String(r[0]), String(r[2]))])
	print("ALL  explosive %s   runs 10+ %s   passes 20+ %s" % [StatTracker.expl_text(tot["xr"] + tot["xp"], tot["nr"] + tot["np"]),
			StatTracker.expl_text(tot["xr"], tot["nr"]), StatTracker.expl_text(tot["xp"], tot["np"])])
	if tot["nr"] + tot["np"] == 0:
		ok = false
	if not CareerSave.test_slot_or_quit(self):
		return
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 5)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": String(PlayerFactory.archetype_list("LB")[0]["id"]), "points": {}, "letter": "B", "name": "Test Prospect", "number": 13, "height_in": 74, "weight_lb": 230}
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
	state = st
	hub = CareerHubScreen.new()
	hub.state = st
	root.add_child(hub)


var state: CareerState
var hub: CareerHubScreen
var frames: int = 0


func _process(_d: float) -> bool:
	frames += 1
	if frames < 3:
		return false
	var st: CareerState = state
	for wk in range(1, 4):
		CareerSeason.sim_league_week(st, wk, true)
	hub._show_overlay("epa")
	hub.epa_sort = "expl_pct"
	hub.epa_desc = true
	hub._epa_fill()
	var cols := {}
	for i in CareerHubScreen.EPA_COLS.size():
		var k: String = String(CareerHubScreen.EPA_COLS[i][1])
		if k.begins_with("expl_"):
			cols[k] = i
	ok = ok and hub._epa_rows.size() == st.league.team_count() and cols.size() == 4
	# league totals from the table: what offenses got must equal what defenses allowed
	var off_sum: float = 0.0
	var def_sum: float = 0.0
	for r in hub._epa_rows:
		off_sum += float(r["expl_pct"])
		def_sum += float(r["expl_def_pct"])
	print("mean EXPL%% %.2f   mean EXPL%% ALLOWED %.2f" % [off_sum / hub._epa_rows.size(), def_sum / hub._epa_rows.size()])
	var it: TreeItem = hub.epa_tree.get_root().get_first_child()
	var n: int = 0
	print("hub team table, best explosive rate first:")
	while it != null:
		if n < 5:
			print("  %s  GP %s  EXPL%% %s  RUN %s  PASS %s  ALLOWED %s" % [it.get_text(0), it.get_text(2), it.get_text(cols["expl_pct"]),
					it.get_text(cols["expl_run_pct"]), it.get_text(cols["expl_pass_pct"]), it.get_text(cols["expl_def_pct"])])
		for k2 in cols:
			if it.get_text(cols[k2]) == "-":
				ok = false
		n += 1
		it = it.get_next()
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
