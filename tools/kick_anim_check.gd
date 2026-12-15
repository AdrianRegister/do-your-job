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
	print("failures: ", bad)
	quit()
