extends SceneTree
## Multiple career slots: a new career gets its own slot and never overwrites a saved one; the slots screen lists, loads and deletes them.
## Creates two throw-away careers (the first free slot names) and deletes them again; existing saves are only read.
##   godot --headless --path . --script res://tools/slots_check.gd
var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _hash_of(slot: String) -> String:
	var p: String = CareerSave.path_for(slot)
	return FileAccess.get_file_as_string(p).sha256_text() if FileAccess.file_exists(p) else "none"


func _make(seed_v: int, name: String) -> CareerState:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed_v)
	var req: Dictionary = {"position": "S", "slot": "S_F", "archetype": PlayerFactory.archetype_list("S")[0]["id"], "points": {}, "letter": "B", "name": name, "number": 12,
			"college": "Test State", "height_in": 72, "weight_lb": 205}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	return st


func _initialize() -> void:
	if OS.get_environment("CAREER_SLOT") != "":
		print("Unset CAREER_SLOT for this check (it tests the real slot naming).")
		quit(2)
		return
	var before: Array = CareerSave.list_slots()
	var names_before: Array = before.map(func(m): return String(m["slot"]))
	var hashes: Dictionary = {}
	for n in names_before:
		hashes[n] = _hash_of(String(n))
	var made: Array = []
	for i in 2:
		var slot: String = CareerSave.begin_new_slot()
		ok(not names_before.has(slot) and not made.has(slot), "a new career gets a slot name nobody uses (%s)" % slot)
		var r: Dictionary = CareerSave.save(_make(900 + i, "Slot Tester %d" % (i + 1)), slot)
		ok(bool(r["ok"]), "the new career saves into %s" % slot)
		made.append(slot)
	ok(CareerSave.list_slots().size() == before.size() + 2, "two more slots are listed")
	ok(CareerSave.main_slot() == made[1], "the newest career is the active one")
	ok(CareerSave.latest_slot() == made[1], "Continue would load the newest career")
	var untouched: bool = true
	for n2 in names_before:
		if _hash_of(String(n2)) != String(hashes[n2]):
			untouched = false
	ok(untouched, "the saves that existed before are byte for byte unchanged")
	var back: Dictionary = CareerSave.load_slot(String(made[0]))
	ok(bool(back["ok"]) and (back["state"] as CareerState).user_player().name == "Slot Tester 1", "the first new career loads back with its own player")
	# the slots screen
	var scr := CareerSlotsScreen.new()
	root.add_child(scr)
	await process_frame
	ok(scr.list_box.get_child_count() == before.size() + 2, "the slots screen shows a card per career (%d)" % scr.list_box.get_child_count())
	var loaded: Array = []
	scr.load_slot.connect(func(s: String) -> void: loaded.append(s))
	scr.load_slot.emit(String(made[0]))
	ok(loaded == [made[0]], "Load reports the slot")
	scr._ask_delete({"slot": made[0], "player": "Slot Tester 1", "team": "", "when": ""})
	ok(FileAccess.file_exists(CareerSave.path_for(String(made[0]))), "asking to delete does not delete yet (it waits for the confirmation)")
	scr._do_delete()
	ok(not FileAccess.file_exists(CareerSave.path_for(String(made[0]))), "after the confirmation the slot is gone")
	CareerSave.delete_slot(String(made[1]))
	ok(CareerSave.list_slots().size() == before.size(), "back to the saves we started with")
	ok(CareerSave.new_slot_name() == (made[0] if not names_before.has(made[0]) else "?"), "a freed slot name is used again")
	scr.queue_free()
	print("passed %d, failed %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
