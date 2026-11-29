extends SceneTree
## "Skip to my next snap": as a safety whose team has the ball (so he is out of the snap), skip ahead and check that the game ran on
## to a snap he is in (or ended), that the plays were counted, and that skipping again from there works through a whole game.
## godot --headless --path . --script res://tools/skip_check.gd
var main: Control
var frames: int = 0
var skips: int = 0
var plays_before: int = 0
var fails: int = 0


func _initialize() -> void:
	Engine.time_scale = 40.0
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.group_opt.select(7)
		main.call("_refresh_slots")
		main.slot_opt.select(0)
		main.auto_off = true   # (no self-playing snaps: only the skip button moves the game)
		main.call("_start_game")
	if frames < 5 or main.busy:
		return false
	if frames > 4000:
		print("TIMEOUT skips=", skips)
		quit(1)
		return true
	if main.phase == "final":
		print("skip check: %d skips, %d failed, game over, plays %d" % [skips, fails, main.game.plays_run])
		quit(0 if fails == 0 else 1)
		return true
	if main.phase == "postsnap":
		main.call("_on_action")
		return false
	if main.phase != "presnap":
		return false
	if main._not_involved(main.ctx):
		plays_before = main.game.plays_run
		main.call("_skip_to_my_snap")
		skips += 1
		var advanced: bool = main.game.plays_run > plays_before
		var stopped_ok: bool = main.game.game_over or not main._not_involved(main.ctx)
		if not (advanced and stopped_ok):
			fails += 1
			print("  FAIL: advanced ", advanced, " stopped_ok ", stopped_ok)
		return false
	main.call("_on_action")   # his own snap: just play it
	return false
