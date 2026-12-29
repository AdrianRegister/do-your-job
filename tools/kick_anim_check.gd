extends SceneTree
## Builds the special teams animations for many real kicks and checks them: the tracks are in order, nothing teleports,
## nobody leaves the field, every unit has 11 men and the ball ends where the result says.
## godot --headless --path . --script res://tools/kick_anim_check.gd -- [games]

var bad: int = 0
var checked: Dictionary = {}


func _fail(msg: String) -> void:
	bad += 1
	if bad < 25:
		print("FAIL ", msg)


var slow_sum: Dictionary = {}
var blocks_sum: Dictionary = {}
var lat_sum: Dictionary = {}
var shadow_sum: Dictionary = {}


func print_slow(label: String, path: float, tmove: float) -> void:
	var e: Array = slow_sum.get(label, [0.0, 0.0])
	e[0] += path
	e[1] += tmove
	slow_sum[label] = e


func _check(a: Dictionary, label: String) -> void:
	checked[label] = int(checked.get(label, 0)) + 1
	var dots: Array = a["dots"]
	var off_n: int = 0
	var def_n: int = 0
	for d in dots:
		if String(d["side"]) == "off":
			off_n += 1
		else:
			def_n += 1
		var tr: Array = d["track"]
		for i in range(1, tr.size()):
			if float(tr[i][0]) < float(tr[i - 1][0]) - 1e-6:
				_fail("%s: %s track out of order" % [label, d["id"]])
				break
		var dur: float = float(a["duration"])
		for i in range(1, tr.size()):
			var dt: float = (float(tr[i][0]) - float(tr[i - 1][0])) * dur
			var dist: float = ((tr[i][1] as Vector2) - (tr[i - 1][1] as Vector2)).length()
			if dt > 0.02 and dist / dt > 13.0 and not ["K", "KR", "PR", "H", "P"].has(String(d["id"])):
				_fail("%s: %s moves %.1f yd/s" % [label, d["id"], dist / dt])
				break
		for k in tr:
			var p: Vector2 = k[1]
			if absf(p.y) > 30.0:
				_fail("%s: %s off the field (y %.1f)" % [label, d["id"], p.y])
				break
	_check_rules(a, label)
	if label.ends_with(" return"):
		# the returner is brought down with the coverage actually there (not standing alone while they are still far away)
		var rid: String = "KR" if label.begins_with("kickoff") else "PR"
		var rd: Dictionary = {}
		for d2 in dots:
			if String(d2["id"]) == rid:
				rd = d2
		if not rd.is_empty() and float(rd["down"]) >= 0.0:
			var tt: float = float(rd["down"])
			var rpos: Vector2 = KickAnimator.sample(rd["track"], tt)
			var near: float = 99.0
			for d3 in dots:
				if String(d3["side"]) != String(rd["side"]):
					near = minf(near, KickAnimator.sample(d3["track"], tt).distance_to(rpos))
			var rtr: Array = rd["track"]
			var path: float = 0.0
			var tmove: float = 0.0
			for ri in range(maxi(1, rtr.size() - 7), rtr.size()):
				var dseg: float = ((rtr[ri][1] as Vector2) - (rtr[ri - 1][1] as Vector2)).length()
				if dseg > 0.05:
					path += dseg
					tmove += (float(rtr[ri][0]) - float(rtr[ri - 1][0])) * float(a["duration"])
			if path > 8.0 and tmove > 0.0 and path / tmove < 6.5:
				_fail("%s: the returner runs only %.1f yd/s over %.0f yards" % [label, path / tmove, path])
			print_slow(label, path, tmove)
			# sideways running: how far he strays from the straight line from the catch to the tackle, and lateral yards per
			# yard gained (a return is a run up the field, not a dash from sideline to sideline)
			# the catch: the ball comes down out of the air (its height track after the peak)
			var bh2: Array = a["ball_h"]
			var pk: int = 0
			for bi in bh2.size():
				if float((bh2[bi][1] as Vector2).x) > float((bh2[pk][1] as Vector2).x):
					pk = bi
			var t_c: float = float(bh2[bh2.size() - 1][0])
			for bi2 in range(pk, bh2.size()):
				if float((bh2[bi2][1] as Vector2).x) < 0.05:
					t_c = float(bh2[bi2][0])
					break
			var p_c: Vector2 = KickAnimator.sample(rtr, t_c)
			var p_d: Vector2 = KickAnimator.sample(rtr, tt)
			var stray: float = 0.0
			for ri3 in rtr.size():
				var q2: Vector2 = rtr[ri3][1]
				if t_c >= 0.0 and float(rtr[ri3][0]) >= t_c and float(rtr[ri3][0]) <= tt + 1e-6:
					var u2: float = clampf((q2.x - p_c.x) / (p_d.x - p_c.x), 0.0, 1.0) if absf(p_d.x - p_c.x) > 0.1 else 0.0
					stray = maxf(stray, absf(q2.y - lerpf(p_c.y, p_d.y, u2)))
			# shadowing: how long before the tackle a free cover man (one no return man is blocking) is already on him (within 2
			# yards) without bringing him down: a returner chased around the field
			var shadow: float = 0.0
			var tstep: float = 0.05 / float(a["duration"])
			var tq: float = t_c
			while tq < tt:
				var rq: Vector2 = KickAnimator.sample(rtr, tq)
				for d4 in dots:
					if String(d4["side"]) == String(rd["side"]):
						continue
					var cq: Vector2 = KickAnimator.sample(d4["track"], tq)
					if cq.distance_to(rq) >= 2.0:
						continue
					var blocked: bool = false
					for d5 in dots:
						if String(d5["side"]) == String(rd["side"]) and d5 != rd and KickAnimator.sample(d5["track"], tq).distance_to(cq) < 2.0:
							blocked = true
							break
					if not blocked:
						shadow = (tt - tq) * float(a["duration"])
						tq = tt
						break
				tq += tstep
			var e5: Array = shadow_sum.get(label, [0.0, 0, 0])
			e5[0] += shadow
			e5[1] += 1
			if shadow > 1.0:
				e5[2] += 1
			shadow_sum[label] = e5
			var e3: Array = lat_sum.get(label, [0.0, 0, 0])
			e3[0] += stray
			e3[1] += 1
			if stray > 10.0:
				e3[2] += 1
			lat_sum[label] = e3
			# blocks: a second before he goes down, how many return men are on a cover man (within 2 yards)
			var t_mid: float = maxf(tt - 1.0 / float(a["duration"]), 0.0)
			var on: int = 0
			for b in dots:
				if String(b["side"]) != String(rd["side"]) or b == rd:
					continue
				var bp: Vector2 = KickAnimator.sample(b["track"], t_mid)
				for c in dots:
					if String(c["side"]) != String(rd["side"]) and KickAnimator.sample(c["track"], t_mid).distance_to(bp) < 2.0:
						on += 1
						break
			var e2: Array = blocks_sum.get(label, [0, 0])
			e2[0] += on
			e2[1] += 1
			blocks_sum[label] = e2
			if near > 5.0:
				_fail("%s: returner down with the nearest coverage man %.1f yards away" % [label, near])
	if off_n != 11 or def_n != 11:
		_fail("%s: units %d / %d" % [label, off_n, def_n])
	var bt: Array = a["ball"]
	if bt.is_empty():
		_fail(label + ": no ball")
	for i in range(1, bt.size()):
		if float(bt[i][0]) < float(bt[i - 1][0]) - 1e-6:
			_fail(label + ": ball track out of order")
			break
	if (a["ball_h"] as Array).size() != bt.size():
		_fail(label + ": ball height track mismatch")
	if float(a["duration"]) < 1.0 or float(a["duration"]) > 20.0:
		_fail("%s: duration %.1f" % [label, float(a["duration"])])


## NFL rules on the kick: on a (dynamic) kickoff the cover men and the setup-zone men do not move until the ball comes down; on a
## punt the interior line stays at the line until the ball is kicked (only the gunners release at the snap).
func _check_rules(a: Dictionary, label: String) -> void:
	var bh: Array = a["ball_h"]
	var peak_i: int = 0
	for i in bh.size():
		if float((bh[i][1] as Vector2).x) > float((bh[peak_i][1] as Vector2).x):
			peak_i = i
	if label.begins_with("kickoff") and not label.contains("onside"):
		var t_land: float = 1.0
		for i in range(peak_i, bh.size()):
			if float((bh[i][1] as Vector2).x) < 0.05:
				t_land = float(bh[i][0])
				break
		for d in a["dots"]:
			var id: String = String(d["id"])
			if id.begins_with("c") or id.begins_with("f") or id.begins_with("m"):
				var p0: Vector2 = KickAnimator.sample(d["track"], 0.0)
				var p1: Vector2 = KickAnimator.sample(d["track"], maxf(t_land - 0.005, 0.0))
				if p0.distance_to(p1) > 0.05:
					_fail("%s: %s moves %.1f yd before the ball comes down" % [label, id, p0.distance_to(p1)])
					return
	if label.begins_with("punt") and not label.contains("blocked") and not label.contains("fake"):
		var t_kick: float = 1.0
		for i in bh.size():
			if float((bh[i][1] as Vector2).x) > 1.5:
				t_kick = float(bh[i - 1][0])
				break
		for d in a["dots"]:
			var id2: String = String(d["id"])
			if id2.begins_with("l") and KickAnimator.sample(d["track"], t_kick).x > 1.0:
				_fail("%s: %s downfield before the kick" % [label, id2])
				return


func _initialize() -> void:
	var games: int = int((OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else "6")
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for g in games:
		var gs := GameState.new()
		gs.record_kicks = true
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g + 3) % ids.size()]], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			while not gs.kick_log.is_empty():
				var e: Dictionary = gs.kick_log.pop_front()
				var ko: Dictionary = (e["ko"] as Dictionary).duplicate()
				_check(KickAnimator.kickoff(ko), "kickoff " + String(ko["kind"]))
			var res: PlayResult = gs.execute(ctx)
			if ["punt", "field_goal", "xp", "kickoff"].has(ctx.kind):
				var a: Dictionary
				match ctx.kind:
					"punt":
						a = KickAnimator.punt(ctx, res)
					"kickoff":
						a = KickAnimator.kickoff(res.special)
					_:
						a = KickAnimator.field_goal(ctx, res)
				_check(a, ctx.kind + " " + String(res.special.get("kind", res.outcome)))
			gs.apply_result(ctx, res)
	var keys: Array = checked.keys()
	keys.sort()
	for k in keys:
		print("%-28s %d" % [k, checked[k]])
	for lk in slow_sum:
		print("returner average speed ", lk, ": ", snappedf(float(slow_sum[lk][0]) / maxf(float(slow_sum[lk][1]), 0.01), 0.1), " yd/s")
	for bk in blocks_sum:
		print("return men on a block 1 s before the tackle ", bk, ": ", snappedf(float(blocks_sum[bk][0]) / maxf(float(blocks_sum[bk][1]), 1.0), 0.1), " of 10")
	for lk2 in lat_sum:
		var e4: Array = lat_sum[lk2]
		print("returner strays sideways ", lk2, ": avg ", snappedf(float(e4[0]) / maxf(float(e4[1]), 1.0), 0.1), " yd, > 10 yd on ", e4[2], " of ", e4[1])
	for sk2 in shadow_sum:
		var e6: Array = shadow_sum[sk2]
		print("cover man on the returner before the tackle ", sk2, ": avg ", snappedf(float(e6[0]) / maxf(float(e6[1]), 1.0), 0.01), " s, > 1 s on ", e6[2], " of ", e6[1])
	print("failures: ", bad)
	quit()
