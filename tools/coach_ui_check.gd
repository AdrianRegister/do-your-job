extends SceneTree
## Coaching carousel Phase 7, the screens: the hub's "Coaches and front offices" page (every team's staff, the pool, the news), the
## week page's headlines, and the team page's coaching staff card. A head coach is fired mid-season to fill the pool and the news.
##   CAREER_SLOT=zz_coachui PRESET=full godot --headless --path . --script res://tools/coach_ui_check.gd [-- <screenshot dir>]
## (Screenshots need a window: run without --headless.)

var st: CareerState
var hub: CareerHubScreen
var screen: StatsTableScreen
var frames: int = 0
var passed: int = 0
var failed: int = 0
var shot_dir: String = ""


func ok(c: bool, what: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


func _texts(n: Node) -> String:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


func _shot(name: String) -> void:
	if shot_dir != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [shot_dir, name])


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	shot_dir = a[0] if a.size() > 0 else ""
	st = CareerState.new_career(DataLoader.preset_env(), 5)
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
	# a head coach fired during the season (not the user's team): an interim, acting coordinators, the fired man in the pool, news
	var other: String = ""
	for tid in st.rosters:
		if String(tid) != rec.team_id:
			other = String(tid)
			break
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var line: String = CoachCarousel.fire_mid_season(st, other, st.calendar.year(), 6, rng, "1-5")
	st.log_event("coaching", line)
	print(line)
	root.size = Vector2i(1700, 1000)
	hub = CareerHubScreen.new()
	hub.state = st
	hub.theme = UiTheme.theme()
	root.add_child(hub)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		var t: String = _texts(hub.action_box)
		ok(t.contains("AROUND THE LEAGUE") and t.contains("during the season"), "the week page shows the headline")
		hub._show_overlay("coaches")
	if frames == 5:
		var t2: String = _texts(hub.action_box)
		ok(t2.contains("COACHES AND FRONT OFFICES"), "the page opens")
		var trees: Array = hub.action_box.find_children("*", "Tree", true, false)
		ok(trees.size() == 2, "a league table and a pool table (%d trees)" % trees.size())
		if trees.size() >= 2:
			var lt: Tree = trees[0]
			ok(lt.get_root().get_child_count() == st.rosters.size(), "a row per team (%d)" % lt.get_root().get_child_count())
			var pt: Tree = trees[1]
			ok(pt.get_root().get_child_count() == st.coach_pool.size() and st.coach_pool.size() >= 1, "the pool lists its %d coaches (%d rows)" % [st.coach_pool.size(), pt.get_root().get_child_count()])
			var first: TreeItem = lt.get_root().get_first_child()
			print("first row: ", ", ".join(range(lt.columns).map(func(i): return first.get_text(i))))
			print("pool row: ", ", ".join(range(pt.columns).map(func(i): return pt.get_root().get_first_child().get_text(i))))
		ok(t2.contains("fire head coach"), "the news lists the firing")
		_shot("coaches_page")
		screen = StatsTableScreen.new()
		screen.state = st
		screen.my_team = true
		screen.theme = UiTheme.theme()
		hub.visible = false
		root.add_child(screen)
	if frames == 8:
		var t3: String = _texts(screen)
		ok(t3.contains("COACHING STAFF"), "the team page has the staff card")
		ok(t3.contains("Head coach") and t3.contains("Special teams coordinator"), "every job is listed")
		ok(t3.contains("of the owner's"), "the staff pay against the budget")
		for l in screen.find_children("*", "Label", true, false):
			if (l as Label).text.begins_with("Staff pay"):
				print((l as Label).text)
		_shot("team_staff")
		for c in screen.find_children("*", "ScrollContainer", true, false):
			(c as ScrollContainer).scroll_vertical = 600
	if frames == 9:
		_shot("team_staff_scrolled")
		print("passed %d, failed %d" % [passed, failed])
		CareerSave.delete_slot(CareerSave.active_slot)
		quit(1 if failed > 0 else 0)
		return true
	return false
