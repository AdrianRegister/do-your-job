extends SceneTree
## Windowed (non-headless) screenshot helper:
## godot --path . --script res://tools/shot.gd -- <output_dir>
## Saves presnap, mid-animation and recap PNGs.

var main: Control
var frames: int = 0
var out_dir: String = ""
var step: int = 0
var snaps: int = 0
var t_wait: float = 0.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _save(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])


func _process(delta: float) -> bool:
	frames += 1
	t_wait += delta
	if frames == 3:
		var a2: PackedStringArray = OS.get_cmdline_user_args()
		if a2.size() > 1:
			main.slot_opt.select(int(a2[1]))
		main.call("_start_game")
		return false
	if frames < 10:
		return false
	match step:
		0:
			_save("1_presnap")
			main.call("_on_action")   # snap
			step = 1
			t_wait = 0.0
		1:
			if t_wait > 1.6:
				_save("2_mid_%d" % snaps)
				step = 2
		2:
			if not main.busy:
				_save("3_result_%d" % snaps)
				# play a few more, then force the end
				snaps += 1
				if snaps >= 6:
					main.game.quarter = 4
					main.game.clock = 1
				main.call("_on_action")   # next play (postsnap)
				step = 3
				t_wait = 0.0
		3:
			if main.phase == "presnap":
				main.call("_on_action")
				step = 1
				t_wait = 0.0
			elif main.phase == "final":
				main.call("_on_action")
				step = 4
				t_wait = 0.0
		4:
			if t_wait > 0.5:
				_save("4_recap")
				quit(0)
				return true
	return false
