extends SceneTree
## Completed passes: who is the first defender to reach the receiver in the animation, and is he the one credited with the tackle?
##   godot --headless --path . --script res://tools/pass_arrival_check.gd -- [plays=600] [screens only: 1]
func _first2(a: Dictionary, ck: String, dur: float) -> Array:
	var best_t: float = 99.0
	var best: String = ""
	for k in a["tracks"]:
		if not String(k).begins_with("d:"):
			continue
		var t: float = PlayAnimator.arrival(a, String(k), ck)
		if t < best_t:
			best_t = t
			best = String(k).substr(2)
	return [best, best_t * float(a["duration"])]


func _first(a: Dictionary, ck: String, dur: float) -> Array:
	var ct: Array = a["tracks"][ck]
	var best_t: float = 99.0
	var best: String = ""
	for k in a["tracks"]:
		if not String(k).begins_with("d:"):
			continue
		var tr: Array = a["tracks"][k]
		for i in range(20, 201):
			var t: float = float(i) / 200.0
			if t >= best_t / dur:
				break
			if PlayAnimator._track_at(tr, t).distance_to(PlayAnimator._track_at(ct, t)) <= 1.6:
				best_t = t * dur
				best = String(k).substr(2)
				break
	return [best, best_t]


func _at(a: Dictionary, key: String, ck: String, dur: float) -> float:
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
	var screens_only: bool = cl.size() > 1 and int(cl[1]) == 1
	var fix: bool = cl.size() > 2 and int(cl[2]) == 1
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var plays: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass" and (not screens_only or bool(pb.offense[o].get("screen", false))):
			plays.append(String(o))
	plays.sort()
	var defs: Array = pb.defense.keys()
	defs.sort()
	var n: int = 0
	var credited_first: int = 0
	var other_first: int = 0
	var fs_first_not_credited: int = 0
	var who: Dictionary = {}
	var credit_n: int = 0
	var credit_far: int = 0
	var guard: int = 0
	while n < want and guard < 30000:
		guard += 1
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[plays[randi() % plays.size()]], pb.defense[defs[randi() % defs.size()]])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "complete" or res.touchdown or res.tackler_slot == "":
			continue
		n += 1
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		var ck: String = "o:" + res.target_slot
		var dur: float = float(a["duration"])
		for cs in [res.tackler_slot] + res.assist_slots:
			if (a["tracks"]["d:" + String(cs)] as Array).size() < 3 or (a["tracks"][ck] as Array).size() < 3:
				continue
			credit_n += 1
			var fd: float = (PlayAnimator._track_at(a["tracks"]["d:" + String(cs)], 1.0) as Vector2).distance_to(PlayAnimator._track_at(a["tracks"][ck], 1.0))
			if fd > 3.5:
				credit_far += 1
				if credit_far <= 12:
					var jobs: Array = []
					for mm in ctx.matchups:
						if String(mm.def_slot) == String(cs):
							jobs.append("%s%s" % [mm.role, "(target)" if String(mm.off_slot) == res.target_slot else ""])
					if credit_far == 1:
						var trs: String = ""
						for kf in a["tracks"]["d:" + String(cs)]:
							trs += " %.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y]
						var cts: String = ""
						for kf2 in a["tracks"][ck]:
							cts += " %.2f:(%.1f,%.1f)" % [kf2[0], kf2[1].x, kf2[1].y]
						print("   DEBUG tackler track:" + trs.substr(0, 700) + "
   carrier:" + cts.substr(0, 500) + " t_catch %.2f dur %.2f" % [float(a.get("t_catch", 0.0)), dur])
					print("   far: %s %s %s dist %.1f yards %d %s" % [("TACKLER" if String(cs) == res.tackler_slot else "assist"), cs, ctx.def_call["id"], fd, res.yards, str(jobs)])
		var f: Array = _first2(a, ck, dur)
		var t_tk: float = PlayAnimator.contact_time(a, "d:" + res.tackler_slot, ck) * dur
		if String(f[0]) == res.tackler_slot or float(f[1]) >= t_tk - 0.15:
			credited_first += 1
		else:
			other_first += 1
			if other_first <= 8:
				var dd: float = (PlayAnimator._track_at(a["tracks"]["d:" + res.tackler_slot], 1.0) as Vector2).distance_to(PlayAnimator._track_at(a["tracks"][ck], 1.0))
				print("   e.g. %s vs %s: tackler %s contact %.2f s (final dist %.1f), assists %s, first %s at %.2f s, t_catch %.2f dur %.1f" % [ctx.off_call["id"], ctx.def_call["id"], res.tackler_slot, t_tk, dd, str(res.assist_slots), f[0], f[1], float(a.get("t_catch", 0.0)) * dur, dur])
			who[String(f[0])] = int(who.get(String(f[0]), 0)) + 1
			if String(f[0]) == "S_F":
				fs_first_not_credited += 1
	print("completed passes %d: the credited tackler is first (or within 0.15 s of first) in %d; someone else clearly gets there first in %d (%.0f%%): %s; free safety first but not credited: %d" % [n, credited_first, other_first, 100.0 * other_first / maxf(n, 1), str(who), fs_first_not_credited])
	print("credited tackler/assist men more than 3.5 yd from the carrier when the play ends: %d of %d" % [credit_far, credit_n])
	quit(0)
