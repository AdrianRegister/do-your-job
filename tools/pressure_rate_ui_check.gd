extends SceneTree
## OL pressure rate, season version: after 3 simulated weeks, the hub's team table (OL REPS/PRESS, OL PRESS%) and the stats board's
## blocking columns (REPS/PRESS, PRESS%, OL only, 40+ snaps). CAREER_SLOT=zz_ppui PRESET=full godot --headless --path . --script res://tools/pressure_rate_ui_check.gd
func _initialize() -> void:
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
	hub.epa_sort = "ol_pp_pct"
	hub.epa_desc = false
	hub._epa_fill()
	var it: TreeItem = hub.epa_tree.get_root().get_first_child()
	var n: int = 0
	var ok: bool = hub._epa_rows.size() == st.league.team_count()
	print("hub team table, best OL pressure rate first:")
	while it != null:
		if n < 5:
			print("  %s  GP %s  OL REPS/PRESS %s  OL PRESS%% %s" % [it.get_text(0), it.get_text(2), it.get_text(12), it.get_text(13)])
		if it.get_text(13) == "-":
			ok = false
		n += 1
		it = it.get_next()
	var cols: Array = StatsBoard.columns("blocking")
	var ip: int = -1
	for i in cols.size():
		if String(cols[i][2]) == "pp_pct":
			ip = i
	var rows: Array = StatsBoard.rows(st, "blocking", {}, ip, false)
	print("stats board blocking, sorted by PRESS% ascending:")
	var shown: int = 0
	var non_ol_val: int = 0
	for r in rows:
		if String(r["pos"]) != "OL" and float(r["vals"][ip]) >= 0.0:
			non_ol_val += 1
		if shown < 5:
			shown += 1
			print("  %s %s %s  REPS/PRESS %s  PRESS%% %s" % [r["name"], r["team"], r["pos"], StatsBoard.format_value(float(r["vals"][ip - 1]), 1), StatsBoard.format_value(float(r["vals"][ip]), 1)])
	ok = ok and non_ol_val == 0 and ip >= 0
	print("non-OL rows with a value: ", non_ol_val)
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
