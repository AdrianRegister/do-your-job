extends SceneTree
## Headless audit of EVERY offense play x EVERY defense call.
## godot --headless --path . --script res://tools/anim_audit.gd [-- reps group slot]
## Builds each animation and checks it against its own rolled result.

const MAX_SPEED := 12.5     # yards/second a player may move
const MAX_BALL_SPEED := 45.0

var issues: Dictionary = {}     # category -> {count, examples[]}
var total_anims: int = 0
var motion_anims: int = 0
var pace_n: int = 0
var ball_peak_sum: float = 0.0
var player_peak_sum: float = 0.0
var player_avg_sum: float = 0.0
var dur_sum: float = 0.0


func _flag(cat: String, ex: String) -> void:
	if not issues.has(cat):
		issues[cat] = {"count": 0, "examples": []}
	issues[cat]["count"] += 1
	var who: String = ex.split(" ")[0]
	var byp: Dictionary = issues[cat].get("by_play", {})
	byp[who] = int(byp.get(who, 0)) + 1
	issues[cat]["by_play"] = byp
	if (issues[cat]["examples"] as Array).size() < 3:
		issues[cat]["examples"].append(ex)


func _initialize() -> void:
	var reps: int = 30
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		reps = int(args[0])
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var grp: String = args[1] if args.size() > 1 else "OL"
	var role: PlayerRole = RoleRegistry.create(grp, teams["KC"], args[2] if args.size() > 2 else "LG")
	gs.role = role
	for o in pb.offense:
		for d in pb.defense:
			for r in reps:
				gs.ball_on = 40
				var plist: Array = pb.offense[o].get("personnel", ["11"])
				var pers: String = String(plist[randi() % plist.size()])
				var pkgs: Array = pb.packages.keys().filter(func(k): return not String(k).begins_with("_"))
				var pkg: String = String(pkgs[randi() % pkgs.size()])
				if pers == "13" or pers == "22":
					pkg = "base"
				var ftab: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
				var form: String = String(ftab[randi() % ftab.size()]) if not ftab.is_empty() else "ace"
				if args.size() > 3:
					form = args[3]   # force one formation (e.g. "ace" = the legacy look)
				var mids: Array = pb.motions.keys().filter(func(k): return not String(k).begins_with("_"))
				var mo: String = "" if randf() < 0.35 else String(mids[randi() % mids.size()])
				var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, pers, pkg, 0.0, form, "", mo)
				if not ctx.motion.is_empty():
					motion_anims += 1
				ctx.ball_on = 40
				if grp == "RB":
					ctx.choices["rb_approach"] = ["bounce", "cutback", "press", "downhill"][randi() % 4]
				var res: PlayResult = gs.execute(ctx)
				var a: Dictionary = PlayAnimator.build(ctx, res, role)
				total_anims += 1
				_check(String(o), String(d), ctx, res, a)
	print("pace (pass completions): ball peak %.1f yd/s | fastest player %.1f yd/s | typical moving player %.1f yd/s | avg play length %.1fs" % [ball_peak_sum / maxf(pace_n, 1), player_peak_sum / maxf(pace_n, 1), player_avg_sum / maxf(pace_n, 1), dur_sum / maxf(pace_n, 1)])
	print("audited %d animations (%d plays x %d calls x %d reps), %d with a man in motion" % [total_anims, pb.offense.size(), pb.defense.size(), reps, motion_anims])
	if issues.is_empty():
		print("NO ISSUES")
	for cat in issues:
		print("[%d] %s" % [issues[cat]["count"], cat])
		print("      by play: ", issues[cat].get("by_play", {}))
		for ex in issues[cat]["examples"]:
			print("      e.g. ", ex)
	quit()


## A position at a PLAY time (0 = the snap, 1 = the end): a pre-snap motion stretch, if any, is skipped over.
func _pos(a: Dictionary, key: String, t: float) -> Vector2:
	var pf: float = float(a.get("pre_frac", 0.0))
	return PlayAnimator.sample(a["tracks"][key], pf + t * (1.0 - pf))


## A position at a raw animation time (what t_catch and the callouts use).
func _posr(a: Dictionary, key: String, t: float) -> Vector2:
	return PlayAnimator.sample(a["tracks"][key], t)


func _check(o: String, d: String, ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var tag: String = "%s vs %s [%s %d] %s/%s/%s" % [o, d, res.outcome, res.yards, ctx.formation, ctx.personnel, ctx.package]
	var dur: float = float(a["duration"])
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	var is_screen: bool = bool(ctx.off_call.get("screen", false))
	var tracks: Dictionary = a["tracks"]

	if res.outcome == "complete":
		var bp: float = 0.0
		for i in range(1, (a["ball"] as Array).size()):
			var bt: float = (float(a["ball"][i][0]) - float(a["ball"][i - 1][0])) * dur
			if bt > 0.0:
				bp = maxf(bp, (a["ball"][i][1] as Vector2).distance_to(a["ball"][i - 1][1]) / bt)
		var pp: float = 0.0
		var avg_sum: float = 0.0
		var avg_n: int = 0
		for key in tracks:
			var trk: Array = tracks[key]
			var path: float = 0.0
			for i in range(1, trk.size()):
				var tt: float = (float(trk[i][0]) - float(trk[i - 1][0])) * dur
				var dd: float = (trk[i][1] as Vector2).distance_to(trk[i - 1][1])
				if tt > 0.0:
					pp = maxf(pp, dd / tt)
				path += dd
			if path > 3.0:
				avg_sum += path / dur
				avg_n += 1
		pace_n += 1
		ball_peak_sum += bp
		player_peak_sum += pp
		player_avg_sum += avg_sum / maxf(avg_n, 1)
		dur_sum += dur

	# ---- motion sanity
	for key in tracks:
		var tr: Array = tracks[key]
		for i in range(1, tr.size()):
			var dt: float = (float(tr[i][0]) - float(tr[i - 1][0])) * dur
			var dist: float = (tr[i][1] as Vector2).distance_to(tr[i - 1][1])
			if dt > 0.0 and dist / dt > MAX_SPEED:
				_flag("teleport: player moves > %d yd/s" % int(MAX_SPEED), "%s %s %.0f yd/s (t %.3f->%.3f, %.1f yds) dur=%.1f tackler=%s track=%s" % [tag, key, dist / dt, float(tr[i - 1][0]), float(tr[i][0]), dist, dur, String(a.get("tackler", "")), str(tr)])
		if tr.size() < 2:
			var is_ol: bool = String(key).begins_with("o:") and ["LT", "LG", "C", "RG", "RT"].has(String(key).substr(2))
			if is_ol:
				_flag("idle OL (never moves)", "%s %s" % [tag, key])
			elif String(key).begins_with("d:"):
				_flag("idle defender (never moves)", "%s %s" % [tag, key])
			elif String(key).begins_with("o:") and String(key) != "o:QB":
				_flag("idle skill player (never moves)", "%s %s" % [tag, key])
	var ball: Array = a["ball"]
	for i in range(1, ball.size()):
		var dtb: float = (float(ball[i][0]) - float(ball[i - 1][0])) * dur
		var db: float = (ball[i][1] as Vector2).distance_to(ball[i - 1][1])
		if dtb > 0.0 and db / dtb > MAX_BALL_SPEED:
			_flag("ball teleports", "%s %.0f yd/s at %.2f" % [tag, db / dtb, float(ball[i][0])])

	if res.outcome == "penalty":
		return

	# ---- caption sanity
	var caps: Array = a["callouts"]
	if caps.is_empty():
		_flag("no captions", tag)
	else:
		var last: String = String(caps[caps.size() - 1][1])
		match res.outcome:
			"run", "complete":
				if res.touchdown:
					if not last.contains("TOUCHDOWN"):
						_flag("final caption missing TOUCHDOWN", "%s '%s'" % [tag, last])
				elif not res.lines.has("FUMBLE!") and not last.contains(_gain_word(res.yards)):
					_flag("final caption yardage != result", "%s '%s'" % [tag, last])
			"sack", "fumble_lost":
				pass
			"interception":
				var found: bool = false
				for c in caps:
					if String(c[1]).contains("INTERCEPTED"):
						found = true
				if not found:
					_flag("INT without caption", tag)
			"incomplete":
				pass

	# ---- blockers are solid: a defender who is not engaged with a lineman never runs through him
	var engaged_defs: Dictionary = {}
	for m in ctx.matchups:
		if m.role == "block" or m.role == "rush" or m.role == "screen":
			engaged_defs[String(m.def_slot)] = true
	var tk_key: String = String(a.get("tackler", ""))
	for dkey in tracks:
		var dks: String = String(dkey)
		if not dks.begins_with("d:") or dks == tk_key or engaged_defs.has(dks.substr(2)):
			continue
		for os in ["LT", "LG", "C", "RG", "RT"]:
			var ei: int = (a.get("escort_defs", []) as Array).find(dks.substr(2))
			if ei >= 0 and String((a.get("escort_offs", []) as Array)[ei]) == os:
				continue      # (he is the man this lineman picked up for the scrambling quarterback: engaged)
			var worst: float = 99.0
			var tt: float = 0.0
			while tt <= 1.0:
				worst = minf(worst, _pos(a, dks, tt).distance_to(_pos(a, "o:" + os, tt)))
				tt += 0.02
			if worst < 0.85:
				_flag("free defender runs THROUGH a lineman", "%s %s through %s (closest %.2f yd)" % [tag, dks, os, worst])

	# ---- after the catch the receiver keeps running, and his man stays on him
	if res.outcome == "complete" and not res.touchdown and a.has("t_catch") and res.target_slot != "":
		var rk: String = "o:" + res.target_slot
		var tcx: float = float(a["t_catch"])
		var pre_len: float = _posr(a, rk, tcx).distance_to(_pos(a, rk, 0.0))
		var post_len: float = _posr(a, rk, 1.0).distance_to(_posr(a, rk, tcx))
		var pre_v: float = pre_len / maxf(tcx * dur, 0.1)
		var post_v: float = post_len / maxf((1.0 - tcx) * dur, 0.1)
		if post_len >= 4.0 and post_v < 0.6 * pre_v:
			_flag("receiver slows to a crawl after the catch", "%s pre %.1f yd/s, post %.1f yd/s (%.1f yds)" % [tag, pre_v, post_v, post_len])
		var tkd: String = String(a.get("tackler", ""))
		if tkd != "":
			var tmid: float = (tcx + 1.0) / 2.0
			var gap: float = _pos(a, tkd, tmid).distance_to(_pos(a, rk, tmid))
			if gap > 3.8 and post_len >= 4.0:
				_flag("defender is not sticky after the catch (gap mid-run)", "%s gap %.1f yds" % [tag, gap])

	# ---- the tackler really arrives where the play ends
	if (res.outcome == "run" or res.outcome == "complete") and not res.touchdown and not res.lines.has("FUMBLE!"):
		var tk: String = String(a.get("tackler", ""))
		if tk == "":
			_flag("no tackler named for a tackled play", tag)
		else:
			var endp: Vector2 = ball[ball.size() - 1][1]
			if _pos(a, tk, 1.0).distance_to(endp) > 2.2:
				_flag("tackler is NOT at the spot where the play ends", "%s %s dist %.1f" % [tag, tk, _pos(a, tk, 1.0).distance_to(endp)])
	if res.explosive:
		var labelled: bool = false
		for c in caps:
			if String(c[1]).contains("EXPLOSIVE"):
				labelled = true
		if not labelled:
			_flag("explosive play without an EXPLOSIVE caption", tag)

	# ---- ball vs result
	var bfinal: Vector2 = ball[ball.size() - 1][1]
	if (res.outcome == "run" or res.outcome == "complete") and not res.lines.has("FUMBLE!"):
		if res.touchdown and PlayAnimator.td_finish:      # a touchdown ends in the end zone: past the goal line (the gain), not out the back
			if bfinal.x < float(res.yards) - 0.5 or bfinal.x > float(res.yards) + 10.0:
				_flag("touchdown ball not in the end zone", "%s ball x=%.1f" % [tag, bfinal.x])
		elif absf(bfinal.x - float(res.yards)) > 1.6:
			_flag("ball does not end at the reported spot", "%s ball x=%.1f" % [tag, bfinal.x])
		var carrier: String = ("o:" + (res.carrier_slot if res.carrier_slot != "" else "RB")) if is_run else "o:" + res.target_slot
		if tracks.has(carrier) and _pos(a, carrier, 1.0).distance_to(bfinal) > 2.0:
			_flag("ball not with the carrier at the end", "%s dist %.1f" % [tag, _pos(a, carrier, 1.0).distance_to(bfinal)])
		# someone should be at the tackle
		if not res.touchdown:
			var near: int = 0
			for key in tracks:
				if String(key).begins_with("d:") and _pos(a, key, 1.0).distance_to(bfinal) < 3.2:
					near += 1
			if near == 0 and not (is_run and ctx.matchups.size() > 0 and _broke_free(ctx)):
				_flag("no defender at the tackle", tag)

	# ---- blocks: winners push forward, losers get pushed back
	for m in ctx.matchups:
		if not m.rolled:
			continue
		if m.role == "block" and is_run:
			var o_key: String = "o:" + String(m.off_slot)
			var d_key: String = "d:" + String(m.def_slot)
			var d0: Vector2 = PlayAnimator.DEF_ALIGN[m.def_slot]
			var dend: Vector2 = _pos(a, d_key, 0.9)
			var oend: Vector2 = _pos(a, o_key, 0.9)
			var pen: bool = res.lines.size() > 0 and _is_penetrator(ctx, res, m)
			# a man the log has in on the tackle (an assist) or missing one shed his block to get to the carrier, like the tackler
			pen = pen or res.assist_slots.has(String(m.def_slot)) or res.broken.has(String(m.def_slot))
			# measured from the farthest point he got to (where he was met: a linebacker filling downhill is met in front of his spot)
			var met_x: float = d0.x
			var tm: float = 0.0
			while tm <= 0.9:
				met_x = minf(met_x, _pos(a, d_key, tm).x)
				tm += 0.02
			if m.won and not pen and dend.x - met_x < 0.5:
				_flag("run block WON but defender not driven back", "%s %s vs %s dx=%.1f" % [tag, m.off_slot, m.def_slot, dend.x - met_x])
			if not m.won and not pen and dend.x - met_x > 0.2:
				_flag("run block LOST but defender driven back", "%s %s vs %s dx=%.1f" % [tag, m.off_slot, m.def_slot, dend.x - met_x])
			if oend.distance_to(dend) > 5.5 and not pen:
				_flag("blocker and defender not engaged at the end", "%s %s vs %s dist=%.1f" % [tag, m.off_slot, m.def_slot, oend.distance_to(dend)])
	if not is_run and not is_screen:
		var sacked: bool = res.outcome == "sack" or (res.outcome == "fumble_lost" and not res.rec_fumble)
		for m in ctx.matchups:
			if not m.rolled or m.role != "rush":
				continue
			var d_key2: String = "d:" + String(m.def_slot)
			var min_d: float = 99.0
			var t: float = 0.3
			var t_rush_end: float = 1.0
			if res.scramble and a.has("t_tuck"):
				# a scramble: the rush is judged up to the tuck (after it everyone chases him, and the tackler gets there)
				var pf_r: float = float(a.get("pre_frac", 0.0))
				t_rush_end = (float(a["t_tuck"]) - pf_r) / maxf(1.0 - pf_r, 0.01)
				t = minf(t, t_rush_end * 0.6)
			while t <= t_rush_end:
				min_d = minf(min_d, _pos(a, d_key2, t).distance_to(_pos(a, "o:QB", t)))
				t += 0.05
			if not m.won and min_d > 3.0 and not (m.off_slot == "QB" and not sacked):
				_flag("rusher WON but never gets near the QB", "%s %s vs %s min=%.1f" % [tag, m.off_slot, m.def_slot, min_d])
			if m.won and m.off_slot != "QB" and min_d < 1.2:
				_flag("rusher LOST but reaches the QB anyway", "%s %s vs %s min=%.1f" % [tag, m.off_slot, m.def_slot, min_d])
		# sack must put a defender on the QB
		if sacked:
			var hit: bool = false
			for key in tracks:
				if String(key).begins_with("d:") and _pos(a, key, 0.75).distance_to(_pos(a, "o:QB", 0.75)) < 2.2:
					hit = true
			if not hit:
				_flag("sack but nobody reaches the QB", tag)
	# every unblocked defensive lineman should be doing something sensible on a pass play
	if not is_run:
		var matched: Dictionary = {}
		for m in ctx.matchups:
			matched[String(m.def_slot)] = true
		for s in ["DE_L", "DT_L", "DT_R", "DE_R"]:
			if matched.has(s):
				continue
			var qb_d: float = _pos(a, "d:" + s, 0.7).distance_to(_pos(a, "o:QB", 0.7))
			if is_screen and qb_d > 4.2:
				_flag("screen: unblocked lineman does not rush the QB", "%s %s dist %.1f" % [tag, s, qb_d])
			if not is_screen and (_pos(a, "d:" + s, 0.7).x < PlayAnimator.DEF_ALIGN[s].x + 1.0):
				_flag("pass: unmatched lineman neither rushes nor drops", "%s %s" % [tag, s])

	# ---- routes: open receiver should have separation, covered should not
	if not is_run:
		for m in ctx.matchups:
			if m.role != "route" or not m.rolled:
				continue
			var sep: float = _posr(a, "o:" + String(m.off_slot), float(a.get("t_catch", 0.8))).distance_to(_posr(a, "d:" + String(m.def_slot), float(a.get("t_catch", 0.8))))
			if m.won and sep < 0.7 and not (res.outcome == "interception" and m.off_slot == res.target_slot):
				_flag("receiver WON the rep but defender is on top of him", "%s %s vs %s sep=%.1f" % [tag, m.off_slot, m.def_slot, sep])
			if not m.won and sep > 2.8 and res.outcome != "interception" and not is_screen:
				_flag("receiver LOST the rep but is open", "%s %s vs %s sep=%.1f recv=%s def=%s deftrack=%s" % [tag, m.off_slot, m.def_slot, sep, str(_pos(a, "o:" + String(m.off_slot), 0.8)), str(_pos(a, "d:" + String(m.def_slot), 0.8)), str(tracks["d:" + String(m.def_slot)])])


func _gain_word(y: int) -> String:
	if y > 0:
		return "gain of %d" % y
	if y < 0:
		return "loss of %d" % -y
	return "no gain"


func _broke_free(ctx: PlayContext) -> bool:
	var carries: Array = []
	for m in ctx.matchups:
		if m.role == "carry":
			carries.append(m)
	return carries.size() > 1 and carries[1].won


func _is_penetrator(ctx: PlayContext, res: PlayResult, m: Matchup) -> bool:
	if res.tackler_slot != "":
		return String(m.def_slot) == res.tackler_slot   # the resolver decides who runs the play down
	if res.yards > 0:
		return false
	var worst: Matchup = null
	var sev_best: int = -1
	for x in ctx.matchups:
		if x.role == "block" and not x.won:
			var sev: int = 2 if x.grade == "BEATEN BADLY" else 1
			if sev > sev_best:
				sev_best = sev
				worst = x
	return worst == m
