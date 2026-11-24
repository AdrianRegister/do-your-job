extends SceneTree
## Windowed: plays as the tight end until a passing snap comes up, then screenshots the pre-snap screen.
## godot --path . --script res://tools/te_shot.gd -- <out_dir>

var main: Control
var frames: int = 0
var out_dir: String = "."
var shot: bool = false
var hid: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)
	Engine.time_scale = 30.0


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.group_opt.select(1)
		main.call("_refresh_slots")
		main.slot_opt.select(0)   # tight end
		main.call("_start_game")
		return false
	if frames < 8 or main.busy:
		return false
	if main.phase == "presnap":
		if main.ctx.kind == "scrimmage" and String(main.ctx.off_call["type"]) == "pass" and main.decision_box.visible and main.role.read_ids(main.ctx).size() > 0:
			if not shot:
				Engine.time_scale = 1.0
				shot = true
				main.call("_on_choice", "te_route", "separate", null)
				return false
			if not hid:
				hid = true
				main.call("_hide_popup")
				return false
			root.get_texture().get_image().save_png("%s/te_main_ui.png" % out_dir)
			quit(0)
			return true
		main.call("_on_action")
	elif main.phase == "postsnap":
		main.call("_on_action")
	return false
