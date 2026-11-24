extends SceneTree
## Plays as a lineman until a snap with motion (and one with a shift) comes up and prints the pre-snap scheme text.
## godot --headless --path . --script res://tools/motion_text_check.gd

var main: Control
var frames: int = 0
var got_motion: bool = false
var got_shift: bool = false


func _initialize() -> void:
	Engine.time_scale = 40.0
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.slot_opt.select(1)
		main.call("_start_game")
		return false
	if frames < 6 or main.busy:
		return false
	if frames > 4000:
		quit(1)
		return true
	if main.phase == "presnap" and main.ctx.kind == "scrimmage":
		var txt: String = String(main.call("_scheme_line"))
		if not main.ctx.motion.is_empty() and not got_motion:
			got_motion = true
			print("MOTION: ", txt.replace("\n", " | "))
		if main.ctx.shifted_from != "" and not got_shift:
			got_shift = true
			print("SHIFT: ", txt.replace("\n", " | "))
		if got_motion and got_shift:
			quit(0)
			return true
	if main.phase == "presnap" or main.phase == "postsnap":
		main.call("_on_action")
	elif main.phase == "final":
		quit(0)
		return true
	return false
