extends SceneTree
## Typical bodies per position / slot / archetype, the form following the selection, and the random college button.
##   CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/body_college_check.gd
var passed: int = 0
var failed: int = 0
var main: Control
var frames: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var cl: Array = PlayerFactory.colleges()
	ok(cl.size() == 50 and cl.has("Alabama") and cl.has("Ohio State") and cl.has("Notre Dame"), "fifty colleges (%d)" % cl.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen: Dictionary = {}
	for i in 300:
		seen[PlayerFactory.random_college(rng)] = true
	ok(seen.size() >= 45, "the random college reaches most of the list (%d of 50)" % seen.size())
	ok(PlayerFactory.college_for("Some Name") == PlayerFactory.college_for("Some Name") and cl.has(PlayerFactory.college_for("Another Name")), "a prospect's college is fixed by his name and is on the list")
	# bodies
	for pos in PlayerFactory.playable_positions():
		var rows: Array = []
		for slot in PlayerFactory.slots_for(String(pos)):
			for a in PlayerFactory.archetype_list(String(pos)):
				var b: Dictionary = PlayerFactory.typical_body(String(pos), String(slot), String(a["id"]))
				rows.append("%s/%s %d'%d\" %dlb" % [slot, a["id"], int(b["height_in"]) / 12, int(b["height_in"]) % 12, int(b["weight_lb"])])
				ok(int(b["height_in"]) >= 64 and int(b["height_in"]) <= 84 and int(b["weight_lb"]) >= 160 and int(b["weight_lb"]) <= 380, "%s %s %s is inside the form's limits" % [pos, slot, a["id"]])
		print("  ", pos, ": ", "; ".join(rows.slice(0, 8)))
	var ol_t: Dictionary = PlayerFactory.typical_body("OL", "LT", "pass_protector")
	var ol_c: Dictionary = PlayerFactory.typical_body("OL", "C", "run_mauler")
	var wr: Dictionary = PlayerFactory.typical_body("WR", "WR1", "deep_threat")
	var cb: Dictionary = PlayerFactory.typical_body("CB", "CB_L", "man_shutdown")
	ok(int(ol_t["weight_lb"]) > int(wr["weight_lb"]) + 90 and int(ol_t["height_in"]) > int(cb["height_in"]) + 4, "a tackle is far bigger than a receiver or corner")
	ok(int(ol_t["height_in"]) > int(ol_c["height_in"]), "a tackle is taller than a center")
	var rb_p: Dictionary = PlayerFactory.typical_body("RB", "RB", "power_back")
	var rb_e: Dictionary = PlayerFactory.typical_body("RB", "RB", "elusive_back")
	ok(int(rb_p["weight_lb"]) > int(rb_e["weight_lb"]) + 12, "a power back is heavier than an elusive back")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.call("_open_career_create")
	if frames == 6:
		var s: CareerCreateScreen = main.career_screen
		ok(int(s.height_spin.value) >= 77 and int(s.weight_spin.value) > 300, "the first position (OL, left tackle, pass protector) starts as a big tackle (%d in, %d lb)" % [int(s.height_spin.value), int(s.weight_spin.value)])
		s.pos_opt.select(6)
		s.call("_on_position_changed", 6)
		ok(int(s.height_spin.value) <= 72 and int(s.weight_spin.value) < 215, "choosing cornerback shrinks him (%d in, %d lb)" % [int(s.height_spin.value), int(s.weight_spin.value)])
		var before_w: int = int(s.weight_spin.value)
		s.arch_opt.select(2)
		s.call("_on_arch_changed", 2)
		ok(int(s.weight_spin.value) > before_w, "a physical press corner is heavier than a shutdown corner (%d lb vs %d)" % [int(s.weight_spin.value), before_w])
		s.pos_opt.select(0)
		s.call("_on_position_changed", 0)
		var tackle_h: int = int(s.height_spin.value)
		var center_idx: int = s._slots.find("C")
		s.slot_opt.select(center_idx)
		s.slot_opt.item_selected.emit(center_idx)
		ok(int(s.height_spin.value) < tackle_h, "picking the center slot makes him shorter than a tackle (%d in vs %d)" % [int(s.height_spin.value), tackle_h])
		s.height_spin.value = 70
		s.call("_refresh")
		ok(int(s.height_spin.value) == 70, "he can still change the height by hand")
		s.call("_on_random_college")
		ok(PlayerFactory.colleges().has(s.college_edit.text), "the random college button fills in one of the fifty (%s)" % s.college_edit.text)
		print("passed %d, failed %d" % [passed, failed])
		quit(0 if failed == 0 else 1)
		return true
	return false
