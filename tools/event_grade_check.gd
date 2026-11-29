extends SceneTree
## Safety / linebacker game grades with the plays on the ball counted in full (new) against inside the coverage part (old).
##   godot --headless --path . --script res://tools/event_grade_check.gd -- <games>
func _old_safety(r: SafetyRole) -> float:
	var t: Dictionary = r.tally
	var parts: Array = [[r.coverage_grade(), 1.2 * float(t["cov_snaps"])], [r.help_grade(), 0.9 * float(t["help_reps"])],
			[r.run_grade(), float(int(t["run_reps"]) + int(t["tackles"]) + int(t["missed"]))]]
	return _blend(parts)


func _old_lb(r: LinebackerRole) -> float:
	var t: Dictionary = r.tally
	var parts: Array = [[r.run_grade(), 1.3 * float(int(t["fit_reps"]) + int(t["tackles"]) + int(t["missed"]))],
			[r.coverage_grade(), 0.9 * (0.2 * float(t["cov_snaps"]) + 5.0 * float(t["targets"]))], [r.blitz_grade(), 0.7 * float(t["blitz_reps"])]]
	return _blend(parts)


func _blend(parts: Array) -> float:
	var total: float = 0.0
	var wsum: float = 0.0
	for p in parts:
		if float(p[0]) >= 0.0:
			total += float(p[0]) * float(p[1])
			wsum += float(p[1])
	return clampf(total / wsum, 20.0, 99.0) if wsum > 0.0 else -1.0


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 40
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var sums: Dictionary = {}
	var shown: int = 0
	for g in games:
		var gs := GameState.new()
		var led := GameLedger.new()
		gs.observer = Callable(led, "observe")
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g * 7 + 3) % ids.size()]], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		for key in led._roles:
			var r: PlayerRole = led._roles[key]
			if float(r.tally.get("snaps", 0)) < float(GameLedger.GRADE_MIN_SNAPS):
				continue
			var grp: String = String(key).get_slice("|", 1)
			var old_g: float = -1.0
			if r is SafetyRole:
				old_g = _old_safety(r)
			elif r is LinebackerRole:
				old_g = _old_lb(r)
			else:
				continue
			var new_g: float = r.grade()
			if old_g < 0.0 or new_g < 0.0:
				continue
			var s: Array = sums.get(grp, [0, 0.0, 0.0, 0.0])
			s[0] += 1
			s[1] += old_g
			s[2] += new_g
			s[3] += r.event_points()
			sums[grp] = s
			if r is SafetyRole and int(r.tally["ints"]) >= 2 and shown < 5:
				shown += 1
				print("safety with %d INT, %d PBU: old %.1f -> new %.1f" % [int(r.tally["ints"]), int(r.tally["pbu"]), old_g, new_g])
	for grp2 in sums:
		var v: Array = sums[grp2]
		print("%s: %d player-games, average old %.1f -> new %.1f (events add %.2f on average)" % [grp2, v[0], v[1] / v[0], v[2] / v[0], v[3] / v[0]])
	quit(0)
