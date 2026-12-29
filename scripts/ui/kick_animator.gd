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
## `min_secs`: the run may not end before then (the coverage has to be able to get there to make the tackle).
static func _run_path(d: Dictionary, s0: float, to_x: float, seed_i: int, min_secs: float = 0.0) -> float:
	var p0: Vector2 = _at(d)
	var dist: float = absf(to_x - p0.x)
	var base: float = maxf(dist / 9.0, 0.7)
	var secs: float = maxf(base, min_secs)
	var steps: int = 7
	var amp: float = clampf(dist * 0.07, 0.3, 2.5)      # a direct line up the field with one gentle bend (no weaving)
	var sgn: float = 1.0 if seed_i % 2 == 0 else -1.0
	# The coverage is still far off (a short return on a kickoff, where the cover men start 25+ yards away): he does not jog, and he
	# does not run from one sideline to the other to use up the time either. He gathers himself after the catch, then runs hard on a
	# somewhat wider path (pressing the edge before he turns up the field: a bend of a few yards at most). Whatever time is still
	# left he spends before he goes, reading his blocks: a returner waiting for the wall to set up.
	var delay: float = 0.0
	if secs - base > 0.05:
		delay = minf(secs - base, 0.5)
		var cap: float = clampf(3.0 + dist * 0.12, 3.0, 6.0)
		var want: float = 9.0 * (secs - delay)
		if _bend_len(p0, to_x, cap, sgn, steps) <= want:
			amp = cap
			delay = maxf(delay, secs - _bend_len(p0, to_x, cap, sgn, steps) / 7.0)      # not slower than 7 yd/s
		else:
			var lo: float = amp
			var hi: float = cap
			for _it in 20:
				var mid: float = (lo + hi) * 0.5
				if _bend_len(p0, to_x, mid, sgn, steps) < want:
					lo = mid
				else:
					hi = mid
			amp = hi
	if absf(float(_last(d)[0]) - s0) > 0.001:
		_put(d, s0, p0)
	var s1: float = s0 + delay
	if delay > 0.0:
		_put(d, s1, p0)
	for i in range(1, steps + 1):
		var u: float = float(i) / float(steps)
		var y: float = clampf(p0.y + sgn * amp * sin(u * PI), -22.0, 22.0)
		_put(d, s1 + (secs - delay) * u, Vector2(lerpf(p0.x, to_x, u), y))
	return s0 + secs


static func _bend_len(p0: Vector2, to_x: float, amp: float, sgn: float, steps: int) -> float:
	var total: float = 0.0
	var prev: Vector2 = p0
	for i in range(1, steps + 1):
		var u: float = float(i) / float(steps)
		var q: Vector2 = Vector2(lerpf(p0.x, to_x, u), clampf(p0.y + sgn * amp * sin(u * PI), -22.0, 22.0))
		total += prev.distance_to(q)
		prev = q
	return total


# ------------------------------------------------------------------ formations (also the pre-snap picture)

## Seconds until the nearest of these men could get to the spot `at` running flat out, from where they are now: a return is not
## over (the returner is not brought down) before the coverage can actually get there.
static func _arrival(by: Dictionary, ids: Array, at: Vector2) -> float:
	var best: float = 99.0
	for id in ids:
		best = minf(best, _at(by[id]).distance_to(at) / COVER)
	return best


## The dynamic kickoff (NFL since 2024): the kicker at his 35 (x = 0); the other ten cover men set up on the receiving team's 40
## (x = 25); nine receivers in the setup zone between their 35 and 30 (x = 30..35), five of them on the restraining line (2026);
## two returners in the landing zone. An onside kick is lined up the old way: cover men at the kicker's spot, the hands team 10+ yards off.
static func kickoff_formation(onside: bool = false) -> Array:
	var out: Array = [_dot("K", "off", "K", Vector2(-6.0, 0.0))]
	var ys: Array = [-27.0, -21.0, -15.0, -9.0, -4.0, 4.0, 9.0, 15.0, 21.0, 27.0]
	for i in ys.size():
		out.append(_dot("c%d" % i, "off", "K", Vector2(-1.0 if onside else 25.0, float(ys[i]))))
	var front: Array = [-20.0, -10.0, 0.0, 10.0, 20.0]
	for i in front.size():
		out.append(_dot("f%d" % i, "def", "R", Vector2(11.0 if onside else 30.0, float(front[i]))))
	var mid: Array = [-18.0, -6.0, 6.0, 18.0]
	for i in mid.size():
		out.append(_dot("m%d" % i, "def", "R", Vector2(17.0 if onside else 34.0, float(mid[i]))))
	out.append(_dot("KR", "def", "KR", Vector2(30.0, 0.0) if onside else Vector2(60.0, 0.0)))
	out.append(_dot("KR2", "def", "KR", Vector2(24.0, 12.0) if onside else Vector2(56.0, 12.0)))
	return out


## The return game after the catch: each blocker goes to meet his man and rides him (the blocker stays between his man and the ball
## carrier, the pair giving ground slowly); a man who is not blocked in time, or whose shed time comes, chases the carrier; the tacklers
## shed just in time to reach the spot where the carrier goes down at t_end.
## pairs: [[blocker id, cover id, shed time as a fraction of the return (> 1 = held to the end)]]; chasers: men no one blocks (a punter
## as the last safety), who close to a couple of yards and shadow the carrier.
static func _return_blocks(R: Dictionary, by: Dictionary, pairs: Array, tacklers: Array, chasers: Array, t0: float, t_end: float, td: bool) -> void:
	var dt: float = 0.25
	var engaged: Dictionary = {}
	var shed: Dictionary = {}
	var p_end: Vector2 = sample(R["track"], t_end)
	var chase: float = RUN if td else COVER
	var ts: float = t0 + dt
	var last: bool = false
	while not last:
		if ts >= t_end - 0.001:
			ts = t_end
			last = true
		var rp: Vector2 = sample(R["track"], ts)
		for i in pairs.size():
			var p: Array = pairs[i]
			var b: Dictionary = by[String(p[0])]
			var cid: String = String(p[1])
			var c: Dictionary = by[cid]
			var cp: Vector2 = _at(c)
			var to_r: Vector2 = rp - cp
			var dir: Vector2 = to_r.normalized() if to_r.length() > 0.05 else Vector2(-1.0, 0.0)
			if not shed.has(cid):
				if tacklers.has(cid):
					if t_end - ts <= cp.distance_to(p_end) / (COVER - 1.0) + 0.5:
						shed[cid] = true
				elif ts >= t0 + (t_end - t0) * float(p[2]):
					shed[cid] = true
				elif not engaged.has(cid) and to_r.length() < 3.0:
					shed[cid] = true      # he got to the ball before his blocker got to him
			if shed.has(cid):
				# Pursuit, not a escort: a tackler closes on an angle and gets to him only as he goes down (he does not run on his hip
				# for a second first); a man who got off his block but is not the tackler trails the play a few yards back.
				var tk: bool = tacklers.has(cid)
				var gap: float = maxf(0.8, (t_end - ts) * 5.0) if tk else 3.0
				_go(c, ts, rp - dir * minf(gap, to_r.length()), 12.5 if tk else chase)
				_go(b, ts, _at(c) - dir * 1.6, 6.5)      # the beaten blocker turns and trails the play
			elif engaged.has(cid):
				_go(c, ts, rp, 1.2)                     # locked up: the pair gives ground slowly toward the carrier
				_go(b, ts, _at(c) + dir * 1.1, 12.0)
			else:
				_go(c, ts, rp, COVER)
				var nc: Vector2 = _at(c)
				_go(b, ts, nc + dir * 1.1, 9.5)         # the blocker goes to meet him, between him and the carrier
				if _at(b).distance_to(nc + dir * 1.1) < 1.0:
					engaged[cid] = true
		for ch in chasers:
			var hp: Vector2 = _at(by[ch])
			var d2: Vector2 = rp - hp
			if d2.length() > 2.5:
				_go(by[ch], ts, rp - d2.normalized() * 2.5, RUN * 0.85)
			else:
				_hold(by[ch], ts)
		ts += dt


## Pairs each cover man with a blocker by where they line up (left to right).
static func _pair_up(blk_ids: Array, cov_ids: Array, by: Dictionary, sheds: Array) -> Array:
	var bs: Array = blk_ids.duplicate()
	var cs: Array = cov_ids.duplicate()
	var y_of := func(id: String) -> float:
		return (_at(by[id])).y
	bs.sort_custom(func(x: String, y: String) -> bool: return y_of.call(x) < y_of.call(y))
	cs.sort_custom(func(x: String, y: String) -> bool: return y_of.call(x) < y_of.call(y))
	var out: Array = []
	for i in mini(bs.size(), cs.size()):
		out.append([bs[i], cs[i], float(sheds[i % sheds.size()])])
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
	var kind: String = String(ko.get("kind", "return"))
	var onside: bool = kind == "onside_won" or kind == "onside_lost"
	var dots: Array = kickoff_formation(onside)
	a["dots"] = dots
	var by: Dictionary = _by_id(dots)
	var flight: float = float(ko.get("flight", 65))
	var ret: float = float(ko.get("ret", 0))
	var sk: float = 0.9                       # the kick
	var K: Dictionary = by["K"]
	_put(K, sk, Vector2(0.0, 0.0))
	_go(K, sk + 1.2, Vector2(5.0, 0.0), 4.0)
	_ball(a, 0.0, Vector2(0.0, 0.0), 0.0)
	_ball(a, sk, Vector2(0.0, 0.0), 0.0)
	_say(a, 0.3, "The kickoff", GREY)
	var tc: float = sk + clampf(flight / 13.0, 2.4, 5.0)      # the ball comes down
	var end: float = tc + 1.6
	var cov_ids: Array = []
	for i in 10:
		cov_ids.append("c%d" % i)
	var blk_ids: Array = ["f0", "f1", "f2", "f3", "f4", "m0", "m1", "m2", "m3"]
	if onside:
		for i in 10:
			_go(by["c%d" % i], sk, Vector2(1.0, (by["c%d" % i]["track"][0][1] as Vector2).y), 6.0)      # the old-style approach: they go with the kick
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
	# The dynamic kickoff: no one but the kicker and the two returners moves until the ball hits the ground or a player in the
	# landing zone (or the end zone). `t_live` is that moment.
	var still: Array = cov_ids + blk_ids
	var hold_to := func(t_live: float) -> void:
		for id in still:
			_hold(by[id], t_live)
	if kind == "out":
		var oy: float = 27.5 if int(flight) % 2 == 0 else -27.5
		var ox: float = minf(flight, 62.0)
		_arc(a, sk, tc, Vector2(ox, oy), 24.0)
		_say(a, tc, "Out of bounds: the ball comes out at the 40", C_BAD)
		hold_to.call(tc)
		for id in cov_ids:
			_go(by[id], tc + 1.0, Vector2(ox - 10.0, (by[id]["track"][0][1] as Vector2).y * 0.6), 6.0)      # a few steps before the whistle
		for id in blk_ids:
			_go(by[id], tc + 1.0, _at(by[id]) + Vector2(3.0, 0.0), 3.0)
		_go(by["KR"], tc, Vector2(ox - 4.0, oy * 0.6), 7.0)
		return _finish(a, tc + 1.8)
	if kind == "short":
		var t_land: float = tc - 0.3
		_arc(a, sk, t_land, Vector2(flight, 0.0), 20.0)
		_ball(a, tc + 0.3, Vector2(flight + 4.0, 0.0), 0.0)
		_say(a, t_land, "Short of the landing zone", C_BAD)
		hold_to.call(t_land)
		for id in cov_ids:
			_go(by[id], tc + 0.9, Vector2(flight + 2.0, (by[id]["track"][0][1] as Vector2).y * 0.4), COVER)
		for id in blk_ids:
			_go(by[id], tc + 0.9, Vector2(flight + 3.0, (by[id]["track"][0][1] as Vector2).y * 0.5), RUN)
		_go(by["KR"], tc + 0.3, Vector2(flight + 6.0, 0.0), RUN)
		return _finish(a, tc + 1.6)
	if kind == "touchback" and flight > 74.0:
		var t_out: float = tc + 0.5
		_arc(a, sk, t_out, Vector2(minf(flight, 82.0), 0.0), 22.0)
		_say(a, t_out, "Out the back of the end zone: touchback", GREY)
		_go(by["KR"], tc, Vector2(minf(flight, 82.0) - 6.0, 0.0), 7.0)
		hold_to.call(t_out)
		for id in cov_ids:
			_go(by[id], t_out + 1.0, _at(by[id]) + Vector2(5.0, 0.0), 5.0)      # they pull up at the whistle
		return _finish(a, t_out + 1.3)
	# a ball the returner fields: both units hold until it is in his hands
	var R: Dictionary = by["KR"]
	_arc(a, sk, tc, Vector2(cx, 0.0), 24.0)
	_put(R, tc, Vector2(cx, 0.0))
	_go(by["KR2"], tc, Vector2(cx - 6.0, 7.0), 7.0)
	hold_to.call(tc)
	var pairs: Array = _pair_up(blk_ids + ["KR2"], cov_ids, by, [0.55, 1.6, 0.75, 2.0, 0.9, 2.0, 0.7, 1.6, 0.85, 2.0])
	if not ret_back:
		_say(a, tc, "Touchback" if kind == "touchback" else "Fielded", GREY)
		_hold(R, end)
		for p in pairs:
			p[2] = 9.0      # no one gets off a block: the play is over
		_return_blocks(R, by, pairs, [], [], tc, end, false)
		_ball(a, end, Vector2(cx, 0.0), 0.0)
		return _finish(a, end + 0.4)
	_say(a, tc, "Fielded at the %d" % maxi(int(ko.get("catch", 0)), 0) if int(ko.get("catch", 0)) > 0 else "Fielded in the end zone", GREY)
	var pen_hold: bool = String(ko.get("pen", "")) == "holding"
	var run_y: float = float(ko.get("run", ret)) if pen_hold else ret      # holding: he ran this far before the flag brought it back
	var x_end: float = flight - run_y
	if kind == "td":
		x_end = -39.0      # (the goal line is at -35: he runs on into the end zone, he does not stop on the line)
	var t_end: float = _run_path(R, tc, x_end, int(run_y), _arrival(by, cov_ids, Vector2(x_end, 0.0)) + 0.3)
	# the ball goes with him
	for kf in (R["track"] as Array):
		if float(kf[0]) > tc - 0.001 and (a["ball"] as Array).size() > 0:
			_ball(a, float(kf[0]), kf[1], 0.0)
	# the blocks: each return man picks up a cover man; the two cover men nearest where he goes down get off and make the tackle
	var tacklers: Array = []
	if kind != "td":
		var y_end: float = sample(R["track"], t_end).y
		var near: Array = cov_ids.duplicate()
		near.sort_custom(func(x: String, y: String) -> bool: return absf(_at(by[x]).y - y_end) < absf(_at(by[y]).y - y_end))
		tacklers = [near[0], near[1]]
	_return_blocks(R, by, pairs, tacklers, [], tc, t_end, kind == "td")
	R["down"] = t_end
	if pen_hold:
		a["flag"] = [lerpf(tc, t_end, 0.4), sample(R["track"], lerpf(tc, t_end, 0.4)) + Vector2(4.0, 3.0)]
	if kind == "td":
		_say(a, t_end, "TOUCHDOWN: returned all the way", C_GOOD)
	elif kind == "fumble":
		_say(a, t_end, "FUMBLE! The kicking team recovers", C_BAD)
	else:
		if pen_hold:
			_say(a, t_end, "Returned %d yards, but holding on the return brings it back" % int(run_y), C_FLAG)
		else:
			_say(a, t_end, "Returned %d yards" % int(ret), GREY)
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
	for d in dots:
		_hold(d, snap)      # set: no one moves before the snap
	_put(by["P"], sk, Vector2(-11.0, 0.0))
	_go(by["P"], sk + 0.8, Vector2(-8.0, 0.0), 4.0)
	_say(a, 0.1, "Snap to the punter", GREY)
	# Snap to kick. NFL rule: only the end men on the line (the gunners) may go past the line before the ball is kicked; the
	# interior line blocks and stays at the line. Two return men come after the punter, the rest hold up the line; the jammers take
	# on the gunners from the snap.
	for i in rush_ids.size():
		var yy: float = (by[rush_ids[i]]["track"][0][1] as Vector2).y
		if i == 2 or i == 4:
			_go(by[rush_ids[i]], sk, Vector2(-6.0, yy * 0.3), 8.5)
		else:
			_go(by[rush_ids[i]], sk, Vector2(0.9, yy), 3.0)
	for i in line_ids.size():
		var yl: float = (by[line_ids[i]]["track"][0][1] as Vector2).y
		_go(by[line_ids[i]], sk, Vector2(0.4, yl), 3.0)
	_go(by["g0"], sk, Vector2(8.0, -22.0), RUN)
	_go(by["g1"], sk, Vector2(8.0, 22.0), RUN)
	_go(by["j0"], sk, Vector2(9.2, -21.3), RUN)
	_go(by["j1"], sk, Vector2(9.2, 21.3), RUN)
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
	# The ball is in the air: everyone on the punting team covers. Each return man turns and runs with the man he held up (on his
	# hip, a step downfield of him), the jammers stay on top of the gunners, so the blocks are there when the ball is caught.
	var ts0: float = sk + 0.25
	var fly_last: bool = false
	while not fly_last:
		if ts0 >= tc - 0.001:
			ts0 = tc
			fly_last = true
		for k in line_ids.size():
			var yl2: float = (by[line_ids[k]]["track"][0][1] as Vector2).y
			_go(by[line_ids[k]], ts0, Vector2(x_land - 6.0, yl2 * 0.8), COVER)
			_go(by[rush_ids[k]], ts0, _at(by[line_ids[k]]) + Vector2(1.3, -signf(yl2) * 0.6), 11.0)
		_go(by["g0"], ts0, Vector2(x_land - 1.0, -4.0), COVER - 1.0)
		_go(by["g1"], ts0, Vector2(x_land - 1.0, 4.0), COVER - 1.0)
		_go(by["j0"], ts0, _at(by["g0"]) + Vector2(1.2, 0.8), COVER)
		_go(by["j1"], ts0, _at(by["g1"]) + Vector2(1.2, -0.8), COVER)
		_go(by["PP"], ts0, Vector2(x_land - 14.0, 0.0), RUN)
		_go(by["u0"], ts0, _at(by["PP"]) + Vector2(1.5, 0.0), RUN)
		_go(by["P"], ts0, Vector2(x_land - 22.0, 0.0), 7.0)
		ts0 += 0.25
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
			var p_hold: bool = String(sp.get("pen", "")) == "holding"
			var run_y: float = float(sp.get("run", ret)) if p_hold else ret      # holding: he ran this far before the flag brought it back
			var x_end: float = x_land - run_y if kind != "td" else -float(ctx.ball_on) - 4.0      # (a touchdown: on into the end zone)
			var t_end: float = _run_path(pr, tc, x_end, int(run_y), _arrival(by, line_ids + ["g0", "g1"], Vector2(x_end, 0.0)) + 0.3)
			for kf in (pr["track"] as Array):
				if float(kf[0]) > tc - 0.001:
					_ball(a, float(kf[0]), kf[1], 0.0)
			# the blocks: the return men take on the men they ran with; the gunners get off the jams and make the tackle
			var pairs: Array = [["j0", "g0", 0.6], ["j1", "g1", 0.6], ["u0", "PP", 2.0]]
			var sheds: Array = [0.8, 2.0, 0.7, 2.0, 0.9, 2.0, 1.6]
			for k in line_ids.size():
				pairs.append([rush_ids[k], line_ids[k], sheds[k]])
			_return_blocks(pr, by, pairs, [] if kind == "td" else ["g0", "g1"], ["P"], tc, t_end, kind == "td")
			pr["down"] = t_end
			end = t_end
			if p_hold:
				a["flag"] = [lerpf(tc, t_end, 0.4), sample(pr["track"], lerpf(tc, t_end, 0.4)) + Vector2(4.0, 3.0)]
			if kind == "td":
				_say(a, t_end, "TOUCHDOWN: the punt is returned all the way", C_GOOD)
			elif kind == "fumble":
				_say(a, t_end, "FUMBLE! The punting team recovers", C_BAD)
			elif p_hold:
				_say(a, t_end, "Returned %d yards, but holding on the return brings it back" % int(run_y), C_FLAG)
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
