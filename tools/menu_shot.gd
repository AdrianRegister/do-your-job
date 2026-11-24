extends SceneTree
## Windowed: screenshots the start menu for each team. godot --path . --script res://tools/menu_shot.gd -- <out_dir>

var main: Control
var frames: int = 0
var out_dir: String = "."


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 8:
		root.get_texture().get_image().save_png("%s/menu_0.png" % out_dir)
		for k in main.teams:
			var r: Dictionary = (main.teams[k] as Team).ratings()
			print("%s  overall %.1f | off run %.1f pass %.1f | def run %.1f pass %.1f" % [k, r["overall"], r["off_run"], r["off_pass"], r["def_run"], r["def_pass"]])
		main.team_opt.select(1)
		main.call("_on_team_changed", 1)
	if frames == 14:
		root.get_texture().get_image().save_png("%s/menu_1.png" % out_dir)
		quit(0)
		return true
	return false
