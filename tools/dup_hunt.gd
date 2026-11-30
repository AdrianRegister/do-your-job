extends SceneTree
## Finds which part of the offseason puts a player on a roster twice: plays the same world as tools/long_world_check.gd up to the second
## season's review, then runs CareerOffseason.run's parts one at a time with a roster audit after each.
##   PRESET=mini godot --headless --path . --script res://tools/dup_hunt.gd -- <seed>  (set CAREER_SLOT)


func _audit(st: CareerState, where: String) -> int:
	var bad: int = 0
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		var seen: Dictionary = {}
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			if seen.has(id) or (st.players.has(id) and (st.players[id] as PlayerRecord).team_id != tid):
				bad += 1
				if bad <= 3:
					var rec: PlayerRecord = st.players.get(id)
					print("   DUP after %s: %s %s (team_id '%s', status %s) on %s: in active %s, practice %s, ir %s" % [where, id, rec.name if rec != null else "?", rec.team_id if rec != null else "?", rec.status if rec != null else "?", tid,
							(r.active_ids as Array).count(id), (r.practice_ids as Array).count(id), (r.ir_ids as Array).count(id)])
			seen[id] = true
	print("%-34s duplicates or mismatches: %d" % [where, bad])
	return bad


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seed: int = int(a[0]) if a.size() > 0 else 4
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "A", "name": "User Player 0", "number": 40, "height_in": 74, "weight_lb": 225}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	var n: int = 0
	while not CareerWorld.at_draft(st) and n < 400:
		CareerWorld.step(st)
		n += 1
	_audit(st, "before the offseason")
	CareerOffseason.debug_hook = func(label: String) -> void: _audit(st, "run: " + label)
	CareerOffseason.run(st, false, true)
	_audit(st, "run finished")
	st.advance()
	_audit(st, "calendar advanced")
	quit(0)
