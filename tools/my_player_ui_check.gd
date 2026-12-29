extends SceneTree
## Screenshots the hub (the action card alone, full width) and the user's player page after a few simulated weeks: the top of the
## page and scrolled to the bottom. SHOT_HUB / SHOT_PAGE / SHOT_PAGE2 = png paths.
## CAREER_SLOT=zz_myui PRESET=full godot --path . --resolution 1600x1000 --script res://tools/my_player_ui_check.gd
func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 5)
	var pos: String = OS.get_environment("MY_POS") if OS.get_environment("MY_POS") != "" else "LB"       # MY_POS / MY_SLOT: another position (e.g. CB / CB3)
	var req: Dictionary = {"position": pos, "slot": OS.get_environment("MY_SLOT") if OS.get_environment("MY_SLOT") != "" else "LB_M", "archetype": String(PlayerFactory.archetype_list(pos)[0]["id"]), "points": {}, "letter": "B", "name": "Test Prospect", "number": 13, "height_in": 74, "weight_lb": 230}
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
	var guard: int = 0
	while not st.calendar.is_phase("regular_season") and guard < 200:
		st.calendar.advance()
		guard += 1
	var done: int = 0
	while st.calendar.is_phase("regular_season") and done < 5:
		if st.calendar.week() > 0:
			CareerSeason.sim_league_week(st, st.calendar.week(), true)
			done += 1
		st.calendar.advance()
	state = st
	hub = CareerHubScreen.new()
	hub.state = st
	root.add_child(hub)


var state: CareerState
var hub: CareerHubScreen
var page: PlayerPageScreen
var frames: int = 0


func _texts(n: Node, out: Array) -> void:
	if n is Label:
		out.append((n as Label).text)
	for c in n.get_children():
		_texts(c, out)


func _scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var s: ScrollContainer = _scroll(c)
		if s != null:
			return s
	return null


func _process(_d: float) -> bool:
	frames += 1
	if frames == 6:
		root.get_texture().get_image().save_png(OS.get_environment("SHOT_HUB"))
		hub.visible = false
		page = PlayerPageScreen.new()
		page.state = state
		page.player_id = state.user_player_id
		page.back_text = "Back to the hub"
		root.add_child(page)
		return false
	if frames == 12:
		root.get_texture().get_image().save_png(OS.get_environment("SHOT_PAGE"))
		var sc: ScrollContainer = _scroll(page)
		sc.scroll_vertical = 100000
		return false
	if frames < 18:
		return false
	if OS.get_environment("SHOT_PAGE2") != "":
		root.get_texture().get_image().save_png(OS.get_environment("SHOT_PAGE2"))
	var t: Array = []
	_texts(page, t)
	var joined: String = "\n".join(t)
	var ok: bool = joined.contains("COACH SUMMARY") and joined.contains("Coaches' evaluation") and joined.contains("ON THE ROSTER") and joined.contains("RATINGS")
	print("page sections present: ", ok)
	# other players' pages build too: one per position, plus anyone without a team
	var seen: Dictionary = {}
	var built: int = 0
	for pid in state.players:
		var p: PlayerRecord = state.players[pid]
		var key: String = p.position + ("_noteam" if p.team_id == "" else "")
		if seen.has(key):
			continue
		seen[key] = true
		var pg := PlayerPageScreen.new()
		pg.state = state
		pg.player_id = pid
		root.add_child(pg)
		pg.queue_free()
		built += 1
	print("other pages built: ", built, " ", seen.keys())
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
