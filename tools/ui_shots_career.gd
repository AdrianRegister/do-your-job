extends SceneTree
## Windowed screenshots of the remaining career screens (season wrap-up, create, combine, draft, saved careers,
## hall of fame) in light then dark:   CAREER_SLOT=dyj_test godot --path . --script res://tools/ui_shots_career.gd -- <dir>

var main: Control
var frames: int = 0
var out_dir: String = "."
var mode: String = "light"
var wait: int = 0
var step: int = 0
var st: CareerState


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = a[0] if a.size() > 0 else "."
	mode = a[1] if a.size() > 1 else "light"
	st = CareerState.new_career(DataLoader.preset_env(), 91)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {"speed": 5}, "letter": "A", "name": "Old Hand", "number": 21, "height_in": 72, "weight_lb": 195}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSave.save(st, CareerSave.main_slot())
	# a second, further-along career for the wrap-up and the hall (kept separate from the combine state)
	UiTheme.load_pref()
	UiTheme.set_mode(mode)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/c_%s_%s.png" % [out_dir, mode, name])


func _do(i: int) -> bool:
	## returns true when the plan is finished
	match i:
		0:
			_shot("0_menu")
			main.call("_open_career_create")
		1:
			_shot("1_create")
			main.call("_close_career_create")
			main.menu_root.visible = true
			main.call("_open_slots")
		2:
			_shot("2_slots")
			main.call("_close_slots")
			main.call("_open_career_intro", st)
		3:
			_shot("3_combine")
			main.intro_screen.call("_on_run_combine")
		4:
			_shot("4_combine_done")
			main.intro_screen.call("_build_draft")
		5:
			_shot("5_draft_board")
			main.intro_screen.call("_skip_draft")
		6:
			_shot("6_draft_done")
			main.intro_screen.call("_finish_draft")
		_:
			return true
	return false


func _process(_d: float) -> bool:
	frames += 1
	wait -= 1
	if wait > 0 or frames < 5:
		return false
	if _do(step):
		CareerSave.delete_slot(CareerSave.main_slot())
		quit(0)
		return true
	step += 1
	wait = 8
	return false
