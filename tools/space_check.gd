extends SceneTree
## Sends real spacebar key events to the game screen: presnap -> snap, postsnap -> next play, and not on the menu.
var main: Control
var frames: int = 0
var step: int = 0
func _key() -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.pressed = true
	return e
func _initialize() -> void:
	Engine.time_scale = 40.0
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)
func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main._input(_key())
		print("SPACE on menu: phase ", main.phase, " (stays menu)")
		main.call("_start_game")
	if frames > 4000:
		print("TIMEOUT step ", step, " phase ", main.phase)
		quit(1)
		return true
	if frames < 5 or main.busy:
		return false
	if step == 0 and main.phase == "presnap":
		main._input(_key())
		step = 1
		print("space at presnap -> busy ", main.busy, " phase ", main.phase)
	elif step == 1 and main.phase == "postsnap":
		var before: int = main.game.plays_run
		main._input(_key())
		print("space at postsnap -> phase ", main.phase, " plays_run ", before)
		step = 2
	elif step == 2 and main.phase == "presnap":
		print("OK: back at presnap for the next play")
		quit(0)
		return true
	return false
