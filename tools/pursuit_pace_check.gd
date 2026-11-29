extends SceneTree
## Run plays: does a safety (or any defender with a pursuit / tackle job) close on the carrier at a walking pace?
## Pass completions: the same for the defender who makes the tackle (and any free defender with a pursuit job).
## godot --headless --path . --script res://tools/pursuit_pace_check.gd -- [plays, default 600]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(cl[0]) if cl.size() > 0 else 600
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var runs: Array = []
	var pass_mode: bool = cl.size() > 1 and cl[1] == "pass"
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == ("pass" if pass_mode else "run"):
			runs.append(String(o))
	runs.sort()
	var defs: Array = pb.defense.keys()
	defs.sort()
	var n: int = 0
	var slow: int = 0
	var total_mv: int = 0
	var worst: Array = []
	while n < want:
		var o: String = runs[randi() % runs.size()]
		var d: String = defs[randi() % defs.size()]
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != ("complete" if pass_mode else "run"):
			continue
		n += 1
		var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("S", teams["PHI"], "S_F"))
		var ck: String = "o:" + (res.target_slot if pass_mode else (res.carrier_slot if res.carrier_slot != "" else "RB"))
		if not (a["tracks"] as Dictionary).has(ck):
			continue
		var dur: float = float(a["duration"])
		for key in (["d:" + res.tackler_slot] if pass_mode else ["d:S_F", "d:S_S", "d:CB_L", "d:CB_R", "d:LB_L", "d:LB_M", "d:LB_R"]):
			if not (a["tracks"] as Dictionary).has(key):
				continue
			var tr: Array = a["tracks"][key]
			if tr.size() < 3:
				continue
			var tied: bool = false
			for m in ctx.matchups:
				if "d:" + String(m.def_slot) == key and (m.role == "block" or m.role == "wr_block"):
					tied = true      # a blocker has him: he is not free to chase
			if tied:
				continue
			# time spent moving slower than 3.5 yd/s while still > 6 yd from the carrier and the play is not over
			var slow_t: float = 0.0
			var move_t: float = 0.0
			var steps: int = 50
			for i in range(1, steps + 1):
				var lo: float = maxf(0.1, float(a.get("t_catch", 0.0)) + 0.05) if pass_mode else 0.1
				var t: float = lo + (0.97 - lo) * float(i) / float(steps)
				var t0: float = lo + (0.97 - lo) * float(i - 1) / float(steps)
				var p: Vector2 = PlayAnimator._track_at(tr, t)
				var p0: Vector2 = PlayAnimator._track_at(tr, t0)
				var c: Vector2 = PlayAnimator._track_at(a["tracks"][ck], t)
				var c0: Vector2 = PlayAnimator._track_at(a["tracks"][ck], t0)
				if (c - c0).length() / ((t - t0) * dur) < 1.5:
					continue      # the carrier is not moving (the play is over or not started): nothing to chase
				var sp: float = (p - p0).length() / ((t - t0) * dur)
				if p.distance_to(c) > 6.0:
					move_t += (t - t0) * dur
					if sp < 3.5:
						slow_t += (t - t0) * dur
			if move_t > 1.0:
				total_mv += 1
				if slow_t > 0.7 * move_t:
					slow += 1
					if worst.size() < 8:
						worst.append("%s vs %s +%d %s: %.1fs of %.1fs under 3.5 yd/s (tackler %s)" % [o, d, res.yards, key, slow_t, move_t, res.tackler_slot])
	print("defender-plays with a long way to go: %d, mostly walking: %d" % [total_mv, slow])
	for w in worst:
		print("  ", w)
	quit(0)
