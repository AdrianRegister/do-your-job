extends SceneTree
## Success rate (EPA > 0): sims Quick Game style games and prints the recap row ("48% / 41% / 45%") and the league-wide rates (NFL 2023-25: 44.5% of
## plays, 45.8% of dropbacks, 42.6% of designed runs), checks a separate count from the play loop agrees with the tracker, then sims 3 career weeks
## and prints the hub's team table (SUCC%, SUCC PASS%, SUCC RUN%, SUCC% ALLOWED).
## CAREER_SLOT=zz_suc PRESET=full godot --headless --path . --script res://tools/success_rate_check.gd -- [games]

var ok: bool = true


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 20
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var tot := {"sp": 0, "sr": 0, "np": 0, "nr": 0}
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 3000 + g})
		var mine := {}      # an independent count from outside the tracker, by team: [pass successes, dropbacks, run successes, runs]
		for t in [a, b]:
			mine[t.id] = [0, 0, 0, 0]
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var off: Team = gs.offense
			var conv_try: bool = gs.conv_team != null
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage" or res.outcome == "penalty" or conv_try:
				continue
			var i0: int = 2 if String(ctx.off_call["type"]) == "run" else 0
			mine[off.id][i0 + 1] += 1
			if res.epa > 0.0:
				mine[off.id][i0] += 1
		for t in [a, b]:
			var ts: Dictionary = gs.tracker.teams[t.id]
			var got: Array = [int(ts["succ_pass"]), int(ts["n_pass"]), int(ts["succ_rush"]), int(ts["n_rush"])]
			if got != mine[t.id]:
				ok = false
				print("  MISMATCH %s: tracker %s vs loop %s" % [t.id, str(got), str(mine[t.id])])
			tot["sp"] += got[0]
			tot["np"] += got[1]
			tot["sr"] += got[2]
			tot["nr"] += got[3]
		for r in gs.tracker.team_rows(a, b, gs.score):
			if String(r[0]).begins_with("Success rate"):
				print("game %2d %s-%s  %-18s | %-18s  (compare %.0f vs %.0f)" % [g + 1, a.id, b.id, r[1], r[2],
						RecapSummary.compare_value(String(r[0]), String(r[1])), RecapSummary.compare_value(String(r[0]), String(r[2]))])
	print("ALL  success %s   (pass / rush / all)   plays %d" % [StatTracker.succ_text({"n_pass": tot["np"], "n_rush": tot["nr"], "succ_pass": tot["sp"], "succ_rush": tot["sr"]}), tot["np"] + tot["nr"]])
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
	hub.epa_sort = "succ"
	hub.epa_desc = true
	hub._epa_fill()
	var cols := {}
	for i in CareerHubScreen.EPA_COLS.size():
		var k: String = String(CareerHubScreen.EPA_COLS[i][1])
		if k.begins_with("succ"):
			cols[k] = i
	ok = ok and hub._epa_rows.size() == st.league.team_count() and cols.size() == 4
	# league totals from the table: what offenses got must equal what defenses allowed
	var off_sum: float = 0.0
	var def_sum: float = 0.0
	for r in hub._epa_rows:
		off_sum += float(r["succ"])
		def_sum += float(r["succ_def"])
	print("mean SUCC%% %.2f   mean SUCC%% ALLOWED %.2f" % [off_sum / hub._epa_rows.size(), def_sum / hub._epa_rows.size()])
	var it: TreeItem = hub.epa_tree.get_root().get_first_child()
	var n: int = 0
	print("hub team table, best success rate first:")
	while it != null:
		if n < 5:
			print("  %s  GP %s  SUCC%% %s  PASS %s  RUN %s  ALLOWED %s" % [it.get_text(0), it.get_text(2), it.get_text(cols["succ"]),
					it.get_text(cols["succ_pass"]), it.get_text(cols["succ_rush"]), it.get_text(cols["succ_def"])])
		for k2 in cols:
			if it.get_text(cols[k2]) == "-":
				ok = false
		n += 1
		it = it.get_next()
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
