extends SceneTree
## Sticky choices and stances in the real UI: as a safety, pick Aggressive, change one technique group, snap through plays and check that
## the stance and the pick carry to the next snaps (and that a read group does not stick).
## godot --headless --path . --script res://tools/sticky_check.gd

var main: Control
var frames: int = 0
var snaps: int = 0
var my_gid: String = ""
var my_key: String = ""
var fails: int = 0
var checks: int = 0


func _initialize() -> void:
	Engine.time_scale = 40.0
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.group_opt.select(7)   # safeties
		main.call("_refresh_slots")
		main.slot_opt.select(0)
		main.call("_start_game")
	if frames < 5 or main.busy:
		return false
	if frames > 8000:
		print("TIMEOUT")
		quit(1)
		return true
	if main.phase == "final":
		print("sticky check: %d checks, %d failed" % [checks, fails])
		quit(0 if fails == 0 else 1)
		return true
	if main.phase == "postsnap":
		main.call("_on_action")
		return false
	if main.phase != "presnap":
		return false
	if main.cur_m == null or not main.decision_box.visible:
		main.call("_on_action")
		return false
	snaps += 1
	if snaps == 1:
		main.stance = "aggressive"
		main.call("_build_decisions", main.cur_m)
		for g in main.role.presnap_groups(main.ctx, main.cur_m):
			if String(g.get("read", "")) == "" and my_gid == "":
				my_gid = String(g["id"])
				for o in g["options"]:
					if String(o["key"]) != ChoiceBook.shared().stance_pick(g, "aggressive", main.ctx):
						my_key = String(o["key"])
						break
		main.call("_on_choice", my_gid, my_key, null)
		main.picks[my_gid] = my_key
	elif snaps <= 6:
		checks += 1
		var ok: bool = main.stance == "aggressive"
		for g in main.role.presnap_groups(main.ctx, main.cur_m):
			var gid: String = String(g["id"])
			if gid == my_gid:
				ok = ok and main.picks.get(gid, "") == my_key and main._stance_key(g) == my_key
			elif String(g.get("read", "")) == "":
				ok = ok and main._stance_key(g) == ChoiceBook.shared().stance_pick(g, "aggressive", main.ctx)
			else:
				ok = ok and main._stance_key(g) == ChoiceBook.shared().stance_pick(g, "aggressive", main.ctx)   # a read group follows the stance, not a pick
		if not ok:
			fails += 1
	else:
		main.game.quarter = 4
		main.game.clock = 1
	main.call("_on_action")
	return false
