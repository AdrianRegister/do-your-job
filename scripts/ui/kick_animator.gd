class_name KickAnimator
extends RefCounted
## The special teams snaps (kickoff, punt, field goal / extra point) as animations: both units on the field, the ball
## in the air (a height track the field view draws as a shadow and a bigger ball) and the result of the kick.
##
## Same play-space as PlayAnimator: x = yards downfield from the spot of the kick toward the RECEIVING team's goal, y = lateral.
## Everything is built in seconds and turned into 0..1 at the end (_finish). Dots: {side: "off" (kicking team) | "def" (receiving
## team), label, track: [[t, Vector2]], down: t or -1, id}.

const RUN: float = 9.2          # yards per second for a man running flat out
const COVER: float = 11.5       # a coverage man (a gunner or a kickoff cover man) running down the field to the ball
const GREY: Color = Color(1, 1, 1)
const C_GOOD: Color = Color(0.55, 0.95, 0.6)
const C_BAD: Color = Color(1.0, 0.5, 0.5)
const C_GOLD: Color = Color(1.0, 0.84, 0.3)
const C_FLAG: Color = Color(1.0, 0.9, 0.2)


# ------------------------------------------------------------------ helpers

static func _dot(id: String, side: String, label: String, pos: Vector2) -> Dictionary:
	return {"id": id, "side": side, "label": label, "track": [[0.0, pos]], "down": -1.0}


static func _last(d: Dictionary) -> Array:
	return (d["track"] as Array)[(d["track"] as Array).size() - 1]


static func _at(d: Dictionary) -> Vector2:
	return _last(d)[1]


## Moves a man toward `goal` at `speed` from his last keyframe until time `sec` (he stops short if it is too far).
static func _go(d: Dictionary, sec: float, goal: Vector2, speed: float = RUN) -> void:
	var last: Array = _last(d)
	var p: Vector2 = last[1]
	var dt: float = maxf(sec - float(last[0]), 0.0)
	(d["track"] as Array).append([maxf(sec, float(last[0]) + 0.001), p + (goal - p).limit_length(speed * dt)])


static func _put(d: Dictionary, sec: float, pos: Vector2) -> void:
	(d["track"] as Array).append([maxf(sec, float(_last(d)[0]) + 0.001), pos])


static func _hold(d: Dictionary, sec: float) -> void:
	_put(d, sec, _at(d))


static func _blank() -> Dictionary:
	return {"tracks": {}, "ball": [], "ball_h": [], "dots": [], "duration": 4.0, "callouts": [], "down": {}, "flag": [], "focus": ""}


static func _ball(a: Dictionary, sec: float, pos: Vector2, h: float = 0.0) -> void:
	(a["ball"] as Array).append([sec, pos])
	(a["ball_h"] as Array).append([sec, Vector2(h, 0.0)])


## The ball flies from where it is to `p1` between two times: a parabola of the given peak height.
static func _arc(a: Dictionary, s0: float, s1: float, p1: Vector2, peak: float, n: int = 12) -> void:
	var p0: Vector2 = (a["ball"] as Array)[(a["ball"] as Array).size() - 1][1]
	for i in range(1, n + 1):
		var u: float = float(i) / float(n)
		_ball(a, s0 + (s1 - s0) * u, p0.lerp(p1, u), 4.0 * peak * u * (1.0 - u))


static func _say(a: Dictionary, sec: float, text: String, col: Color = GREY) -> void:
	(a["callouts"] as Array).append([sec, text, col])


## Seconds to 0..1 on every track, the ball, the captions and the markers.
static func _finish(a: Dictionary, dur: float) -> Dictionary:
	a["duration"] = dur
	var norm := func(tr: Array) -> Array:
		var out: Array = []
		for k in tr:
			out.append([clampf(float(k[0]) / dur, 0.0, 1.0), k[1]])
		return out
	a["ball"] = norm.call(a["ball"])
	a["ball_h"] = norm.call(a["ball_h"])
	for d in a["dots"]:
		d["track"] = norm.call(d["track"])
		if float(d["down"]) >= 0.0:
			d["down"] = clampf(float(d["down"]) / dur, 0.0, 1.0)
	for c in a["callouts"]:
		c[0] = clampf(float(c[0]) / dur, 0.0, 1.0)
	if not (a["flag"] as Array).is_empty():
		a["flag"][0] = clampf(float(a["flag"][0]) / dur, 0.0, 1.0)
	return a


static func _by_id(dots: Array) -> Dictionary:
	var m: Dictionary = {}
	for d in dots:
		m[String(d["id"])] = d
	return m


## The route a runner takes from `from` to `to_x` (a few cuts), as [sec, pos] keyframes starting at `s0`, at about `RUN`.
static func _run_path(d: Dictionary, s0: float, to_x: float, seed_i: int, min_secs: float = 0.0) -> float:
	var p0: Vector2 = _at(d)
	var dist: float = absf(to_x - p0.x)
	var secs: float = maxf(maxf(dist / 9.0, 0.7), min_secs)
	var steps: int = 7
	var amp: float = clampf(dist * 0.07, 0.3, 2.5)      # a direct line up the field with one gentle bend (no weaving)
	var sgn: float = 1.0 if seed_i % 2 == 0 else -1.0
	if absf(float(_last(d)[0]) - s0) > 0.001:
		_put(d, s0, p0)
	for i in range(1, steps + 1):
		var u: float = float(i) / float(steps)
		var y: float = clampf(p0.y + sgn * amp * sin(u * PI), -22.0, 22.0)
		_put(d, s0 + secs * u, Vector2(lerpf(p0.x, to_x, u), y))
	return s0 + secs


# ------------------------------------------------------------------ formations (also the pre-snap picture)

## Seconds until the nearest of these men could get to the spot `at` running flat out, from where they are now: a return is not
## over (the returner is not brought down) before the coverage can actually get there.
static func _arrival(by: Dictionary, ids: Array, at: Vector2) -> float:
	var best: float = 99.0
	for id in ids:
		best = minf(best, _at(by[id]).distance_to(at) / COVER)
	return best


static func kickoff_formation() -> Array:
	var out: Array = [_dot("K", "off", "K", Vector2(-6.0, 0.0))]
	var ys: Array = [-27.0, -21.0, -15.0, -9.0, -4.0, 4.0, 9.0, 15.0, 21.0, 27.0]
	for i in ys.size():
		out.append(_dot("c%d" % i, "off", "K", Vector2(-1.0, float(ys[i]))))
	var front: Array = [-20.0, -10.0, 0.0, 10.0, 20.0]
	for i in front.size():
		out.append(_dot("f%d" % i, "def", "R", Vector2(25.0, float(front[i]))))
	var mid: Array = [-18.0, -6.0, 6.0, 18.0]
	for i in mid.size():
		out.append(_dot("m%d" % i, "def", "R", Vector2(40.0, float(mid[i]))))
	out.append(_dot("KR", "def", "KR", Vector2(60.0, 0.0)))
	out.append(_dot("KR2", "def", "KR", Vector2(58.0, 13.0)))
	return out


static func punt_formation() -> Array:
	var out: Array = []
	var ys: Array = [-8.5, -5.7, -2.8, 0.0, 2.8, 5.7, 8.5]
	for i in ys.size():
		out.append(_dot("l%d" % i, "off", "LS" if i == 3 else "OL", Vector2(0.0, float(ys[i]))))
	out.append(_dot("g0", "off", "G", Vector2(0.0, -26.0)))
	out.append(_dot("g1", "off", "G", Vector2(0.0, 26.0)))
	out.append(_dot("PP", "off", "PP", Vector2(-4.5, -2.0)))
	out.append(_dot("P", "off", "P", Vector2(-13.0, 0.0)))
	for i in ys.size():
		out.append(_dot("r%d" % i, "def", "DL", Vector2(1.5, float(ys[i]))))
	out.append(_dot("j0", "def", "CB", Vector2(1.5, -24.0)))
	out.append(_dot("j1", "def", "CB", Vector2(1.5, 24.0)))
	out.append(_dot("u0", "def", "S", Vector2(20.0, 0.0)))
	out.append(_dot("PR", "def", "PR", Vector2(48.0, 0.0)))
	return out


static func fg_formation() -> Array:
	var out: Array = []
	var ys: Array = [-8.0, -5.4, -2.7, 0.0, 2.7, 5.4, 8.0]
	for i in ys.size():
		out.append(_dot("l%d" % i, "off", "LS" if i == 3 else "OL", Vector2(0.0, float(ys[i]))))
	out.append(_dot("w0", "off", "TE", Vector2(0.0, -11.0)))
	out.append(_dot("w1", "off", "TE", Vector2(0.0, 11.0)))
	out.append(_dot("H", "off", "H", Vector2(-7.0, 0.0)))
	out.append(_dot("K", "off", "K", Vector2(-9.0, 1.8)))
	var dys: Array = [-13.0, -10.0, -7.0, -4.0, 0.0, 4.0, 7.0, 10.0, 13.0]
	for i in dys.size():
		out.append(_dot("r%d" % i, "def", "DL", Vector2(1.3, float(dys[i]))))
	out.append(_dot("e0", "def", "CB", Vector2(4.0, -16.0)))
	out.append(_dot("e1", "def", "CB", Vector2(4.0, 16.0)))
	return out


## The pre-snap picture for a kick kind ("punt", "field_goal", "xp", "kickoff").
static func formation(kind: String) -> Array:
	match kind:
		"kickoff":
			return kickoff_formation()
		"punt":
			return punt_formation()
		"field_goal", "xp":
			return fg_formation()
	return []


# ------------------------------------------------------------------ kickoff

## A kickoff. ko: SpecialTeams.kickoff's result ({kind, flight, catch, ret, start, call?}).
static func kickoff(ko: Dictionary) -> Dictionary:
	var a: Dictionary = _blank()
	var dots: Array = kickoff_formation()
	a["dots"] = dots
	var by: Dictionary = _by_id(dots)
	var kind: String = String(ko.get("kind", "return"))
	var flight: float = float(ko.get("flight", 65))
	var ret: float = float(ko.get("ret", 0))
	var sk: float = 0.9                       # the kick
	var K: Dictionary = by["K"]
	_put(K, sk, Vector2(0.0, 0.0))
	_go(K, sk + 1.2, Vector2(5.0, 0.0), 4.0)
	_ball(a, 0.0, Vector2(0.0, 0.0), 0.0)
	_ball(a, sk, Vector2(0.0, 0.0), 0.0)
	_say(a, 0.3, "The kickoff", GREY)
	for i in 10:
		_go(by["c%d" % i], sk, Vector2(1.0, (by["c%d" % i]["track"][0][1] as Vector2).y), 6.0)
	var tc: float = sk + clampf(flight / 13.0, 2.4, 5.0)      # the ball comes down (a long kick hangs longer, so the coverage can get down the field)
	var end: float = tc + 1.6
	var cov_ids: Array = []
	for i in 10:
		cov_ids.append("c%d" % i)
	var blk_ids: Array = ["f0", "f1", "f2", "f3", "f4", "m0", "m1", "m2", "m3"]
	if kind == "onside_won" or kind == "onside_lost":
		# a short, bouncing ball and a scramble for it
		var land: Vector2 = Vector2(12.0, 0.0)
		_arc(a, sk, sk + 0.7, Vector2(6.0, 0.0), 1.6, 6)
		_arc(a, sk + 0.7, sk + 1.2, Vector2(10.0, 0.0), 0.9, 6)
		_arc(a, sk + 1.2, sk + 1.5, land, 0.4, 4)
		for id in cov_ids:
			_go(by[id], sk + 1.5, land + Vector2(0.0, (by[id]["track"][0][1] as Vector2).y * 0.12), 9.0)
		for k in blk_ids.size():
			var tgt: Vector2 = land + Vector2(3.0 + float(k % 3), -3.0 + float(k) * 0.7)
			_go(by[blk_ids[k]], sk + 1.5, tgt, 8.5)
		_go(by["KR"], sk + 1.5, land + Vector2(6.0, 0.0), 8.0)
		var won: bool = kind == "onside_won"
		_say(a, sk + 1.5, "Onside kick: recovered by the kicking team!" if won else "Onside kick: the hands team has it", C_GOOD if won else C_GOLD)
		for id in cov_ids:
			_hold(by[id], sk + 2.6)
		for k in blk_ids:
			_hold(by[k], sk + 2.6)
		_hold(by["KR"], sk + 2.6)
		return _finish(a, sk + 2.8)
	var cx: float = flight
	var ret_back: bool = kind == "return" or kind == "td" or kind == "fumble"
	if kind == "out":
		var oy: float = 27.5 if int(flight) % 2 == 0 else -27.5
		_arc(a, sk, tc, Vector2(minf(flight, 62.0), oy), 24.0)
		_say(a, tc, "Out of bounds: the ball comes out at the 40", C_BAD)
		for id in cov_ids:
			_go(by[id], tc, Vector2(minf(flight, 62.0) - 8.0, 0.0), RUN)
		for id in blk_ids:
			_go(by[id], tc, Vector2(40.0, 0.0), 7.0)
		_hold(by["KR"], tc + 1.0)
		return _finish(a, tc + 1.8)
	if kind == "short":
		_arc(a, sk, tc - 0.3, Vector2(flight, 0.0), 20.0)
		_ball(a, tc + 0.3, Vector2(flight + 4.0, 0.0), 0.0)
		_say(a, tc, "Short of the landing zone", C_BAD)
		for id in cov_ids:
			_go(by[id], tc + 0.3, Vector2(flight + 2.0, 0.0), RUN)
		_go(by["KR"], tc + 0.3, Vector2(flight + 6.0, 0.0), RUN)
		for id in blk_ids:
			_go(by[id], tc + 0.3, Vector2(34.0, 0.0), 7.0)
		return _finish(a, tc + 1.4)
	if kind == "touchback" and flight > 74.0:
		_arc(a, sk, tc + 0.5, Vector2(minf(flight, 82.0), 0.0), 22.0)
		_say(a, tc + 0.5, "Out the back of the end zone: touchback", GREY)
		_go(by["KR"], tc, Vector2(minf(flight, 82.0) - 6.0, 0.0), 7.0)
		for id in cov_ids:
			_go(by[id], tc + 0.5, Vector2(55.0, (by[id]["track"][0][1] as Vector2).y * 0.6), RUN)
		return _finish(a, tc + 1.6)
	# a ball the returner fields
	var R: Dictionary = by["KR"]
	_arc(a, sk, tc, Vector2(cx, 0.0), 24.0)
	_put(R, tc, Vector2(cx, 0.0))
	_hold(by["KR2"], tc)
	_go(by["KR2"], tc, Vector2(cx - 4.0, 8.0), 6.0)
	# the coverage runs down the field, the blockers fall back to meet it
	for i in cov_ids.size():
		var id2: String = cov_ids[i]
		_go(by[id2], tc, Vector2(cx - 5.0, (by[id2]["track"][0][1] as Vector2).y * 0.4), COVER)
	for k in blk_ids.size():
		var b: Dictionary = by[blk_ids[k]]
		var y0: float = (b["track"][0][1] as Vector2).y
		_go(b, tc, Vector2(minf(cx - 14.0, 36.0 + float(k % 4) * 2.0), y0 * 0.7), 7.0)
	if not ret_back:
		_say(a, tc, "Touchback" if kind == "touchback" else "Fielded", GREY)
		for id in cov_ids:
			_go(by[id], end, Vector2(cx - 8.0, (by[id]["track"][0][1] as Vector2).y * 0.3), COVER)
		for id in blk_ids:
			_hold(by[id], end)
		_hold(R, end)
		_ball(a, end, Vector2(cx, 0.0), 0.0)
		return _finish(a, end + 0.4)
	_say(a, tc, "Fielded at the %d" % maxi(int(ko.get("catch", 0)), 0) if int(ko.get("catch", 0)) > 0 else "Fielded in the end zone", GREY)
	var x_end: float = flight - ret
	if kind == "td":
		x_end = -35.0
	var t_end: float = _run_path(R, tc, x_end, int(ret), _arrival(by, cov_ids, Vector2(x_end, 0.0)) + 0.3)
	# the ball goes with him
	for kf in (R["track"] as Array):
		if float(kf[0]) > tc - 0.001 and (a["ball"] as Array).size() > 0:
			_ball(a, float(kf[0]), kf[1], 0.0)
	# the blockers shield him; the coverage closes on him
	var dtk: float = 0.4
	var ts: float = tc + dtk
	while ts < t_end + 0.001:
		var rp: Vector2 = sample(R["track"], ts)
		for k in blk_ids.size():
			var b2: Dictionary = by[blk_ids[k]]
			_go(b2, ts, rp + Vector2(-5.5 + float(k % 3) * 1.5, -6.0 + float(k) * 1.4), 8.0)
		for i in cov_ids.size():
			var c: Dictionary = by[cov_ids[i]]
			_go(c, ts, rp + Vector2(-1.0 - float(i % 3) * 0.6, (float(i) - 4.5) * 0.7), COVER)
		_go(by["KR2"], ts, rp + Vector2(-6.0, 4.0), 8.0)
		ts += dtk
	for id3 in cov_ids:
		_hold(by[id3], t_end)
	R["down"] = t_end
	var pen_hold: bool = String(ko.get("pen", "")) == "holding"
	if kind == "td":
		_say(a, t_end, "TOUCHDOWN: returned all the way", C_GOOD)
	elif kind == "fumble":
		_say(a, t_end, "FUMBLE! The kicking team recovers", C_BAD)
	else:
		_say(a, t_end, "Returned %d yards%s" % [int(ret), " (holding on the return)" if pen_hold else ""], GREY)
	return _finish(a, t_end + 1.0)


static func sample(track: Array, t: float) -> Vector2:
	return PlayAnimator.sample(track, t)


# ------------------------------------------------------------------ punt

## A punt. ctx.ball_on = the spot (yards from the punting team's goal); res.special = SpecialTeams.punt's result.
static func punt(ctx: PlayContext, res: PlayResult) -> Dictionary:
	var a: Dictionary = _blank()
	var dots: Array = punt_formation()
	a["dots"] = dots
	var by: Dictionary = _by_id(dots)
	var sp: Dictionary = res.special
	var kind: String = String(sp.get("kind", "return"))
	var line_ids: Array = ["l0", "l1", "l2", "l3", "l4", "l5", "l6"]
	var rush_ids: Array = ["r0", "r1", "r2", "r3", "r4", "r5", "r6"]
	var snap: float = 0.35
	var sk: float = 1.15                       # the kick
	_ball(a, 0.0, Vector2(0.0, 0.0), 0.0)
	_ball(a, snap, Vector2(-12.0, 0.0), 0.5)
	_ball(a, sk, Vector2(-10.0, 0.0), 1.0)
	_put(by["P"], sk, Vector2(-11.0, 0.0))
	_go(by["P"], sk + 0.8, Vector2(-8.0, 0.0), 4.0)
	_say(a, 0.1, "Snap to the punter", GREY)
	# the rush and the blocking
	for i in rush_ids.size():
		var yy: float = (by[rush_ids[i]]["track"][0][1] as Vector2).y
		_go(by[rush_ids[i]], sk, Vector2(-7.0, yy * 0.2), 8.5)
	for i in line_ids.size():
		var yl: float = (by[line_ids[i]]["track"][0][1] as Vector2).y
		_go(by[line_ids[i]], sk, Vector2(0.4, yl), 4.0)
	_go(by["g0"], sk, Vector2(8.0, -22.0), RUN)
	_go(by["g1"], sk, Vector2(8.0, 22.0), RUN)
	_go(by["j0"], sk, Vector2(8.0, -22.0), RUN)
	_go(by["j1"], sk, Vector2(8.0, 22.0), RUN)
	if String(res.outcome).begins_with("fake"):
		return _fake_run(a, by, res, by["P"], sk, -13.0)
	if kind == "blocked":
		var bx: float = float(sp.get("land", ctx.ball_on)) - float(ctx.ball_on)
		_arc(a, sk, sk + 0.6, Vector2(minf(bx, 0.0) - 1.0, -3.0), 3.0, 6)
		_say(a, sk + 0.4, "BLOCKED!", C_BAD)
		for id in rush_ids:
			_go(by[id], sk + 0.8, Vector2(bx, -3.0), 8.0)
		for id in line_ids:
			_hold(by[id], sk + 1.6)
		return _finish(a, sk + 2.2)
	var x_land: float = clampf(float(sp.get("land", ctx.ball_on + int(res.yards))) - float(ctx.ball_on), 12.0, float(100 - ctx.ball_on) + 9.0)
	var hang: float = clampf(2.2 + x_land / 20.0, 3.4, 5.0)      # a longer punt hangs longer
	var tc: float = sk + hang
	var pr: Dictionary = by["PR"]
	var oob: bool = kind == "out"
	var dest: Vector2 = Vector2(x_land, 27.5 if int(x_land) % 2 == 0 else -27.5) if oob else Vector2(x_land, 0.0)
	_arc(a, sk, tc, dest, 30.0)
	_put(pr, sk, (pr["track"][0][1] as Vector2))
	_put(pr, tc - 0.2, Vector2(x_land + (0.0 if kind == "touchback" else 1.0), dest.y * 0.5))
	# coverage and rush set up
	for id in rush_ids:
		var yy2: float = (by[id]["track"][0][1] as Vector2).y
		_go(by[id], tc, Vector2(maxf(x_land - 14.0, 8.0), yy2 * 1.4), 8.0)
	for id in line_ids:
		var yl2: float = (by[id]["track"][0][1] as Vector2).y
		_go(by[id], tc, Vector2(x_land - 6.0, yl2 * 0.8), COVER)
	_go(by["g0"], tc, Vector2(x_land - 1.0, -4.0), COVER)
	_go(by["g1"], tc, Vector2(x_land - 1.0, 4.0), COVER)
	_go(by["j0"], tc, Vector2(x_land - 12.0, -10.0), 8.0)
	_go(by["j1"], tc, Vector2(x_land - 12.0, 10.0), 8.0)
	_go(by["PP"], tc, Vector2(x_land - 12.0, 0.0), 8.0)
	_go(by["P"], tc, Vector2(x_land - 20.0, 0.0), 8.0)
	_go(by["u0"], tc, Vector2(x_land - 10.0, 0.0), 8.0)
	var end: float = tc + 1.4
	match kind:
		"fair_catch":
			_say(a, tc, "Fair catch", GREY)
		"touchback":
			_say(a, tc, "Into the end zone: touchback", GREY)
		"downed":
			_say(a, tc, "Downed by the coverage", GREY)
		"out":
			_say(a, tc, "Out of bounds", GREY)
		"rough":
			_say(a, tc - 2.0, "Roughing the kicker!", C_FLAG)
			a["flag"] = [sk + 0.5, Vector2(-9.0, 2.0)]
		"return", "td", "fumble":
			var ret: float = float(sp.get("ret", 0))
			var x_end: float = x_land - ret if kind != "td" else -float(ctx.ball_on)
			var t_end: float = _run_path(pr, tc, x_end, int(ret), _arrival(by, line_ids + ["g0", "g1"], Vector2(x_end, 0.0)) + 0.3)
			for kf in (pr["track"] as Array):
				if float(kf[0]) > tc - 0.001:
					_ball(a, float(kf[0]), kf[1], 0.0)
			var ts: float = tc + 0.4
			while ts < t_end + 0.001:
				var rp: Vector2 = sample(pr["track"], ts)
				for k in line_ids.size():
					_go(by[line_ids[k]], ts, rp + Vector2(-1.0 - float(k % 3) * 0.7, (float(k) - 3.0) * 1.1), COVER)
				_go(by["g0"], ts, rp + Vector2(-1.0, -1.0), COVER)
				_go(by["g1"], ts, rp + Vector2(-1.5, 1.0), COVER)
				for k in rush_ids.size():
					_go(by[rush_ids[k]], ts, rp + Vector2(-7.0, (float(k) - 3.0) * 2.0), 8.0)
				ts += 0.4
			pr["down"] = t_end
			end = t_end
			if kind == "td":
				_say(a, t_end, "TOUCHDOWN: the punt is returned all the way", C_GOOD)
			elif kind == "fumble":
				_say(a, t_end, "FUMBLE! The punting team recovers", C_BAD)
			else:
				_say(a, t_end, "Returned %d yards" % int(ret), GREY)
	if kind == "fumble" and bool(sp.get("muff", false)):
		_say(a, tc, "MUFFED! The punting team recovers", C_BAD)
		# the ball is loose, not carried: drop what the returner's run had added after the muff
		while (a["ball"] as Array).size() > 1 and float((a["ball"] as Array)[-1][0]) > tc + 0.45:
			(a["ball"] as Array).pop_back()
			(a["ball_h"] as Array).pop_back()
		_ball(a, tc + 0.5, Vector2(x_land + 3.0, 2.0), 1.0)
		_ball(a, tc + 0.9, Vector2(x_land + 5.0, 3.0), 0.0)
	_say(a, sk + 0.3, "Punt: %d yards" % int(res.yards), GREY)
	return _finish(a, end + 1.0)


## A fake: the runner (punter or holder) takes it himself.
static func _fake_run(a: Dictionary, by: Dictionary, res: PlayResult, runner: Dictionary, sk: float, from_x: float) -> Dictionary:
	var gain: float = float(res.special.get("gain", 0))
	var good: bool = String(res.outcome).ends_with("good")
	_say(a, sk, "FAKE!", C_GOLD)
	var t_end: float = _run_path(runner, sk, gain, 1)
	for kf in (runner["track"] as Array):
		if float(kf[0]) > sk - 0.001:
			_ball(a, float(kf[0]), kf[1], 0.0)
	for k in by:
		var d: Dictionary = by[k]
		if d == runner:
			continue
		if String(d["side"]) == "def":
			_go(d, t_end, sample(runner["track"], t_end) + Vector2(-2.0, (float(String(k).hash() % 7) - 3.0)), 8.5)
	runner["down"] = t_end
	_say(a, t_end, "First down!" if good else "Stopped short", C_GOOD if good else C_BAD)
	return _finish(a, t_end + 1.0)


# ------------------------------------------------------------------ field goal and extra point

## ctx.ball_on = the spot of the kick (yards from the kicking team's goal): the goal posts are at (100 - ball_on) + 10.
static func field_goal(ctx: PlayContext, res: PlayResult) -> Dictionary:
	var a: Dictionary = _blank()
	var dots: Array = fg_formation()
	a["dots"] = dots
	var by: Dictionary = _by_id(dots)
	var is_xp: bool = ctx.kind == "xp"
	var goal_x: float = float(100 - ctx.ball_on) + 10.0
	var snap: float = 0.45
	var sk: float = 1.15
	_ball(a, 0.0, Vector2(0.0, 0.0), 0.0)
	_ball(a, snap, Vector2(-7.0, 0.0), 0.4)
	_ball(a, sk, Vector2(-7.0, 0.0), 0.0)
	_say(a, 0.15, "Snap and hold", GREY)
	var K: Dictionary = by["K"]
	_go(K, 0.7, Vector2(-8.0, 0.6), 4.0)
	_put(K, sk, Vector2(-7.4, 0.0))
	_go(K, sk + 0.8, Vector2(-5.0, 0.0), 4.0)
	# the rush against the wall
	for id in by:
		if String(by[id]["side"]) == "def":
			var yy: float = (by[id]["track"][0][1] as Vector2).y
			_go(by[id], sk, Vector2(-0.3, yy * 0.8), 6.0)
	if String(res.outcome).begins_with("fake"):
		return _fake_run(a, by, res, by["H"], sk, -7.0)
	var good: bool = res.outcome == "field_goal_good" or res.outcome == "xp_good"
	var blocked: bool = bool(res.special.get("blocked", false))
	if blocked:
		_arc(a, sk, sk + 0.5, Vector2(1.0, 2.0), 2.5, 6)
		_ball(a, sk + 1.1, Vector2(-5.0, 6.0), 0.0)
		_say(a, sk + 0.4, "BLOCKED!", C_BAD)
		_go(by["e0"], sk + 0.5, Vector2(-1.0, 2.0), 8.0)
		return _finish(a, sk + 2.0)
	var miss_y: float = (3.8 if int(goal_x) % 2 == 0 else -3.8) + (0.6 if good else 0.0)
	var land_y: float = clampf((0.6 if int(goal_x) % 3 == 0 else -0.6), -1.0, 1.0) if good else miss_y
	var fly: float = clampf(goal_x / 30.0, 0.9, 2.0)
	_arc(a, sk, sk + fly, Vector2(goal_x, land_y), clampf(goal_x * 0.45, 9.0, 26.0))
	if good:
		_ball(a, sk + fly + 0.5, Vector2(goal_x + 3.0, land_y), 0.0)
	_say(a, sk + fly, ("The extra point is good" if is_xp else "The kick is GOOD!") if good else ("The extra point is NO GOOD" if is_xp else "The kick is NO GOOD"), C_GOOD if good else C_BAD)
	for id2 in by:
		_hold(by[id2], sk + fly + 0.6)
	return _finish(a, sk + fly + 1.3)
