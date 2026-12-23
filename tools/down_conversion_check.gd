extends SceneTree
## 3rd and 4th down conversions: sims Quick Game style games and prints the recap rows ("5/12 (42%)") and the league-wide rates
## (NFL 2023-25: 39.3% on 3rd down, 54.5% on 4th), checks a separate count from the play loop agrees with the tracker, then sims 3 career
## weeks and prints the hub's team table (3RD DOWN, 4TH DOWN).
## CAREER_SLOT=zz_dcv PRESET=full godot --headless --path . --script res://tools/down_conversion_check.gd -- [games]

var ok: bool = true


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 20
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var tot := {"third_att": 0, "third_conv": 0, "fourth_att": 0, "fourth_conv": 0}
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 2000 + g})
		var mine := {}      # an independent count from outside the engine, by team: [att3, conv3, att4, conv4]
		for t in [a, b]:
			mine[t.id] = [0, 0, 0, 0]
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var off: Team = gs.offense
			var d0: int = gs.down
			var sc0: int = int(gs.score[off.id])
			var conv_try: bool = gs.conv_team != null
			gs.apply_result(ctx, res)
			var counts: bool = d0 >= 3 and not conv_try and res.outcome != "penalty" and (ctx.kind == "scrimmage" or String(res.outcome).begins_with("fake_"))
			if counts:
				var i: int = 0 if d0 == 3 else 2
				mine[off.id][i] += 1
				if int(gs.score[off.id]) - sc0 >= 6 or (gs.offense == off and gs.down == 1):
					mine[off.id][i + 1] += 1
		for t in [a, b]:
			var ts: Dictionary = gs.tracker.teams[t.id]
			var got: Array = [int(ts["third_att"]), int(ts["third_conv"]), int(ts["fourth_att"]), int(ts["fourth_conv"])]
			if got != mine[t.id] or got[1] > got[0] or got[3] > got[2]:
				ok = false
				print("  MISMATCH %s: tracker %s vs loop %s" % [t.id, str(got), str(mine[t.id])])
			for k in tot:
				tot[k] += int(ts[k])
		for r in gs.tracker.team_rows(a, b, gs.score):
			if String(r[0]).ends_with("down conversions"):
				print("game %2d %s-%s  %-22s %-14s | %-14s  (compare %.0f vs %.0f)" % [g + 1, a.id, b.id, r[0], r[1], r[2],
						RecapSummary.compare_value(String(r[0]), String(r[1])), RecapSummary.compare_value(String(r[0]), String(r[2]))])
	print("ALL  3rd down %s   4th down %s" % [StatTracker.conv_text(tot["third_conv"], tot["third_att"]), StatTracker.conv_text(tot["fourth_conv"], tot["fourth_att"])])
	if tot["third_att"] == 0:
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
	hub.epa_sort = "third_pct"
	hub.epa_desc = true
	hub._epa_fill()
	var c3: int = -1
	var c4: int = -1
	for i in CareerHubScreen.EPA_COLS.size():
		match String(CareerHubScreen.EPA_COLS[i][1]):
			"third_pct": c3 = i
			"fourth_pct": c4 = i
	var it: TreeItem = hub.epa_tree.get_root().get_first_child()
	var n: int = 0
	ok = ok and hub._epa_rows.size() == st.league.team_count() and c3 >= 0 and c4 >= 0
	print("hub team table, best 3rd down rate first:")
	while it != null:
		if n < 5:
			print("  %s  GP %s  3RD DOWN %s  4TH DOWN %s" % [it.get_text(0), it.get_text(2), it.get_text(c3), it.get_text(c4)])
		if it.get_text(c3) == "-":
			ok = false
		n += 1
		it = it.get_next()
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
