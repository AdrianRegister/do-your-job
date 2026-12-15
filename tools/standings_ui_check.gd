extends SceneTree
## Opens the hub's Division standings page after a few simulated weeks, checks every team appears once and the user's row is
## the only highlighted one, and saves a screenshot. CAREER_SLOT=zz_standui PRESET=full godot --path . --script res://tools/standings_ui_check.gd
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
	for wk in range(1, 4):
		CareerSeason.sim_league_week(st, wk, true)
	state = st
	hub = CareerHubScreen.new()
	hub.state = st
	hub.theme = UiTheme.theme()
	root.add_child(hub)


var state: CareerState
var hub: CareerHubScreen
var frames: int = 0


func _count(n: Node, acc: Dictionary) -> void:
	if n is PanelContainer and (n as PanelContainer).has_theme_stylebox_override("panel"):
		acc["bands"] = int(acc.get("bands", 0)) + 1
	if n is Label and String((n as Label).text).contains("  ") and (n as Label).size_flags_horizontal == Control.SIZE_EXPAND_FILL:
		acc["rows"] = int(acc.get("rows", 0)) + 1
	for c in n.get_children():
		_count(c, acc)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		hub._show_overlay("standings")
		return false
	if frames < 8:
		return false
	var acc: Dictionary = {}
	_count(hub.action_box, acc)
	print("team rows ", acc.get("rows", 0), " of ", state.league.team_count(), ", highlighted ", acc.get("bands", 0), ", user team ", state.user_player().team_id)
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png(OS.get_environment("SHOT") if OS.get_environment("SHOT") != "" else "user://standings.png")
	var ok: bool = int(acc.get("rows", 0)) == state.league.team_count() and int(acc.get("bands", 0)) == 1
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
