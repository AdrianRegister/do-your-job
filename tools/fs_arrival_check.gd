extends SceneTree
## Run plays where the free safety has a pursuit (alley fill) rep and somebody else makes the tackle: when does he reach the carrier compared with the
## tackler, by how his rep went?  godot --headless --path . --script res://tools/fs_arrival_check.gd -- [plays=600] [late=1|0]
func _arrive(a: Dictionary, key: String, ck: String, dur: float) -> float:
	var tr: Array = a["tracks"][key]
	var ct: Array = a["tracks"][ck]
	for i in 201:
		var t: float = float(i) / 200.0
		if PlayAnimator._track_at(tr, t).distance_to(PlayAnimator._track_at(ct, t)) <= 1.6:
			return t * dur
	return 99.0


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(cl[0]) if cl.size() > 0 else 600
	PlayAnimator.late_pursuit = (int(cl[1]) if cl.size() > 1 else 1) == 1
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
	var by: Dictionary = {}
	var first: int = 0
	var tot: int = 0
	var tfl_first: int = 0
	var tfl_tot: int = 0
	var guard: int = 0
	while n < want and guard < 20000:
		guard += 1
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[runs[randi() % runs.size()]], pb.defense[defs[randi() % defs.size()]])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "run" or res.touchdown or res.tackler_slot == "" or res.tackler_slot == "S_F":
			continue
		var pm: Matchup = null
		for m in ctx.matchups:
			if m.role == "pursuit" and String(m.def_slot) == "S_F" and m.rolled:
				pm = m
		if pm == null:
			continue
		n += 1
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		var ck: String = "o:" + (res.carrier_slot if res.carrier_slot != "" else "RB")
		var dur: float = float(a["duration"])
		var t_fs: float = _arrive(a, "d:S_F", ck, dur)
		var t_tk: float = _arrive(a, "d:" + res.tackler_slot, ck, dur)
		var label: String = String(pm.grade) if not res.assist_slots.has("S_F") else "ASSIST"
		var fin: float = (PlayAnimator._track_at(a["tracks"]["d:S_F"], 1.0) as Vector2).distance_to(PlayAnimator._track_at(a["tracks"][ck], 1.0))
		if not by.has(label):
			by[label] = {"n": 0, "lag": 0.0, "lagn": 0, "fin": 0.0, "first": 0, "never": 0}
		var b: Dictionary = by[label]
		b["n"] += 1
		b["fin"] += fin
		if t_fs >= 99.0:
			b["never"] += 1
		elif t_tk < 99.0:
			b["lag"] += t_fs - t_tk
			b["lagn"] += 1
		if t_fs < t_tk - 0.05:
			b["first"] += 1
			first += 1
		tot += 1
		if res.yards <= 0:
			tfl_tot += 1
			if t_fs < t_tk - 0.05:
				tfl_first += 1
	print("FS alley rep, somebody else tackles: %d plays; FS reaches the carrier BEFORE the tackler in %d (%.0f%%); on losses of yardage %d of %d (%.0f%%)" % [tot, first, 100.0 * first / maxf(tot, 1), tfl_first, tfl_tot, 100.0 * tfl_first / maxf(tfl_tot, 1)])
	for k in by:
		var b2: Dictionary = by[k]
		print("  %-13s n %3d  mean arrival vs tackler %+.2f s (n %d)  before him %2d%%  never within 1.6 yd %d  ends %.1f yd from the carrier" % [k, b2["n"], b2["lag"] / maxf(b2["lagn"], 1), b2["lagn"], 100 * b2["first"] / maxf(b2["n"], 1), b2["never"], b2["fin"] / maxf(b2["n"], 1)])
	quit(0)
