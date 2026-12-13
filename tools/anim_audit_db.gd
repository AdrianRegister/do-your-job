extends SceneTree
## Animation audit for the defensive backs (safeties and corners): plays real AI games and checks every animation for
## illogical movement: a back running across the field to get into position, chasers who hover near the carrier without closing
## while he goes upfield, a back who gets to the carrier first but is not part of the tackle, a dominant rep that never shows.
## godot --headless --path . --script res://tools/anim_audit_db.gd -- [games per team per slot]

var issues: Dictionary = {}
var plays: int = 0
var db_plays: int = 0


func _flag(cat: String, ex: String) -> void:
	if not issues.has(cat):
		issues[cat] = {"count": 0, "examples": []}
	issues[cat]["count"] += 1
	if (issues[cat]["examples"] as Array).size() < 4:
		issues[cat]["examples"].append(ex)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var per: int = int(args[0]) if args.size() > 0 else 2
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for slot in ["S_F", "S_S", "CB_L", "CB_R"]:
		var grp: String = "S" if slot.begins_with("S_") else "CB"
		for i in ids.size():
			for g in per:
				var oid: String = ids[(i + 1 + g) % ids.size()]
				if oid == ids[i]:
					oid = ids[(i + 2 + g) % ids.size()]
				var gs := GameState.new()
				gs.start(teams[ids[i]], teams[oid], pb)
				var role: PlayerRole = RoleRegistry.create(grp, teams[ids[i]], slot)
				gs.role = role
				var guard: int = 0
				while not gs.game_over and guard < 500:
					guard += 1
					var ctx: PlayContext = gs.prepare_play()
					var res: PlayResult = gs.execute(ctx)
					if ctx.kind == "scrimmage" and res.outcome != "penalty" and not res.matchups.is_empty():
						var a: Dictionary = PlayAnimator.build(ctx, res, role)
						plays += 1
						_check(ctx, res, a)
					gs.apply_result(ctx, res)
	print("plays animated: %d, with a back in the play: %d" % [plays, db_plays])
	if issues.is_empty():
		print("NO ISSUES")
	var cats: Array = issues.keys()
	cats.sort()
	for c in cats:
		print("[%d] %s" % [issues[c]["count"], c])
		for ex in issues[c]["examples"]:
			print("      e.g. ", ex)
	quit()


func _lab(k: String) -> String:
	return "S" if k.begins_with("d:S_") else "CB"


func _pos(a: Dictionary, key: String, t: float) -> Vector2:
	var pf: float = float(a.get("pre_frac", 0.0))
	return PlayAnimator.sample(a["tracks"][key], pf + t * (1.0 - pf))


func _check(ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var tracks: Dictionary = a["tracks"]
	var dur: float = float(a["duration"])
	var sec: float = dur * (1.0 - float(a.get("pre_frac", 0.0)))      # seconds per unit of play time
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	var tag: String = "%s vs %s [%s %d%s]" % [String(ctx.off_call.get("name", "?")), String(ctx.def_call.get("name", "?")), res.outcome, res.yards, " TD" if res.touchdown else ""]
	var dbs: Array = []
	for k in tracks:
		var ks: String = String(k)
		if ks.begins_with("d:S_") or ks.begins_with("d:CB_"):
			dbs.append(ks)
	if dbs.is_empty():
		return
	db_plays += 1
	var t_cat: float = float(a.get("t_catch", 0.0))

	# ---- 0. erratic motion: sharp heading reversals and speed spikes (seconds are real play seconds)
	for k in dbs:
		var ks2: String = String(k)
		var steps: int = 40
		var prev: Vector2 = _pos(a, k, 0.0)
		var prev_dir: Vector2 = Vector2.ZERO
		var reversals: int = 0
		var max_v: float = 0.0
		var dt: float = sec / float(steps)
		for i in range(1, steps + 1):
			var cur: Vector2 = _pos(a, k, float(i) / float(steps))
			var dv: Vector2 = cur - prev
			var v: float = dv.length() / dt
			max_v = maxf(max_v, v)
			if dv.length() > 0.12:
				var dir: Vector2 = dv.normalized()
				if prev_dir != Vector2.ZERO and dir.dot(prev_dir) < 0.0:
					reversals += 1
				prev_dir = dir
			prev = cur
		if reversals >= 3:
			_flag("%s: changes direction sharply %d+ times (erratic)" % [_lab(k), 3], "%s %s: %d sharp turns" % [tag, ks2, reversals])
		if max_v > 13.0:
			_flag("%s: speed spike above 13 yds/s (slide)" % _lab(k), "%s %s: %.1f yds/s" % [tag, ks2, max_v])

	# ---- 1. a back runs across the field: the lateral run before the ball is thrown or handed off, the distance to the man he is
	# assigned to at the snap, and the whole play
	var t_early: float = minf(1.5 / maxf(sec, 0.1), 1.0)
	var kind: String = "pass" if not is_run else "run"
	for k in dbs:
		var p0: Vector2 = _pos(a, k, 0.0)
		var early: float = absf(_pos(a, k, t_early).y - p0.y)
		if early > 20.0:
			_flag("%s: runs 20+ yards sideways in the first 1.5 s (%s)" % [_lab(k), kind], "%s %s: %.1f yds lateral in 1.5 s, from %s to %s" % [tag, k, early, str(p0), str(_pos(a, k, t_early))])
		elif early > 14.0:
			_flag("%s: runs 14-20 yards sideways in the first 1.5 s (%s)" % [_lab(k), kind], "%s %s: %.1f yds lateral in 1.5 s, from %s to %s" % [tag, k, early, str(p0), str(_pos(a, k, t_early))])
	for m in ctx.matchups:
		if not m.rolled or not (m.role == "route" or m.role == "route_rep" or m.role == "help"):
			continue
		var dk: String = "d:" + String(m.def_slot)
		var ok: String = "o:" + String(m.off_slot)
		if not tracks.has(dk) or not tracks.has(ok) or not (dk.begins_with("d:S_") or dk.begins_with("d:CB_")):
			continue
		var gap0: float = absf(_pos(a, dk, 0.0).y - _pos(a, ok, 0.0).y)
		if gap0 > 18.0:
			_flag("%s: assigned (%s) to a receiver %.0f+ yards across the field at the snap" % [_lab(dk), m.role, 18.0], "%s %s on %s: %.1f yds apart laterally at the snap" % [tag, dk, ok, gap0])

	# ---- 2/3/4: the carrier (a run, or the receiver after the catch)
	var ckey: String = ""
	var t_from: float = 0.0
	if is_run and res.outcome == "run":
		ckey = "o:" + (res.carrier_slot if res.carrier_slot != "" else "RB")
	elif res.outcome == "complete":
		ckey = "o:" + res.target_slot
		t_from = t_cat
	if ckey == "" or not tracks.has(ckey) or res.touchdown or String(a.get("tackler", "")) == "":
		return
	var tk: String = String(a.get("tackler", ""))
	if tk != "" and tracks.has(tk):
		var mind: float = 99.0
		var tq: float = t_from
		while tq <= 1.0:
			mind = minf(mind, _pos(a, tk, tq).distance_to(_pos(a, ckey, tq)))
			tq += 0.01
		if mind > 2.5:
			_flag("the credited tackler never gets within 2.5 yds of the carrier", "%s %s: closest %.1f yds" % [tag, tk, mind])
	var assists: Array = []
	for s in res.assist_slots:
		assists.append("d:" + String(s))
	var t_tk: float = 1.0
	if tk != "" and tracks.has(tk):
		var tt: float = t_from
		while tt <= 1.0:
			if _pos(a, tk, tt).distance_to(_pos(a, ckey, tt)) < 1.8:
				t_tk = tt
				break
			tt += 0.005
	var carrier_end: Vector2 = _pos(a, ckey, 1.0)
	for k in dbs:
		if k == tk or assists.has(k):
			continue
		var down_t: float = float((a["down"] as Dictionary).get(k, 9.0))
		# hovering: near the carrier, never closing, while he goes upfield
		var win_start: float = -1.0
		var best_win: float = 0.0
		var best_prog: float = 0.0
		var t2: float = t_from
		var touched: bool = false
		var first_touch: float = -1.0
		while t2 <= t_tk:
			if t2 >= down_t:
				break
			var d: float = _pos(a, k, t2).distance_to(_pos(a, ckey, t2))
			if d < 1.6:
				touched = true
				if first_touch < 0.0:
					first_touch = t2
			if d >= 1.6 and d <= 5.5:
				if win_start < 0.0:
					win_start = t2
				var prog: float = _pos(a, ckey, t2).x - _pos(a, ckey, win_start).x
				if (t2 - win_start) * sec > best_win:
					best_win = (t2 - win_start) * sec
					best_prog = prog
			else:
				win_start = -1.0
			t2 += 0.01
		if best_win >= 1.2 and best_prog >= 5.0 and not touched:
			_flag("%s hovers within 5 yds of the carrier for 1.2+ s while he goes upfield (never closes)" % (_lab(k)), "%s %s: %.1f s, carrier +%.1f yds, tackler %s" % [tag, k, best_win, best_prog, tk])
		# gets to the carrier first (or at least in contact), the carrier goes on, somebody else makes the stop
		if touched and first_touch >= 0.0 and (t_tk - first_touch) * sec > 0.6 and _pos(a, ckey, t_tk).x - _pos(a, ckey, first_touch).x >= 3.0:
			var dom_rep: bool = _has_dom(ctx, String(k).substr(2))
			_flag("%s reaches the carrier first, he keeps going 3+ yds, someone else is credited%s" % [_lab(k), " (the back's own rep was DOMINANT)" if dom_rep else ""], "%s %s touches at t=%.2f, tackle at t=%.2f (%.1f s, +%.1f yds), tackler %s" % [tag, k, first_touch, t_tk, (t_tk - first_touch) * sec, _pos(a, ckey, t_tk).x - _pos(a, ckey, first_touch).x, tk])
		# a dominant rep with no part in the tackle
		if _has_dom(ctx, String(k).substr(2)) and not res.touchdown and _pos(a, k, 1.0).distance_to(carrier_end) > 4.0 and not touched:
			_flag("%s won a chase/tackle rep DOMINANTLY and is nowhere near the tackle" % (_lab(k)), "%s %s ends %.1f yds from the carrier, tackler %s" % [tag, k, _pos(a, k, 1.0).distance_to(carrier_end), tk])


## Did this defender win a pursuit / carry / yac rep dominantly (the matchup's grade is the offense's: "BEATEN BADLY" = he won big)?
func _has_dom(ctx: PlayContext, slot: String) -> bool:
	for m in ctx.matchups:
		if m.rolled and String(m.def_slot) == slot and (m.role == "pursuit" or m.role == "carry" or m.role == "yac") and not m.won and m.grade == "BEATEN BADLY":
			return true
	return false
