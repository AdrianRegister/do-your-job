extends SceneTree
## Runs: where do the defenders end up around the carrier? Counts defenders who started DOWNFIELD of the carrier's end spot but finish
## behind him (they ran past him), and how many finish within 0.8 yd of another defender (a pile on one spot).
## godot --headless --path . --script res://tools/converge_check.gd -- [plays, default 500]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(cl[0]) if cl.size() > 0 else 500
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
	var n: int = 0
	var near: int = 0
	var shown: int = 0
	var passed: int = 0
	var piled: int = 0
	var plays_piled: int = 0
	while n < want:
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[runs[randi() % runs.size()]], pb.defense[defs[randi() % defs.size()]])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "run" or res.touchdown:
			continue
		n += 1
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		var ck: String = "o:" + (res.carrier_slot if res.carrier_slot != "" else "RB")
		var c: Vector2 = PlayAnimator._track_at(a["tracks"][ck], 1.0)
		var ends: Array = []
		for k in a["tracks"]:
			if not String(k).begins_with("d:"):
				continue
			var tr: Array = a["tracks"][k]
			if tr.size() < 2:
				continue
			var p0: Vector2 = tr[0][1]
			var p1: Vector2 = PlayAnimator._track_at(tr, 1.0)
			if p1.distance_to(c) <= 4.0:
				near += 1
				ends.append(p1)
				if p0.x > c.x + 0.5 and p1.x < c.x - 1.5:
					passed += 1
					if shown < 12:
						shown += 1
						var jobs: Array = []
						for m in ctx.matchups:
							if "d:" + String(m.def_slot) == String(k):
								jobs.append("%s%s" % [m.role, "+" if m.won == false else "-"])
						print("  e.g. %s %s: %s start (%.1f,%.1f) end (%.1f,%.1f), carrier ends (%.1f,%.1f), tackler %s, jobs %s" % [ctx.off_call["id"], ctx.def_call["id"], k, p0.x, p0.y, p1.x, p1.y, c.x, c.y, res.tackler_slot, str(jobs)])
		var any: bool = false
		for i in ends.size():
			for j in range(i + 1, ends.size()):
				if (ends[i] as Vector2).distance_to(ends[j]) < 0.8:
					piled += 1
					any = true
		if any:
			plays_piled += 1
	print("run plays %d: defenders ending within 4 yd of the carrier %d; of those, started downfield of him and finished behind him: %d (%.0f%%); pairs within 0.8 yd: %d in %d plays" % [n, near, passed, 100.0 * passed / maxf(near, 1), piled, plays_piled])
	quit(0)
