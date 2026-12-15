extends SceneTree
## Windowed screenshots of the career screens in the light and the dark theme (needs a display, not headless):
##   godot --path . --script res://tools/ui_shots.gd -- <output_dir>
## Uses the career test slot (set CAREER_SLOT) and deletes it at the end.

var main: Control
var frames: int = 0
var out_dir: String = "."
var stage: int = 0
var wait: int = 0
var mode: String = "light"
var plan: Array = []
var step: int = 0


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = a[0] if a.size() > 0 else "."
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 91)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {"speed": 5}, "letter": "A", "name": "Old Hand", "number": 21, "height_in": 72, "weight_lb": 195}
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
	var guard: int = 0
	while guard < 900 and not (st.history.size() >= 3 and st.calendar.is_phase("regular_season") and st.calendar.week() >= 5):
		CareerWorld.step(st)
		guard += 1
	print("simulated %d steps, %d seasons, user games %s" % [guard, st.history.size(), str(st.user_player().career_stats.keys())])
	CareerSave.save(st, CareerSave.main_slot())
	UiTheme.load_pref()
	UiTheme.set_mode("light")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, mode, name])


func _process(_d: float) -> bool:
	frames += 1
	wait -= 1
	if wait > 0 or frames < 5:
		return false
	match stage:
		0:
			_shot("1_menu")
			main.call("_on_continue_career")
			stage = 1
			wait = 8
		1:
			_shot("2_hub")
			main.hub_screen.call("_show_overlay", "trades")
			stage = 2
			wait = 4
		2:
			_shot("3_hub_deals")
			main.hub_screen.open_my_player.emit()
			stage = 3
			wait = 8
		3:
			_shot("4_player")
			main.call("_close_my_player")
			stage = 4
			wait = 4
		4:
			main.hub_screen.open_team.emit()
			stage = 5
			wait = 8
		5:
			_shot("5_team")
			main.hub_screen.open_hall.emit()
			stage = 6
			wait = 8
		6:
			_shot("6_hall")
			main.call("_close_hall")
			main.call("_open_wrapup", 0)
			stage = 20
			wait = 8
		20:
			_shot("6b_wrapup")
			var wt: TabContainer = main.wrapup_screen.find_child("*", true, false) as TabContainer
			for tc in main.wrapup_screen.find_children("*", "TabContainer", true, false):
				(tc as TabContainer).current_tab = mini(2, (tc as TabContainer).get_tab_count() - 1)
			stage = 21
			wait = 6
		21:
			_shot("6c_wrapup_tab")
			main.call("_close_wrapup")
			stage = 7
			wait = 4
		7:
			main.hub_screen.open_stats.emit()
			stage = 8
			wait = 8
		8:
			_shot("7_stats")
			main.call("_close_stats")
			stage = 9
			wait = 4
		9:
			var hs: CareerState = main.hub_screen.state
			CareerRetire.end_career(hs)
			main.call("_open_career_over", hs)
			stage = 10
			wait = 8
		10:
			_shot("8_career_over")
			main.over_screen.tabs.current_tab = 1
			stage = 11
			wait = 6
		11:
			_shot("9_career_progress")
			main.over_screen.tabs.current_tab = 2
			stage = 12
			wait = 4
		12:
			_shot("10_career_seasons")
			if mode == "light":
				UiTheme.set_mode("dark")
				mode = "dark"
				stage = 0
				main.call("_close_career_over")
				wait = 6
				return false
			CareerSave.delete_slot(CareerSave.main_slot())
			quit(0)
			return true
	return false
