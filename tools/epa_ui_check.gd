extends SceneTree
## Opens the hub's Team EPA overlay after a few simulated weeks and checks that it fills. CAREER_SLOT=zz_epaui PRESET=full godot --headless --path . --script res://tools/epa_ui_check.gd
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
	hub._show_overlay("epa")
	var rows0: int = hub._epa_rows.size()
	print("before games: rows ", rows0, " note: ", hub.epa_note.text)
	for wk in range(1, 4):
		CareerSeason.sim_league_week(st, wk, true)
	hub._show_overlay("epa")
	print("after 3 weeks: rows ", hub._epa_rows.size(), " tree items ", hub.epa_tree.get_root().get_child_count(), " note: ", hub.epa_note.text)
	hub.epa_sort = "def_all"
	hub.epa_desc = false
	hub._epa_fill()
	var first: TreeItem = hub.epa_tree.get_root().get_first_child()
	print("best defense first: ", first.get_text(0), " ", first.get_text(6))
	var pen_cols: Array = []      # the penalty columns (a game): the league's totals behind them, and the top row's text
	var pen_sum := {"pen_g": 0.0, "dpi_g": 0.0, "opi_g": 0.0}
	for r in hub._epa_rows:
		for pk in pen_sum:
			pen_sum[pk] += float(r.get(pk, -1.0))
	for ci in CareerHubScreen.EPA_COLS.size():
		if CareerHubScreen.EPA_PEN.has(String(CareerHubScreen.EPA_COLS[ci][1])):
			pen_cols.append("%s=%s" % [CareerHubScreen.EPA_COLS[ci][0], first.get_text(ci)])
	print("penalty columns (top row): ", ", ".join(pen_cols), " | league a team a game: flags %.2f, DPI %.2f, OPI %.2f" % [pen_sum["pen_g"] / 32.0, pen_sum["dpi_g"] / 32.0, pen_sum["opi_g"] / 32.0])
	hub._show_overlay("roster")
	print("roster overlay rows ", hub._rx_rows.size(), " tree items ", hub.rx_tree.get_root().get_child_count(), " note: ", hub.rx_note.text)
	var r0: Dictionary = hub._rx_rows[0]
	print("top over-achiever: ", r0["id"], " expected %+.3f actual %+.3f over %+.3f, wins vs Pythagorean %+.1f" % [r0["exp_net"], r0["act_net"], r0["over"], r0["luck"]])
	var ok: bool = hub._rx_rows.size() == st.league.team_count() and hub._epa_rows.size() == st.league.team_count() and hub.epa_tree.get_root().get_child_count() == st.league.team_count()
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
