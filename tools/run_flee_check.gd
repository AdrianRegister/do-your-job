extends SceneTree
## Long runs: do defenders run AWAY from the ball carrier? For each defender track, the time he spends with the distance to the carrier growing.
## godot --headless --path . --script res://tools/run_flee_check.gd -- [plays, default 400] [min yards, default 15] [verbose]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(cl[0]) if cl.size() > 0 else 400
	var min_y: int = int(cl[1]) if cl.size() > 1 else 15
	var verbose: bool = cl.size() > 2
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var runs: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "run":
			runs.append(String(o))
	runs.sort()
	var defs: Array = pb.defense.keys()
	defs.sort()
	var seen: int = 0
	var flagged: int = 0
	var jumps: int = 0
	var worst: Array = []
	var tries: int = 0
	while seen < want and tries < want * 40:
		tries += 1
		var o: String = runs[randi() % runs.size()]
		var d: String = defs[randi() % defs.size()]
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "run" or res.yards < min_y:
			continue
		seen += 1
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		var carrier: Array = []
		for k in a["tracks"]:
			if String(k).begins_with("o:") and (a["tracks"][k] as Array).size() > 1 and String(k) == "o:" + String(ctx.off_call.get("carry", {}).get("slot", "RB")):
				carrier = a["tracks"][k]
		if carrier.is_empty():
			continue
		var dur: float = float(a["duration"])
		var bad: Array = []
		for k2 in a["tracks"]:
			var key: String = String(k2)
			if not key.begins_with("d:"):
				continue
			var tr: Array = a["tracks"][k2]
			if tr.size() < 3:
				continue
			# sample times; distance to carrier; flee time = total time the distance grows by > 0.3 yd/s over windows
			for q in range(1, tr.size()):
				var dtq: float = (float(tr[q][0]) - float(tr[q - 1][0])) * dur
				if dtq > 0.0 and (tr[q][1] as Vector2).distance_to(tr[q - 1][1]) / dtq > 12.5:
					jumps += 1
			var flee_t: float = 0.0
			var grow: float = 0.0
			var steps: int = 40
			for i in range(1, steps + 1):
				var t: float = float(i) / float(steps)
				var t0: float = float(i - 1) / float(steps)
				var dp: Vector2 = _at(tr, t)
				var dp0: Vector2 = _at(tr, t0)
				var cp: Vector2 = _at(carrier, t)
				var dt: float = dur / float(steps)
				var vel: Vector2 = (dp - dp0) / dt
				var to_c: Vector2 = (cp - dp).normalized()
				# he is moving AWAY from the carrier (his velocity points against the line to the carrier) at a real pace
				if t > 0.12 and t < 0.97 and vel.length() > 2.0 and vel.dot(to_c) < -1.5 and dp.distance_to(cp) > 2.0:
					flee_t += dt
					grow += vel.length() * dt
			if flee_t > 0.6 and grow > 4.0:
				bad.append("%s flees %.1fs (+%.0f yd)" % [key, flee_t, grow])
		if not bad.is_empty():
			flagged += 1
			if worst.size() < 8:
				worst.append("%s vs %s +%d: %s" % [o, d, res.yards, ", ".join(bad.slice(0, 4))])
	print("long runs %d, with defenders running away: %d; defender segments faster than 12.5 yd/s: %d" % [seen, flagged, jumps])
	for w in worst:
		print("  ", w)
	quit(0)


static func _at(tr: Array, t: float) -> Vector2:
	if t <= float(tr[0][0]):
		return tr[0][1]
	for i in range(1, tr.size()):
		if t <= float(tr[i][0]):
			var t0: float = float(tr[i - 1][0])
			var t1: float = float(tr[i][0])
			var u: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			return (tr[i - 1][1] as Vector2).lerp(tr[i][1], u)
	return tr[tr.size() - 1][1]
