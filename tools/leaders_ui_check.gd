extends SceneTree
## Opens the hub's League leaders page after a few simulated weeks: every category lists at most ten players (plus the user's
## own rank when he is further down), and a click on a player opens his page over the hub; its back button closes it.
## Screenshots to SHOT (the page) and SHOT2 (a player's page opened from it).
## CAREER_SLOT=zz_leadui PRESET=full godot --path . --resolution 1600x1000 --script res://tools/leaders_ui_check.gd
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
	for wk in range(1, 6):
		CareerSeason.sim_league_week(st, wk, true)
	state = st
	hub = CareerHubScreen.new()
	hub.state = st
	hub.theme = UiTheme.theme()
	root.add_child(hub)


var state: CareerState
var hub: CareerHubScreen
var frames: int = 0
var fails: int = 0


func ok(c: bool, what: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", what)


func _panel() -> LeadersPanel:
	for c in hub.action_box.get_children():
		if c is LeadersPanel:
			return c
	return null


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		hub._show_overlay("leaders")
		return false
	if frames == 8:
		var lp: LeadersPanel = _panel()
		ok(lp != null, "the leaders page is shown")
		if lp == null:
			return _end()
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
		# every category card: its rows are buttons; at most ten (eleven with the user's own rank)
		var cats: int = 0
		var first: Button = null
		for card in lp.find_children("*", "PanelContainer", true, false):
			if (card as PanelContainer).theme_type_variation != &"CardSoft":
				continue
			cats += 1
			var rows: Array = (card as Node).find_children("*", "Button", true, false)
			ok(rows.size() <= 11, "a category lists at most ten players and the user (%d)" % rows.size())
			ok(rows.size() >= 1, "a category has players after five weeks")
			if first == null and not rows.is_empty():
				first = rows[0]
		ok(cats == 12, "twelve categories (%d)" % cats)
		print("categories ", cats)
		first.pressed.emit()
		return false
	if frames == 14:
		ok(hub.other_page != null, "a click opens the player's page")
		if OS.get_environment("SHOT2") != "":
			root.get_texture().get_image().save_png(OS.get_environment("SHOT2"))
		if hub.other_page != null:
			ok(hub.other_page.back_text == "Back to league leaders", "its back button goes back to the leaders")
			hub.other_page.closed.emit()
		return false
	if frames == 17:
		ok(hub.other_page == null, "the back button closes the page")
		return _end()
	return false


func _end() -> bool:
	print("OK" if fails == 0 else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if fails == 0 else 1)
	return true
