extends SceneTree
## Windowed: plays as the center until a passing snap comes up, then screenshots the pre-snap screen.
## godot --path . --script res://tools/pass_shot.gd -- <out_dir>

var main: Control
var frames: int = 0
var out_dir: String = "."
var shot: bool = false
var want_pers: String = "12"
var want_pkg: String = ""
var want_form: String = ""
var want_call: String = ""
var want_front: String = ""
var want_motion: bool = false
var shot_popup: bool = true


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	want_pers = args[1] if args.size() > 1 else "12"
	want_pkg = args[2] if args.size() > 2 else ""
	want_form = args[3] if args.size() > 3 else ""
	want_call = args[4] if args.size() > 4 else ""
	want_front = args[5] if args.size() > 5 else ""
	want_motion = args.size() > 6 and args[6] == "motion"
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)
	Engine.time_scale = 30.0


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.slot_opt.select(1)
		main.call("_start_game")
		return false
	if frames < 8 or main.busy:
		return false
	if main.phase == "presnap":
		if main.ctx.kind == "scrimmage" and main.ctx.personnel == want_pers and (want_pkg == "" or main.ctx.package == want_pkg) and (want_form == "" or main.ctx.formation == want_form) and (want_call == "" or String(main.ctx.def_call["id"]) == want_call) and (want_front == "" or main.ctx.front == want_front) and (not want_motion or not main.ctx.motion.is_empty()) and not shot:
			shot = true
			Engine.time_scale = 1.0
			return false
		if shot:
			if shot_popup:
				shot_popup = false
				return false   # let the card settle, then save it before hiding it
			if frames % 4 == 1 and not FileAccess.file_exists("%s/popup.png" % out_dir):
				root.get_texture().get_image().save_png("%s/popup.png" % out_dir)
				return false
			main.call("_hide_popup")
			if frames % 4 != 0:
				return false
			root.get_texture().get_image().save_png("%s/formation_%s_%s_%s_%s.png" % [out_dir, want_pers, want_form, want_call, want_front])
			quit(0)
			return true
		main.call("_on_action")
	elif main.phase == "postsnap":
		main.call("_on_action")
	return false
