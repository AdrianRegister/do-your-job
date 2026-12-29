extends "res://tools/anim_audit.gd"
## The animations of the quarterback's own runs: every designed QB run (sneak, draw, power, counter, the Zone Read keep) against
## every defensive call, and scrambles forced on every dropback play against every call. Each animation gets the full anim_audit
## checks (speeds, captions, blocks, tackler at the spot, ball at the reported yards) plus these, all against the play log:
##  - the quarterback has the ball from the snap to the end (no handoff), and no caption says anyone "takes the handoff";
##  - the opening caption names what the play is (sneak, draw, keep, scramble), the final one the man the log credits with the tackle
##    (or the slide / the sideline / the touchdown the log reports);
##  - every defender the log says he broke a tackle on, or made miss, meets him; every man credited with an assist is at the tackle;
##  - designed runs: he never drifts back to a handoff spot (a draw shows pass for a step or two), a sneak stays inside the guards,
##    and the back's lead block engages its man;
##  - scrambles: he stays in the pocket until he tucks it, leaves it outside the tackle box (pressure and an unblocked blitzer),
##    the blitzer he beat really gets to him and misses, nobody in coverage runs away from him once he has tucked it, receivers
##    stop running their routes deep, and a sideline exit really ends at the sideline;
##  - he never runs faster than his own speed allows.
##  - scrambles: the crowd around him (printed, not checked) and his escorts (a blocker is still on his man at the end).
## godot --headless --path . --script res://tools/qb_anim_check.gd -- [reps per pairing, default 4] [runs|scrambles|all] [noescort]

var qb_issues: int = 0
var counts: Dictionary = {}
var crowd: Dictionary = {"n": 0, "def_end": 0.0, "mates_end": 0.0, "mates_run": 0.0, "alone_mob": 0, "escort": 0, "blocks": 0.0, "ol_blocks": 0.0, "gap": 0.0, "lead": 0, "lead_peel": 0, "lead_end": 0.0}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var reps: int = int(args[0]) if args.size() > 0 else 4
	var mode: String = args[1] if args.size() > 1 else "all"
	if args.size() > 2 and args[2] == "noescort":
		PlayAnimator.escorts = false      # (compare with the old scramble: nobody blocks for him)
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var sc: Dictionary = pb.rules["scramble"]
	if mode != "runs":
		# every trigger scrambles: the animation is what is checked here, not the rate
		sc["p"] = {"pressure": 1.0, "covered": 1.0, "escape": 1.0}
		sc["p_min"] = 1.0
		sc["p_max"] = 1.0
		sc["spy_p"] = 1.0
	var gs := GameState.new()
	gs.start(teams["PHI"], teams["KC"], pb)      # (a mobile quarterback)
	var role: PlayerRole = RoleRegistry.create("LB", teams["KC"], "LB_M")
	gs.role = role
	var mids: Array = pb.motions.keys().filter(func(k): return not String(k).begins_with("_"))
	var pkgs: Array = pb.packages.keys().filter(func(k): return not String(k).begins_with("_"))
	for o in pb.offense:
		var play: Dictionary = pb.offense[o]
		var qb_run: bool = (play.get("tags", []) as Array).has("qb_run")
		var is_pass: bool = String(play["type"]) == "pass" and not bool(play.get("screen", false))
		if not ((qb_run and mode != "scrambles") or (is_pass and mode != "runs")):
			continue
		for d in pb.defense:
			var tries: int = reps * (6 if (qb_run and String(o) == "read_option") else 1) * (3 if is_pass else 1)
			var got: int = 0
			for r in tries:
				if got >= reps:
					break
				gs.ball_on = 40
				var plist: Array = play.get("personnel", ["11"])
				var pers: String = String(plist[randi() % plist.size()])
				var pkg: String = String(pkgs[randi() % pkgs.size()])
				if pers == "13" or pers == "22":
					pkg = "base"
				var ftab: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
				var form: String = String(ftab[randi() % ftab.size()]) if not ftab.is_empty() else "ace"
				var mo: String = "" if randf() < 0.35 else String(mids[randi() % mids.size()])
				var ctx: PlayContext = gs.resolver.build_context(teams["PHI"], teams["KC"], play, pb.defense[d], 0.0, pers, pkg, 0.0, form, "", mo)
				ctx.ball_on = 40
				var res: PlayResult = gs.execute(ctx)
				var qb_carry: bool = (res.outcome == "run" and res.carrier_slot == ctx.real_o("QB")) or res.scramble
				if not qb_carry or res.outcome == "penalty":
					continue
				got += 1
				var a: Dictionary = PlayAnimator.build(ctx, res, role)
				total_anims += 1
				var kind: String = ("scramble/" + res.scramble_kind) if res.scramble else String(o)
				counts[kind] = int(counts.get(kind, 0)) + 1
				_check(String(o), String(d), ctx, res, a)
				_qb_check(String(o), String(d), ctx, res, a)
	print("audited %d QB-carry animations: %s" % [total_anims, str(counts)])
	if int(crowd["n"]) > 0:
		var cn: float = float(crowd["n"])
		print("scramble crowd (%d): defenders within 3.5 yd at the end %.2f, teammates within 5 yd at the end %.2f, teammates within 5 yd mid-run %.2f,"
				% [crowd["n"], crowd["def_end"] / cn, crowd["mates_end"] / cn, crowd["mates_run"] / cn])
		print("      escorted (a teammate within 5 yd mid-run) %.0f%%, alone with a mob (0 teammates within 5, 4+ defenders within 3.5 at the end) %.0f%%"
				% [100.0 * float(crowd["escort"]) / cn, 100.0 * float(crowd["alone_mob"]) / cn])
		var byc: Dictionary = crowd.get("by", {})
		print("      the defenders on him at the end, per scramble: ", ", ".join(byc.keys().map(func(k): return "%s %.2f" % [k, float(byc[k]) / cn])))
		print("      led (a man out in front of him) %.0f%%, the lead peels onto a chaser %.0f%% of those, lead-to-QB at the end %.1f yd"
				% [100.0 * float(crowd["lead"]) / cn, 100.0 * float(crowd["lead_peel"]) / maxf(float(crowd["lead"]), 1.0), crowd["lead_end"] / maxf(float(crowd["lead"]), 1.0)])
		print("      escort blocks a scramble %.2f (by linemen %.2f), blocker-to-man gap at the end %.2f yd"
				% [crowd["blocks"] / cn, crowd["ol_blocks"] / cn, crowd["gap"] / maxf(float(crowd["blocks"]), 1.0)])
	if issues.is_empty():
		print("NO ISSUES")
	for cat in issues:
		print("[%d] %s" % [issues[cat]["count"], cat])
		print("      by play: ", issues[cat].get("by_play", {}))
		for ex in issues[cat]["examples"]:
			print("      e.g. ", ex)
	quit(0 if issues.is_empty() else 1)


func _first_after(caps: Array, t: float) -> String:
	for c in caps:
		if float(c[0]) >= t:
			return String(c[1])
	return ""


func _qb_check(o: String, d: String, ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var tag: String = "%s vs %s [%s %d%s%s] %s/%s" % [o, d, res.outcome, res.yards, (" " + res.scramble_kind) if res.scramble else "",
			" TD" if res.touchdown else "", ctx.formation, ctx.personnel]
	var tracks: Dictionary = a["tracks"]
	var caps: Array = a["callouts"]
	var dur: float = float(a["duration"])
	var qk: String = "o:QB"
	var qb: Player = ctx.off_team.player_at("QB")
	var log: String = " ".join(res.lines)
	var fumble: bool = res.lines.has("FUMBLE!")
	var slide: bool = res.lines.has("He slides before the hit.")
	var sideline: bool = res.lines.has("He gets out of bounds.")
	var pf: float = float(a.get("pre_frac", 0.0))

	# ---- captions against the log
	for c in caps:
		if String(c[1]).contains("handoff"):
			_flag("QB carry: a caption says handoff", "%s '%s'" % [tag, c[1]])
	var last: String = String(caps[caps.size() - 1][1]) if not caps.is_empty() else ""
	if not res.touchdown and not fumble:
		if slide and not last.contains("slides"):
			_flag("slide in the log, not in the final caption", "%s '%s'" % [tag, last])
		elif sideline and not last.contains("out of bounds"):
			_flag("sideline exit in the log, not in the final caption", "%s '%s'" % [tag, last])
		elif not slide and not sideline and res.tackler_slot != "":
			var tn: String = PlayAnimator._nm(ctx.def_team.player_at(res.tackler_slot))
			if not last.contains(tn):
				_flag("final caption does not name the logged tackler", "%s want %s, '%s'" % [tag, tn, last])
	var all_caps: String = " | ".join(caps.map(func(c): return String(c[1])))
	if res.scramble:
		if not all_caps.contains("scramble") and not all_caps.contains("tucks it") and not all_caps.contains("takes off"):
			_flag("scramble: no caption says he ran", "%s %s" % [tag, all_caps])
	else:
		var want: String = {"qb_sneak": "sneak", "qb_draw": "draw", "read_option": "keeps"}.get(o, "")
		if want != "" and not all_caps.to_lower().contains(want):
			_flag("designed QB run: the captions never say what the play is", "%s want '%s': %s" % [tag, want, all_caps])

	# ---- the ball is his from the snap (a pass play: from the drop) to the end
	var ball: Array = a["ball"]
	var t0: float = 0.25
	var worst: float = 0.0
	var tt: float = t0
	while tt <= 1.0 and not fumble:
		worst = maxf(worst, _pos(a, qk, tt).distance_to(PlayAnimator.sample(ball, pf + tt * (1.0 - pf))))
		tt += 0.02
	if worst > 1.3:
		_flag("ball leaves the quarterback on his own run", "%s worst %.1f yds" % [tag, worst])

	# ---- he never runs faster than he can
	var vq: float = PlayAnimator.speed_of(qb) * 1.12
	var qtr: Array = tracks[qk]
	for i in range(1, qtr.size()):
		var dt: float = (float(qtr[i][0]) - float(qtr[i - 1][0])) * dur
		if dt > 0.0 and float(qtr[i][0]) > pf and (qtr[i][1] as Vector2).distance_to(qtr[i - 1][1]) / dt > vq:
			_flag("QB runs faster than his speed", "%s %.1f yd/s (his limit %.1f) at t %.2f" % [tag, (qtr[i][1] as Vector2).distance_to(qtr[i - 1][1]) / dt, vq, float(qtr[i][0])])
			break

	# ---- broken tackles and missed spies: the man meets him; assists: at the tackle
	var misses: Array = res.broken.duplicate()
	for spy_m in ctx.matchups:
		if log.contains("the spy, miss") and spy_m.def_player != null and log.contains(spy_m.def_player.full_name + ", the spy"):
			misses.append(String(spy_m.def_slot))
	for s in misses:
		var dk: String = "d:" + String(s)
		if not tracks.has(dk):
			continue
		var close: float = 99.0
		tt = 0.1
		while tt <= 1.0:
			close = minf(close, _pos(a, dk, tt).distance_to(_pos(a, qk, tt)))
			tt += 0.02
		if close > 1.8:
			_flag("the log says he made a man miss, but they never meet", "%s %s closest %.1f" % [tag, dk, close])
	var bend: Vector2 = ball[ball.size() - 1][1]
	if not res.touchdown and not fumble:
		for s2 in res.assist_slots:
			var dk2: String = "d:" + String(s2)
			if tracks.has(dk2) and _pos(a, dk2, 1.0).distance_to(bend) > 3.0:
				_flag("assisting tackler is not at the tackle", "%s %s %.1f yds off" % [tag, dk2, _pos(a, dk2, 1.0).distance_to(bend)])

	var start: Vector2 = _pos(a, qk, 0.0)
	if not res.scramble:
		# ---- designed runs
		var back: float = 2.6 if o == "qb_draw" else 1.2
		tt = 0.0
		var min_x: float = start.x
		var max_y: float = 0.0
		while tt <= 1.0:
			var p: Vector2 = _pos(a, qk, tt)
			min_x = minf(min_x, p.x)
			max_y = maxf(max_y, absf(p.y))
			tt += 0.02
		back = maxf(back, start.x - float(res.yards) + 0.6)      # (a run stopped for a loss ends back there)
		if start.x - min_x > back:
			_flag("designed QB run: he drifts back first", "%s %.1f yds back (from x %.1f)" % [tag, start.x - min_x, start.x])
		if o == "qb_sneak" and max_y > 2.4:
			_flag("sneak: he leaves the A gaps", "%s |y| up to %.1f" % [tag, max_y])
		for m in ctx.matchups:
			var makes_play: bool = String(m.def_slot) == res.tackler_slot or res.assist_slots.has(String(m.def_slot)) or res.broken.has(String(m.def_slot))
			if o == "qb_sneak" or makes_play:
				continue      # (a sneak: the back pushes the pile; a man the log has making the play got by him)
			if m.kind == "rb_lead_block" and m.rolled and tracks.has("o:" + String(m.off_slot)) and tracks.has("d:" + String(m.def_slot)):
				var gap: float = 99.0
				tt = 0.3
				while tt <= 1.0:
					gap = minf(gap, _pos(a, "o:" + String(m.off_slot), tt).distance_to(_pos(a, "d:" + String(m.def_slot), tt)))
					tt += 0.02
				if gap > 2.0:
					_flag("lead block: the back never reaches his man", "%s %s -> %s closest %.1f" % [tag, m.off_slot, m.def_slot, gap])
		return

	# ---- scrambles
	var t_tuck: float = float(a.get("t_tuck", -1.0))      # raw animation time he takes off
	if t_tuck < 0.0:
		_flag("scramble: the animation has no tuck time", tag)
		return
	var tuck_p: float = (t_tuck - pf) / maxf(1.0 - pf, 0.01)
	# the crowd around him (a measure, not a check): defenders on him at the end, his own men near him at the end and mid-run
	var q_end: Vector2 = _pos(a, qk, 1.0)
	var t_mid: float = lerpf(tuck_p, 1.0, 0.6)
	var q_mid: Vector2 = _pos(a, qk, t_mid)
	var n_def: int = 0
	var n_mate: int = 0
	var n_mid: int = 0
	for ck in tracks:
		var cks: String = String(ck)
		if cks.begins_with("d:") and _pos(a, cks, 1.0).distance_to(q_end) <= 3.5:
			n_def += 1
			var sl3: String = cks.substr(2)
			var cat3: String = "free"
			if sl3 == res.tackler_slot:
				cat3 = "tackler"
			elif res.assist_slots.has(sl3):
				cat3 = "assist"
			elif (a.get("escort_defs", []) as Array).has(sl3):
				cat3 = "blocked"
			elif res.broken.has(sl3) or (a.get("misses", []) as Array).has(cks) or sl3 == res.scramble_spy:
				cat3 = "missed/spy"
			var by: Dictionary = crowd.get("by", {})
			by[cat3] = int(by.get(cat3, 0)) + 1
			crowd["by"] = by
		elif cks.begins_with("o:") and cks != qk:
			if _pos(a, cks, 1.0).distance_to(q_end) <= 5.0:
				n_mate += 1
			if _pos(a, cks, t_mid).distance_to(q_mid) <= 5.0:
				n_mid += 1
	crowd["n"] = int(crowd["n"]) + 1
	crowd["def_end"] = float(crowd["def_end"]) + n_def
	crowd["mates_end"] = float(crowd["mates_end"]) + n_mate
	crowd["mates_run"] = float(crowd["mates_run"]) + n_mid
	if n_mid > 0:
		crowd["escort"] = int(crowd["escort"]) + 1
	if n_mate == 0 and n_def >= 4:
		crowd["alone_mob"] = int(crowd["alone_mob"]) + 1
	# the man leading him: in front of him through the run, and by him (or on his man) at the end
	var lead: String = String(a.get("escort_lead", ""))
	if lead != "":
		crowd["lead"] = int(crowd["lead"]) + 1
		if (a.get("escort_offs", []) as Array).has(lead):
			crowd["lead_peel"] = int(crowd["lead_peel"]) + 1
		var l_end: float = _pos(a, "o:" + lead, 1.0).distance_to(q_end)
		crowd["lead_end"] = float(crowd["lead_end"]) + l_end
		var t_lj: float = (float(a.get("escort_lead_t", 0.0)) - pf) / maxf(1.0 - pf, 0.01)
		var tk_key2: String = String(a.get("tackler", ""))
		if tk_key2 != "" and tracks.has(tk_key2):
			tt = t_lj
			while tt <= 1.0:
				if _pos(a, "o:" + lead, tt).distance_to(_pos(a, tk_key2, tt)) < 0.8:
					_flag("scramble lead: the tackler runs through the man leading him", "%s %s / %s at %.2f" % [tag, lead, tk_key2, tt])
					break
				tt += 0.02
	# every escort block: the blocker really gets to his man and is still on him at the end
	var e_offs: Array = a.get("escort_offs", [])
	var e_defs: Array = a.get("escort_defs", [])
	crowd["blocks"] = float(crowd["blocks"]) + e_defs.size()
	for ei in e_defs.size():
		if ["LT", "LG", "C", "RG", "RT"].has(String(e_offs[ei])):
			crowd["ol_blocks"] = float(crowd["ol_blocks"]) + 1.0
		var eg: float = _pos(a, "o:" + String(e_offs[ei]), 1.0).distance_to(_pos(a, "d:" + String(e_defs[ei]), 1.0))
		crowd["gap"] = float(crowd["gap"]) + eg
		if eg > 1.8:
			_flag("scramble escort: the blocker is not on his man at the end", "%s %s on %s %.1f yds apart" % [tag, e_offs[ei], e_defs[ei], eg])
	tt = 0.0
	var crossed: bool = false
	while tt <= 1.0:
		var p2: Vector2 = _pos(a, qk, tt)
		if tt < tuck_p - 0.01 and p2.x > -1.0:
			_flag("scramble: he is past the line before he tucks it", "%s x %.1f at %.2f (tuck %.2f)" % [tag, p2.x, tt, tuck_p])
			break
		if not crossed and p2.x >= 0.0 and tt > tuck_p:
			crossed = true
			if res.scramble_kind != "covered" and absf(p2.y) < 3.0:
				_flag("scramble: he crosses the line inside the tackle box", "%s y %.1f" % [tag, p2.y])
		tt += 0.02
	if res.scramble_kind == "escape":
		for em in ctx.matchups:
			if em.kind == "qb_escape" and em.won:
				var bk: String = "d:" + String(em.def_slot)
				var cl: float = 99.0
				tt = maxf(tuck_p - 0.15, 0.0)
				while tt <= minf(tuck_p + 0.3, 1.0):
					cl = minf(cl, _pos(a, bk, tt).distance_to(_pos(a, qk, tt)))
					tt += 0.01
				if cl > 2.0:
					_flag("escape: the unblocked blitzer never gets to him", "%s %s closest %.1f" % [tag, bk, cl])
	if sideline and absf(_pos(a, qk, 1.0).y) < 23.0:
		_flag("sideline exit: he ends inside the field", "%s y %.1f" % [tag, _pos(a, qk, 1.0).y])
	# nobody in coverage runs away from him after the tuck; receivers stop their routes
	var t_late: float = minf(tuck_p + 0.25, 1.0)
	for m in ctx.matchups:
		if m.role != "route":
			continue
		var dk3: String = "d:" + String(m.def_slot)
		var blocked: bool = (a.get("escort_defs", []) as Array).has(String(m.def_slot))      # (held by a man escorting him: not running away)
		if tracks.has(dk3) and not blocked and String(a.get("tackler", "")) != dk3 and not (a.get("misses", []) as Array).has(dk3) and not (a["down"] as Dictionary).has(dk3):
			var d_tuck: float = _pos(a, dk3, t_late).distance_to(_pos(a, qk, t_late))
			var d_end: float = _pos(a, dk3, 1.0).distance_to(_pos(a, qk, 1.0))
			if d_end > d_tuck + 2.0 and d_end > 6.0:
				_flag("scramble: a coverage man runs away from the QB", "%s %s %.1f -> %.1f yds" % [tag, dk3, d_tuck, d_end])
		var ok3: String = "o:" + String(m.off_slot)
		if tracks.has(ok3) and not (a.get("escort_offs", []) as Array).has(String(m.off_slot)) and String(a.get("escort_lead", "")) != String(m.off_slot):      # (an escort runs to a block, not a route)
			var gone: float = _pos(a, ok3, 1.0).x - _pos(a, ok3, t_late).x
			if gone > 7.0:
				_flag("scramble: a receiver keeps running his route deep", "%s %s %.1f yds further" % [tag, ok3, gone])
