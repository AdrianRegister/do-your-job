extends SceneTree
## Drives the real UI headlessly: godot --headless --path . --script res://tools/ui_smoke.gd
## Starts a game, snaps through plays (animations run at 40x), forces the end, opens the recap.

var main: Control
var frames: int = 0
var plays_done: int = 0
var forced_end: bool = false
var recap_shown: bool = false
var decisions: int = 0


func _initialize() -> void:
	Engine.time_scale = 40.0
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		var args: PackedStringArray = OS.get_cmdline_user_args()
		if args.size() > 1:
			main.group_opt.select(int(args[1]))   # position group: 0=OL 1=TE ...
			main.call("_refresh_slots")
		if args.size() > 0:
			main.slot_opt.select(int(args[0]))   # slot within the group (OL: 0=LT 1=LG 2=C 3=RG 4=RT)
		main.call("_start_game")
	if frames < 5:
		return false
	if frames > 6000:
		print("TIMEOUT phase=", main.phase, " plays=", plays_done)
		quit(1)
		return true
	if recap_shown:
		print("RECAP OK after %d plays, %d frames, %d snaps with choices; role grade %.0f" % [plays_done, frames, decisions, main.role.grade()])
		quit(0)
		return true
	if main.busy:
		return false
	match main.phase:
		"presnap", "postsnap":
			if main.phase == "postsnap":
				plays_done += 1
			if plays_done >= 12 and not forced_end:
				forced_end = true
				main.game.quarter = 4
				main.game.clock = 1
			if main.phase == "presnap" and main.cur_m == null and main.ctx.kind != "scrimmage" and main.role.involved(main.ctx) and main.decision_box.visible:
				# a human kicker or punter: pick at random from the kick menu
				for kgrp in main.role.choice_groups(main.ctx, null):
					var kopts: Array = kgrp["options"]
					main.call("_on_kick_choice", String(kgrp["id"]), String(kopts[randi() % kopts.size()]["key"]))
				decisions += 1
			if main.phase == "presnap" and main.cur_m != null and main.decision_box.visible:
				# exercise the new choices: a random technique and (for a center) a random protection call
				for grp in main.role.choice_groups(main.ctx, main.cur_m):
					var opts: Array = grp["options"]
					main.call("_on_choice", String(grp["id"]), String(opts[randi() % opts.size()]["key"]), null)
				decisions += 1
			main.call("_on_action")
		"final":
			main.call("_on_action")
			recap_shown = true
	return false
