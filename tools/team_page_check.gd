extends SceneTree
## The "my team" page: every player on the roster and on the practice squad, all categories, filters and search.
## godot --headless --path . --script res://tools/team_page_check.gd [-- shot_dir]
var passed: int = 0
var failed: int = 0
var st: CareerState
var screen: StatsTableScreen
var frames: int = 0
var shot_dir: String = ""


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	shot_dir = a[0] if a.size() > 0 else ""
	st = CareerState.new_career(DataLoader.preset_env(), 8)
	var req: Dictionary = {"position": "DL", "slot": "DE_L", "archetype": "speed_rusher", "points": {}, "letter": "A", "name": "Team Tester", "number": 91, "height_in": 76, "weight_lb": 270}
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
	CareerSeason.preseason_step(st)
	for w in 3:
		CareerSeason.auto_week(st)
	var ros: TeamRoster = st.rosters[st.user_player().team_id]
	for cat in StatsBoard.ROSTER_CATEGORIES:
		var rows: Array = StatsBoard.rows(st, cat, {"ids": ros.active_ids.duplicate()})
		var allowed: Array = StatsBoard.POSITIONS[cat]
		var expect: int = 0
		for id in ros.active_ids:
			if allowed.has((st.players[id] as PlayerRecord).position):
				expect += 1
		ok(rows.size() == expect, "%s: every roster player of its positions is listed (%d of %d)" % [cat, rows.size(), expect])
	var over: Array = StatsBoard.rows(st, "overview", {"ids": ros.active_ids.duplicate()})
	ok(over.size() == ros.active_ids.size(), "the overview lists the whole roster (%d)" % over.size())
	var ps: Array = StatsBoard.rows(st, "overview", {"ids": ros.practice_ids.duplicate()})
	ok(ps.size() == ros.practice_ids.size() and ps.size() > 0, "the practice squad is listed (%d)" % ps.size())
	var found: Array = StatsBoard.rows(st, "overview", {"ids": ros.active_ids + ros.practice_ids, "search": st.user_player().name.substr(0, 4)})
	ok(found.size() >= 1, "the name search works on the roster")
	var only_ol: Array = StatsBoard.rows(st, "overview", {"ids": ros.active_ids.duplicate(), "positions": ["OL"]})
	ok(only_ol.size() > 4 and only_ol.size() < over.size(), "the position filter works (%d OL)" % only_ol.size())
	screen = StatsTableScreen.new()
	screen.state = st
	screen.my_team = true
	screen.theme = UiTheme.theme()
	root.size = Vector2i(1600, 900)
	root.add_child(screen)


func _process(_d: float) -> bool:
	frames += 1
	if screen == null:
		return false
	if frames == 3:
		ok(screen.tree.get_root().get_child_count() == (st.rosters[st.user_player().team_id] as TeamRoster).active_ids.size(), "the page opens on the roster overview (%d rows)" % screen.tree.get_root().get_child_count())
		if shot_dir != "":
			root.get_texture().get_image().save_png("%s/team_roster.png" % shot_dir)
			for c in screen.find_children("*", "ScrollContainer", true, false):
				(c as ScrollContainer).scroll_vertical = 100000
	if frames == 4:
		if shot_dir != "":
			root.get_texture().get_image().save_png("%s/team_bottom.png" % shot_dir)
		screen.squad = "practice"
		screen.call("_refresh")
	if frames == 5:
		ok(screen.tree.get_root().get_child_count() == (st.rosters[st.user_player().team_id] as TeamRoster).practice_ids.size(), "the practice squad tab lists the practice squad (%d rows)" % screen.tree.get_root().get_child_count())
		screen.call("_pick_category", "defense")
	if frames == 7:
		ok(screen.tree.get_root().get_child_count() > 3, "a stats category lists the squad (%d rows)" % screen.tree.get_root().get_child_count())
		if shot_dir != "":
			root.get_texture().get_image().save_png("%s/team_defense.png" % shot_dir)
		print("passed %d, failed %d" % [passed, failed])
		quit(1 if failed > 0 else 0)
		return true
	return false
