extends SceneTree
## Plays a whole quick game through the real screen (the animations run, fast): the opening kickoff, kicks after scores, punts, field goals.
## Fails on any script error; prints how many kick animations ran.
## godot --headless --path . --script res://tools/kick_ui_check.gd

var main: Control
var frames: int = 0
var kick_anims: int = 0
var last_phase: String = ""
var snaps: int = 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)
	Engine.time_scale = 40.0


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.call("_start_game")
		return false
	if frames < 6:
		return false
	var phase: String = String(main.get("phase"))
	if phase == "kick_anim" and last_phase != "kick_anim":
		kick_anims += 1
	last_phase = phase
	if phase == "final" or frames > 40000:
		print("snaps ", snaps, " kick animations ", kick_anims, " frames ", frames, " score ", main.game.scoreboard_text())
		quit()
		return true
	if bool(main.get("busy")):
		return false
	if phase == "presnap":
		snaps += 1
		main.call("_snap")
	elif phase == "postsnap":
		main.call("_next_call")
	return false
