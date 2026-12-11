extends SceneTree
## Windowed screenshots of a quick game (play screen, choice popup, recap tabs) in light then dark:
##   godot --path . --script res://tools/ui_shots_game.gd -- <output_dir>

var main: Control
var frames: int = 0
var out_dir: String = "."
var plays: int = 0
var forced: bool = false
var mode: String = "light"
var wait: int = 0
var shot_play: bool = false
var recap_stage: int = -1


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = a[0] if a.size() > 0 else "."
	UiTheme.load_pref()
	UiTheme.set_mode("light")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/g_%s_%s.png" % [out_dir, mode, name])


func _process(_d: float) -> bool:
	frames += 1
	wait -= 1
	if wait > 0 or frames < 5:
		return false
	if frames > 9000:
		quit(1)
		return true
	if recap_stage >= 0:
		return _recap_flow()
	if frames == 5:
		_shot("0_menu")
		main.call("_start_game")
		Engine.time_scale = 1.0
		wait = 30
		return false
	if main.busy:
		return false
	match main.phase:
		"presnap", "postsnap":
			if main.phase == "postsnap":
				plays += 1
			if plays == 2 and main.phase == "presnap" and not shot_play:
				shot_play = true
				_shot("1_presnap")
				wait = 3
				return false
			if plays >= 4 and not forced:
				forced = true
				main.game.quarter = 4
				main.game.clock = 1
				Engine.time_scale = 40.0
			if main.phase == "presnap" and main.cur_m != null and main.decision_box.visible:
				for grp in main.role.choice_groups(main.ctx, main.cur_m):
					var opts: Array = grp["options"]
					main.call("_on_choice", String(grp["id"]), String(opts[0]["key"]), null)
			main.call("_on_action")
		"final":
			Engine.time_scale = 1.0
			main.call("_on_action")
			recap_stage = 0
			wait = 20
	return false


func _recap_flow() -> bool:
	var tabs: TabContainer = _find_tabs(main.recap_root)
	match recap_stage:
		0:
			_shot("2_recap")
			recap_stage = 1
			if tabs != null and tabs.get_tab_count() > 1:
				tabs.current_tab = 1
			wait = 6
		1:
			_shot("3_recap_tab2")
			recap_stage = 2
			if tabs != null and tabs.get_tab_count() > 2:
				tabs.current_tab = 2
			wait = 6
		2:
			_shot("4_recap_tab3")
			if mode == "light":
				UiTheme.set_mode("dark")
				mode = "dark"
				recap_stage = 0
				if tabs != null:
					tabs.current_tab = 0
				wait = 8
			else:
				quit(0)
				return true
	return false


func _find_tabs(n: Node) -> TabContainer:
	if n == null:
		return null
	if n is TabContainer:
		return n
	for c in n.get_children():
		var t: TabContainer = _find_tabs(c)
		if t != null:
			return t
	return null
