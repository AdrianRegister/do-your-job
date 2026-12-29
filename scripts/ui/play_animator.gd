class_name PlayAnimator
extends RefCounted
## Turns a resolved snap (rolled matchups + result) into an animation whose events
## are driven by the SAME data as the result text, so what you watch is what is reported.
##
## Play-space: x = yards downfield from the line of scrimmage, y = lateral yards
## (offense's left is negative). A track is an Array of [t, Vector2], t in 0..1.
## Keys: "o:<slot>" offense, "d:<slot>" defense. The result dictionary holds:
##   tracks   : key -> track
##   ball     : track
##   callouts : Array of [t, text, Color]  (live captions, shown as the play unfolds)
##   down     : key -> t   (player is on the ground from t)
##   flag     : [t, Vector2] penalty flag, or empty
##   focus    : key        (player to ring, e.g. ball carrier / QB)
##   duration : seconds

const BASE_OFF_ALIGN := {
	"LT": Vector2(0.0, -4.5), "LG": Vector2(0.0, -2.25), "C": Vector2(0.0, 0.0),
	"RG": Vector2(0.0, 2.25), "RT": Vector2(0.0, 4.5), "TE": Vector2(0.0, 6.75),
	"WR1": Vector2(-0.5, -21.0), "WR2": Vector2(-0.5, 21.0), "WR3": Vector2(-0.8, 12.0),
	"QB": Vector2(-4.0, 0.0), "RB": Vector2(-7.0, 0.0),
}
const BASE_DEF_ALIGN := {
	"DE_L": Vector2(1.5, -5.5), "DT_L": Vector2(1.2, -1.8), "DT_R": Vector2(1.2, 1.8), "DE_R": Vector2(1.5, 5.5),
	"LB_L": Vector2(4.5, -6.0), "LB_M": Vector2(4.5, 0.0), "LB_R": Vector2(4.5, 6.0),
	"CB_L": Vector2(6.5, -21.5), "CB_R": Vector2(6.5, 21.5),
	"S_F": Vector2(13.0, 0.0), "S_S": Vector2(8.0, 12.0),
}
## Where everyone lines up THIS snap (the base spots with the personnel / package substitutions applied).
static var OFF_ALIGN: Dictionary = BASE_OFF_ALIGN.duplicate()
static var DEF_ALIGN: Dictionary = BASE_DEF_ALIGN.duplicate()
## Where the men who are in motion at the snap START (the pre-snap view shows them here; the animation runs them to
## OFF_ALIGN / DEF_ALIGN before the snap).
static var PRE_OFF: Dictionary = {}
static var PRE_DEF: Dictionary = {}


static func apply_formation(ctx: PlayContext) -> void:
	OFF_ALIGN = BASE_OFF_ALIGN.duplicate()
	DEF_ALIGN = BASE_DEF_ALIGN.duplicate()
	PRE_OFF = {}
	PRE_DEF = {}
	if ctx == null:
		return
	for b in ctx.off_map:
		var real: String = String(ctx.off_map[b])
		var spot: Vector2 = ctx.off_align.get(real, BASE_OFF_ALIGN.get(String(b), Vector2.ZERO))
		OFF_ALIGN.erase(String(b))
		OFF_ALIGN[real] = spot
	for b in ctx.def_map:
		var real_d: String = String(ctx.def_map[b])
		var spot_d: Vector2 = ctx.def_align.get(real_d, BASE_DEF_ALIGN.get(String(b), Vector2.ZERO))
		DEF_ALIGN.erase(String(b))
		DEF_ALIGN[real_d] = spot_d
	# formation spots for players who are not substitutes (a receiver in trips, the quarterback under center, ...)
	for k in ctx.off_align:
		if OFF_ALIGN.has(String(k)):
			OFF_ALIGN[String(k)] = ctx.off_align[k]
	for k in ctx.def_align:
		if DEF_ALIGN.has(String(k)):
			DEF_ALIGN[String(k)] = ctx.def_align[k]
	# the pre-snap view shows the men in motion where they lined up
	if not ctx.motion.is_empty():
		PRE_OFF[String(ctx.motion["slot"])] = ctx.motion["from"]
		if ctx.motion.has("follow"):
			PRE_DEF[String(ctx.motion["follow"]["def"])] = ctx.motion["follow"]["from"]
		if ctx.motion.has("rotate"):
			PRE_DEF[String(ctx.motion["rotate"]["def"])] = ctx.motion["rotate"]["from"]
		if ctx.motion.has("slide"):
			PRE_DEF[String(ctx.motion["slide"]["def"])] = ctx.motion["slide"]["from"]


## Eligible receivers on the field this snap (not linemen, QB or the fullback).
static func _recv_slots() -> Array:
	var out: Array = []
	for s in OFF_ALIGN:
		if not ["LT", "LG", "C", "RG", "RT", "QB", "FB"].has(String(s)):
			out.append(String(s))
	return out


## Receivers other than the TE and RB: wide receivers, extra tight ends, the fullback.
static func _extra_slots() -> Array:
	var out: Array = []
	for s in OFF_ALIGN:
		if not ["LT", "LG", "C", "RG", "RT", "QB", "TE", "RB"].has(String(s)):
			out.append(String(s))
	return out


## Short labels drawn inside the dots.
const LABELS := {
	"LT": "LT", "LG": "LG", "C": "C", "RG": "RG", "RT": "RT", "TE": "TE", "QB": "QB", "RB": "RB",
	"WR1": "WR", "WR2": "WR", "WR3": "WR", "TE2": "TE", "TE3": "TE", "FB": "FB", "CB3": "CB", "CB4": "CB",
	"DE_L": "DE", "DE_R": "DE", "DT_L": "DT", "DT_R": "DT",
	"LB_L": "LB", "LB_M": "LB", "LB_R": "LB", "CB_L": "CB", "CB_R": "CB", "S_F": "FS", "S_S": "SS",
}

const C_NEUTRAL := Color(1, 1, 1)
const C_GOOD := Color(0.55, 0.95, 0.6)
const C_BAD := Color(1.0, 0.5, 0.5)
const C_GOLD := Color(1.0, 0.84, 0.3)
const C_FLAG := Color(1.0, 0.9, 0.2)
## A coverage defender can match his receiver's speed (x this) so he stays on him. Animation only.
const STICKY_SPEED := 1.12
const BALL_SPEED := 15.0    # yards/second for a thrown ball (slowed so it reads against player speeds)
const CHASE_SPEED := 10.5     # max yards/second for a defender chasing a receiver
const SIDELINE_Y := 25.0      # where a man running out of bounds crosses the sideline (the view shows 25 yards to each side)


## A player's running speed in yards/second from his speed rating (50 -> 8.5, 70 -> 9.4, 99 -> 10.8).
static func speed_of(p: Player) -> float:
	var v: float = 6.2 + p.stat("speed") / 99.0 * 4.6
	# linemen are slower than skill players with the same rating; defenders play fast (animation only)
	if p.pos == "OL":
		return v * 0.8
	if p.pos == "DL" or p.pos == "LB" or p.pos == "DB":
		return v * 1.05
	return v


static func sample(track: Array, t: float) -> Vector2:
	if track.is_empty():
		return Vector2.ZERO
	if t <= float(track[0][0]):
		return track[0][1]
	for i in range(1, track.size()):
		var t1: float = track[i][0]
		if t <= t1:
			var t0: float = track[i - 1][0]
			var f: float = (t - t0) / maxf(t1 - t0, 0.0001)
			return (track[i - 1][1] as Vector2).lerp(track[i][1], f)
	return track[track.size() - 1][1]


static func build(ctx: PlayContext, res: PlayResult, role: PlayerRole = null) -> Dictionary:
	apply_formation(ctx)
	var a: Dictionary = {"tracks": {}, "ball": [], "duration": 2.0, "callouts": [], "down": {}, "flag": [], "focus": ""}
	a["mine"] = role.primary_matchup(ctx) if role != null else null
	if ctx.kind == "punt":
		return KickAnimator.punt(ctx, res)
	if ctx.kind == "kneel" or ctx.kind == "spike":
		a["duration"] = 2.0
		a["focus"] = "o:QB"
		_init_tracks(a)
		var qb_start: Vector2 = OFF_ALIGN["QB"]
		_k(a, "o:QB", 0.3, qb_start + Vector2(-0.8, 0.0))
		_k(a, "o:QB", 1.0, qb_start + Vector2(-0.8, 0.0))
		if ctx.kind == "spike":
			a["ball"] = [[0.0, Vector2(0.0, 0.0)], [0.25, Vector2(-5.0, 0.0)], [0.4, Vector2(-5.0, 0.0)], [0.6, Vector2(-1.5, 0.0)], [0.75, Vector2(-1.0, 0.0)]]
			_say(a, 0.5, "Spiked into the turf", C_NEUTRAL)
		else:
			a["ball"] = [[0.0, Vector2(0.0, 0.0)], [0.25, Vector2(-5.0, 0.0)], [1.0, Vector2(-5.2, 0.0)]]
			_say(a, 0.5, "QB takes a knee", C_NEUTRAL)
		return a
	if ctx.kind == "hail_mary":
		a["focus"] = "o:QB"
		_init_tracks(a)
		var landing: float = float(100 - ctx.ball_on) + 4.0
		var dur_h: float = clampf(landing / 7.5 + 1.2, 3.6, 9.5)   # long enough for people to really get there
		a["duration"] = dur_h
		a["ball"] = [[0.0, Vector2(0.0, 0.0)], [0.1, Vector2(-7.0, 0.0)], [0.18, Vector2(-7.0, 0.0)], [0.78, Vector2(landing, 0.0)]]
		_k(a, "o:QB", 0.15, Vector2(-7.0, 0.0))
		_k(a, "o:QB", 1.0, Vector2(-7.5, 0.0))
		# everyone runs as fast as he really can: receivers to the landing spot, the line at the quarterback,
		# linebackers and defensive backs toward the same spot to fight for the ball
		var goals: Dictionary = {}
		var ri: int = 0
		for s in _recv_slots():
			if s != "RB":
				goals["o:" + s] = Vector2(landing - 1.0 + float(ri % 2) * 0.8, -3.0 + 2.0 * float(ri))
				ri += 1
		var di: int = 0
		for s2 in DEF_ALIGN:
			var ds: String = String(s2)
			if ds.begins_with("DE_") or ds.begins_with("DT_"):
				goals["d:" + ds] = Vector2(-7.0, (DEF_ALIGN[s2] as Vector2).y * 0.2)
			elif ds.begins_with("LB"):
				goals["d:" + ds] = Vector2(landing * 0.55, (DEF_ALIGN[s2] as Vector2).y * 0.3)
			else:
				goals["d:" + ds] = Vector2(landing + 0.5 + float(di % 2) * 0.7, -4.0 + 1.6 * float(di))
				di += 1
		for key in goals:
			var pl: Player = ctx.off_team.player_at(String(key).substr(2)) if String(key).begins_with("o:") else ctx.def_team.player_at(String(key).substr(2))
			var v: float = speed_of(pl)
			var pp: Vector2 = sample(_tr(a, String(key)), 0.0)
			var pt: float = 0.0
			for tt in [0.2, 0.4, 0.6, 0.78, 1.0]:
				pp += (goals[key] - pp).limit_length(v * (tt - pt) * dur_h)
				pt = tt
				_k(a, String(key), tt, pp)
		_say(a, 0.12, "Hail Mary!", C_GOLD)
		_say(a, 0.8, "CAUGHT! Touchdown!" if res.touchdown else ("Intercepted!" if res.outcome == "interception" else "Knocked down"),
				C_GOOD if res.touchdown else C_BAD)
		return a
	if ctx.kind == "field_goal" or ctx.kind == "xp":
		return KickAnimator.field_goal(ctx, res)
	if ctx.kind == "kickoff":
		return KickAnimator.kickoff(res.special)
	_init_tracks(a)
	var shown: PlayResult = res      # what the players act out: a pass interference snap plays the pass out, then the flag is laid over it
	if res.outcome == "penalty":
		if not _is_pi_snap(ctx, res):
			_penalty(a, ctx, res)
			return a
		shown = _pi_shadow(ctx, res)
	if String(ctx.off_call["type"]) == "run":
		_run(a, ctx, shown, role)
	else:
		_pass(a, ctx, shown, role)
	if shown != res:
		_pi_overlay(a, ctx, res)
	_escort_glue(a, ctx)      # (before: the other chasers are steered around the escorts where they really are; after: back on their men)
	_separate(a, ctx)
	_escort_glue(a, ctx)
	_enforce_order(a, ctx, shown)
	_td_finish(a, ctx, shown)      # (after the blockers are made solid: it re-times the play, and _separate works in fractions of it)
	if role != null:
		var cap: String = role.choice_caption(ctx)
		if cap != "":
			_say(a, 0.1, cap, C_NEUTRAL)
	_sort_callouts(a)
	if not ctx.motion.is_empty():
		_apply_motion_preroll(a, ctx)
	_limit_speeds(a, ctx)
	return a


## No defender moves faster than a player can run: a path with a jump in it (the last keyframes snapping a man to his tackle spot, a
## re-routed chase) is re-timed so he starts the move earlier (a backward pass from where he ends up) and never outruns his speed
## (a forward pass from where he starts). Tracks that are already fine are left alone.
static var dbg_limit: bool = true      # (the motion audit switches these off to compare)
static var dbg_smooth: bool = true


static func _limit_speeds(a: Dictionary, ctx: PlayContext) -> void:
	if not dbg_limit:
		return
	var dur: float = maxf(float(a["duration"]), 0.5)
	var n: int = 150
	var dt: float = dur / float(n)
	for key in (a["tracks"] as Dictionary).keys():
		var ks: String = String(key)
		if not ks.begins_with("d:"):
			continue
		var pl: Player = ctx.def_team.player_at(ks.substr(2))
		if pl == null:
			continue
		var vmax: float = speed_of(pl) * 1.1
		var step: float = vmax * dt
		var tr: Array = a["tracks"][key]
		var pts: Array = []
		var bad: bool = false
		for i in range(n + 1):
			pts.append(sample(tr, float(i) / float(n)))
			if i > 0 and (pts[i] as Vector2).distance_to(pts[i - 1]) > step * 1.15:
				bad = true
		if bad:
			for i in range(n - 1, -1, -1):      # backward: be within reach of where he ends up
				var nxt: Vector2 = pts[i + 1]
				pts[i] = nxt + ((pts[i] as Vector2) - nxt).limit_length(step)
			pts[0] = tr[0][1] if not tr.is_empty() else pts[0]
			for i in range(1, n + 1):           # forward: never faster than he can run from where he starts
				var prv: Vector2 = pts[i - 1]
				pts[i] = prv + ((pts[i] as Vector2) - prv).limit_length(step)
		# the small back-and-forth wobble of chase legs and separation pushes (the dot shimmying on the spot) is smoothed out
		for _pass in (2 if dbg_smooth else 0):
			var sm: Array = pts.duplicate()
			for i in range(1, n):
				var half: int = mini(3, mini(i, n - i))      # (a symmetric window that shrinks at the ends: a lopsided one speeds the first and last steps up)
				var lo: int = i - half
				var hi: int = i + half
				var acc: Vector2 = Vector2.ZERO
				for j in range(lo, hi + 1):
					acc += pts[j] as Vector2
				sm[i] = acc / float(hi - lo + 1)
			pts = sm
		var nt: Array = []
		for i in range(n + 1):
			nt.append([float(i) / float(n), pts[i]])
		a["tracks"][key] = nt


## A point pulled back inside a zone: a zone defender works his own area (up to `k` landmark units from its middle) and leaves the
## receivers who run out of it to whoever owns the next zone, he does not follow them across the field.
static func _in_zone(p: Vector2, zl: Vector4, k: float = 1.35) -> Vector2:
	var dx: float = (p.x - zl.x) / maxf(zl.z, 0.1)
	var dy: float = (p.y - zl.y) / maxf(zl.w, 0.1)
	var d: float = sqrt(dx * dx + dy * dy)
	if d <= k:
		return p
	return Vector2(zl.x + dx * k / d * zl.z, zl.y + dy * k / d * zl.w)


## A man in motion at the snap: the animation gets a pre-snap stretch in which he runs from where he lined up to where
## he is at the snap, and the man who follows him (man coverage) or the safety who rotates (zone) moves with him.
## Everything that was already timed is squeezed into the rest of the play.
static func _apply_motion_preroll(a: Dictionary, ctx: PlayContext) -> void:
	var mo: Dictionary = ctx.motion
	var mover: Player = ctx.off_team.player_at(String(mo["slot"]))
	var from: Vector2 = mo["from"]
	var to: Vector2 = mo["to"]
	var pace: float = maxf(speed_of(mover) * 0.5, 3.5)   # a jog: he is timing the snap, not sprinting
	var pre_s: float = clampf(from.distance_to(to) / pace, 1.0, 2.8)
	var dur: float = float(a["duration"])
	var total: float = dur + pre_s
	var f: float = dur / total
	var p: float = pre_s / total
	var starts: Dictionary = {"o:" + String(mo["slot"]): from}
	PRE_OFF[String(mo["slot"])] = from
	if mo.has("follow"):
		starts["d:" + String(mo["follow"]["def"])] = mo["follow"]["from"]
		PRE_DEF[String(mo["follow"]["def"])] = mo["follow"]["from"]
	if mo.has("rotate"):
		starts["d:" + String(mo["rotate"]["def"])] = mo["rotate"]["from"]
		PRE_DEF[String(mo["rotate"]["def"])] = mo["rotate"]["from"]
	if mo.has("slide"):
		starts["d:" + String(mo["slide"]["def"])] = mo["slide"]["from"]
		PRE_DEF[String(mo["slide"]["def"])] = mo["slide"]["from"]
	var tracks: Dictionary = a["tracks"]
	for key in tracks:
		var tr: Array = tracks[key]
		var nt: Array = [[0.0, starts.get(key, (tr[0][1] if not tr.is_empty() else Vector2.ZERO))]]
		for kf in tr:
			nt.append([p + float(kf[0]) * f, kf[1]])
		tracks[key] = nt
	var ball: Array = a["ball"]
	if not ball.is_empty():
		var nb: Array = [[0.0, ball[0][1]]]
		for kf2 in ball:
			nb.append([p + float(kf2[0]) * f, kf2[1]])
		a["ball"] = nb
	for c in a["callouts"]:
		c[0] = p + float(c[0]) * f
	var down: Dictionary = a["down"]
	for dk in down:
		down[dk] = p + float(down[dk]) * f
	var fl: Array = a["flag"]
	if fl.size() == 2:
		fl[0] = p + float(fl[0]) * f
	for tk in ["t_catch", "t_tuck"]:
		if a.has(tk):
			a[tk] = p + float(a[tk]) * f
	if a.has("stunt"):
		for sk in ["t_c", "t_l"]:
			a["stunt"][sk] = p + float(a["stunt"][sk]) * f
	a["duration"] = total
	a["pre_frac"] = p
	_say(a, 0.02, "%s goes in motion" % mover.full_name, C_NEUTRAL)
	if mo.has("follow"):
		_say(a, p * 0.7, "%s follows him: man coverage" % ctx.def_team.player_at(String(mo["follow"]["def"])).full_name, C_NEUTRAL)
	elif String(mo["tell"]) == "zone":
		_say(a, p * 0.7, "Nobody follows: zone", C_NEUTRAL)
	_sort_callouts(a)


## Blockers are solid. Any defender who is NOT engaged with a given lineman (an unblocked
## linebacker, a lineman whose blocker climbed to the second level, a coverage man) is steered
## around him instead of running through him. Engaged pairs keep their scripted contact, and
## the defender who makes the tackle is exempt so he still arrives at the spot.
const SEP_RADIUS := 1.6
const SEP_STEPS := 60

static func _separate(a: Dictionary, ctx: PlayContext) -> void:
	var tracks: Dictionary = a["tracks"]
	var engaged_defs: Dictionary = {}                 # defenders tied up with a blocker
	var obstacles: Array = []                         # offensive slots that act as walls
	for m in ctx.matchups:
		if m.role == "block" or m.role == "rush" or m.role == "screen":
			engaged_defs[String(m.def_slot)] = true
			if not obstacles.has(String(m.off_slot)) and String(m.off_slot) != "QB":
				obstacles.append(String(m.off_slot))
	for s in ["LT", "LG", "C", "RG", "RT"]:
		if not obstacles.has(s):
			obstacles.append(s)
	for wd in a.get("wr_defs", []):
		engaged_defs[String(wd)] = true               # tied up with a receiver's block
	# a scrambling quarterback's escorts are solid too; the man each one picked up is steered around every blocker but his own
	var own_blocker: Dictionary = {}
	var e_defs: Array = a.get("escort_defs", [])
	var e_offs: Array = a.get("escort_offs", [])
	var e_named: Array = a.get("escort_named", [])
	var line: Array = ["LT", "LG", "C", "RG", "RT"]
	var solid: Array = e_offs.duplicate()
	if String(a.get("escort_lead", "")) != "":
		solid.append(String(a["escort_lead"]))      # (the man leading him too)
	for ei in e_defs.size():
		own_blocker[String(e_defs[ei])] = String(e_offs[ei])
	for so in solid:
		if not obstacles.has(String(so)):
			obstacles.append(String(so))
	var tackler: String = String(a.get("tackler", ""))
	for dkey in tracks.keys():
		var dk: String = String(dkey)
		if not dk.begins_with("d:") or dk == tackler:
			continue
		if engaged_defs.has(dk.substr(2)):
			continue
		var tr: Array = tracks[dk]
		if tr.size() < 2:
			continue
		var dense: Array = []
		var off: Vector2 = Vector2.ZERO
		for i in range(SEP_STEPS + 1):
			var t: float = float(i) / float(SEP_STEPS)
			var p: Vector2 = sample(tr, t)
			var push: Vector2 = Vector2.ZERO
			# Look ahead along the path: start swerving BEFORE reaching the blocker.
			for k in [0.0, 0.04, 0.08, 0.12]:
				var tf: float = minf(t + float(k), 1.0)
				var pf: Vector2 = sample(tr, tf) + off
				var weight: float = 1.0 - float(k) / 0.16
				for os in obstacles:
					if String(os) == String(own_blocker.get(dk.substr(2), "")):
						continue      # (engaged with him: their contact is scripted)
					if e_named.has(dk.substr(2)) and solid.has(os) and not line.has(String(os)):
						continue      # (a man the log has making the play gets to the quarterback: the escorts do not wall him off)
					var q: Vector2 = sample(tracks["o:" + String(os)], tf)
					var dv: Vector2 = pf - q
					var dist: float = dv.length()
					if dist < SEP_RADIUS:
						var dir: Vector2 = dv / dist if dist > 0.01 else Vector2(0.0, 1.0 if p.y >= q.y else -1.0)
						push += dir * (SEP_RADIUS - dist) * weight
			off += push.limit_length(0.24)      # steer around him progressively (no snapping)
			off *= 0.97                        # and drift back toward the intended path
			var want_p: Vector2 = p + off
			if not dense.is_empty():
				# steering must never make him move faster than a real player can run
				var last_p: Vector2 = dense[dense.size() - 1][1]
				want_p = last_p + (want_p - last_p).limit_length(11.4 * float(a.get("duration", 3.0)) / float(SEP_STEPS))
			dense.append([t, want_p])
		tracks[dk] = dense


# ----------------------------------------------------------------- helpers

static func _init_tracks(a: Dictionary) -> void:
	var tr: Dictionary = a["tracks"]
	for s in OFF_ALIGN:
		tr["o:" + s] = [[0.0, OFF_ALIGN[s]]]
	for s in DEF_ALIGN:
		tr["d:" + s] = [[0.0, DEF_ALIGN[s]]]


static func _k(a: Dictionary, key: String, t: float, pos: Vector2) -> void:
	var track: Array = a["tracks"][key]
	var last: float = float(track[track.size() - 1][0])
	if t <= last + 0.0005:
		return   # this player already has a job at that time; never rewind or teleport him
	track.append([t, pos])


static func _tr(a: Dictionary, key: String) -> Array:
	return a["tracks"][key]


static func _moved(a: Dictionary, key: String) -> bool:
	return (a["tracks"][key] as Array).size() > 1


static func _say(a: Dictionary, t: float, text: String, color: Color) -> void:
	(a["callouts"] as Array).append([t, text, color])


static func _sort_callouts(a: Dictionary) -> void:
	(a["callouts"] as Array).sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))


static func _follow(a: Dictionary, ball: Array, key: String, t0: float, t1: float) -> void:
	var t: float = t0
	while t <= t1 + 0.0001:
		ball.append([t, sample(_tr(a, key), t)])
		t += 0.05
	if float(ball[ball.size() - 1][0]) < t1 - 0.001:
		ball.append([t1, sample(_tr(a, key), t1)])   # always end exactly with the carrier


## Nearest defender who has not been given a job yet (single-key track), or "".
static func _free_helper(a: Dictionary, near: Vector2) -> String:
	var best: String = ""
	var best_d: float = 1e9
	var reserved: Array = a.get("reserved", [])
	for s in DEF_ALIGN:
		var key: String = "d:" + String(s)
		if _moved(a, key) or String(s).begins_with("DE") or String(s).begins_with("DT") or reserved.has(String(s)):
			continue   # a defender with an assignment of his own (help, coverage) is never borrowed
		var dist: float = (DEF_ALIGN[s] as Vector2).distance_to(near)
		if dist < best_d:
			best_d = dist
			best = key
	return best


## Drop every keyframe of a track after time t (never the first), so a later
## assignment can re-route the player from where he was.
static func _truncate(a: Dictionary, key: String, t: float) -> void:
	var track: Array = a["tracks"][key]
	while track.size() > 1 and float(track[track.size() - 1][0]) > t:
		track.pop_back()


## " (with A and B)" when the tackle was shared (the resolver's assist credits).
static func _assist_text(ctx: PlayContext, res: PlayResult) -> String:
	var names: Array = []
	for sl in res.assist_slots:
		var pl: Player = ctx.def_team.player_at(String(sl))
		if pl != null:
			names.append(pl.full_name)
	return "" if names.is_empty() else " (with %s)" % " and ".join(names)


static func _nm(p: Player) -> String:
	return p.full_name


## A "rush" rep that is really the call's built-in zone drop of a linebacker (the offense's bonus is built in).
static func _is_zone_drop(ctx: PlayContext, m: Matchup) -> bool:
	# (by BASE slot: the nickel / dime back who took a linebacker's spot drops into coverage the same way)
	if not ctx.base_d(String(m.def_slot)).begins_with("LB"):
		return false
	var pr: Dictionary = ctx.def_call.get("pass_pairs", {}).get(ctx.base_o(m.off_slot), {})
	return float(pr.get("mod", 0.0)) < 0.0 and not ctx.def_call.get("extra_pairs", {}).has(ctx.base_d(m.def_slot))


static func _is_you(a: Dictionary, m: Matchup) -> bool:
	return a.get("mine") != null and a.get("mine") == m


## One caption per matchup worth mentioning: the user's rep always, plus pancakes
## and blown blocks. Returns nothing; adds callouts at time t.
static func _block_callout(a: Dictionary, m: Matchup, t: float, role: PlayerRole, verb_block: bool) -> void:
	var off_n: String = _nm(m.off_player)
	var def_n: String = _nm(m.def_player)
	if _is_you(a, m):
		var won: bool = role.you_won(m)
		var txt: String = "YOU vs %s: %s" % [off_n if role.side == "defense" else def_n, role.grade_text(m)]
		_say(a, t, txt, C_GOOD if won else C_BAD)
		return
	if m.grade == "DOMINANT WIN":
		_say(a, t, "%s %s %s" % [off_n, ("pancakes" if m.is_pancake() else "drives back") if verb_block else "locks up", def_n], C_GOLD)
	elif m.grade == "BEATEN BADLY":
		_say(a, t, "%s beats %s" % [def_n, off_n], Color(1.0, 0.7, 0.4))


# ---------------------------------------------------------------- penalty

## A pass interference flag on a throw to a receiver: drawn as the real pass play (see _pi_shadow and _pi_overlay).
static func _is_pi_snap(ctx: PlayContext, res: PlayResult) -> bool:
	return (res.penalty_kind == "pi" or res.penalty_kind == "opi") and res.target_slot != "" and String(ctx.off_call.get("type", "")) == "pass" \
			and OFF_ALIGN.has(res.target_slot)


## The pass as it was played before the flag: defensive pass interference is a throw the defender breaks up by grabbing the receiver
## (the man flagged arrives at the ball); offensive pass interference is the catch the flag wipes out (stopped right away by his man,
## never in the end zone) or the throw that falls incomplete.
static func _pi_shadow(ctx: PlayContext, res: PlayResult) -> PlayResult:
	var sh := PlayResult.new()
	sh.target_slot = res.target_slot
	sh.matchups = res.matchups
	sh.seconds = res.seconds
	sh.air_yards = maxi(res.air_yards, 1)
	var cover: String = ""
	for m in ctx.matchups:
		if m.role == "route" and m.off_slot == res.target_slot:
			cover = String(m.def_slot)
			break
	if res.penalty_kind == "pi":
		sh.outcome = "incomplete"
		sh.defended_by = res.penalty_def
	elif res.pi_caught:
		sh.outcome = "complete"
		sh.yards = clampi(sh.air_yards + 1, 1, maxi(98 - ctx.ball_on, 1))
		sh.air_yards = mini(sh.air_yards, sh.yards)
		sh.yac_yards = sh.yards - sh.air_yards
		sh.tackler_slot = cover
	else:
		sh.outcome = "incomplete"
		sh.defended_by = cover      # (he was shoved, but he is still the man at the ball)
	return sh


## The flag over the pass: the pass's own outcome lines go, and the foul, the flag where it happened and the call take their place.
## DPI: the defender grabs the receiver as the ball is in the air. OPI: the receiver pushes off at the break, as the ball is thrown.
static func _pi_overlay(a: Dictionary, ctx: PlayContext, res: PlayResult) -> void:
	var t_c: float = float(a.get("t_catch", 0.6))
	var t_t: float = float(a.get("t_throw", 0.4))
	a["callouts"] = (a["callouts"] as Array).filter(func(c: Array) -> bool: return float(c[0]) < t_c - 0.001)
	var rk: String = "o:" + res.target_slot
	var rp: Player = ctx.off_team.player_at(res.target_slot)
	a["focus"] = rk
	if res.penalty_kind == "pi":
		var fp: Player = ctx.def_team.player_at(res.penalty_def)
		var t_grab: float = lerpf(t_t, t_c, 0.6)
		var fk: String = "d:" + res.penalty_def
		if (a["tracks"] as Dictionary).has(fk) and sample(_tr(a, fk), t_c).distance_to(sample(_tr(a, rk), t_c)) > 1.6:
			# he is not on the receiver yet: he closes from the throw and hangs on him through the catch (_limit_speeds keeps it a run)
			_truncate(a, fk, t_t)
			_k(a, fk, t_grab, sample(_tr(a, rk), t_grab) + Vector2(-0.6, 0.5))
			_k(a, fk, t_c, sample(_tr(a, rk), t_c) + Vector2(-0.5, 0.5))
			_k(a, fk, 1.0, sample(_tr(a, rk), 1.0) + Vector2(-0.6, 0.6))
		_say(a, t_grab, "%s grabs %s before the ball gets there..." % [_nm(fp), _nm(rp)], C_BAD)
		a["flag"] = [t_grab + 0.03, sample(_tr(a, rk), t_grab) + Vector2(0.0, 1.2)]
		_say(a, t_c + 0.02, "FLAG! Defensive pass interference on #%d %s" % [fp.number, _nm(fp)], C_FLAG)
		var spot_txt: String = "Spot foul: ball on the 1, first down" if ctx.ball_on + res.yards >= 99 else "Spot foul: %d yards and a first down" % res.yards
		_say(a, 0.97, spot_txt, C_NEUTRAL)
		return
	var cover_p: Player = null
	for m in ctx.matchups:
		if m.role == "route" and m.off_slot == res.target_slot:
			cover_p = m.def_player
			break
	var t_push: float = maxf(t_t - 0.03, 0.12)
	_say(a, t_push, ("%s pushes off %s at the break..." % [_nm(rp), _nm(cover_p)]) if cover_p != null else ("%s pushes off at the break..." % _nm(rp)), C_BAD)
	a["flag"] = [t_push + 0.04, sample(_tr(a, rk), t_push) + Vector2(0.0, 1.2)]
	if res.pi_caught:
		_say(a, t_c + 0.02, "%s catches it, but the flag is down" % _nm(rp), C_NEUTRAL)
	_say(a, t_c + 0.06, "FLAG! Offensive pass interference on #%d %s" % [rp.number, _nm(rp)], C_FLAG)
	_say(a, 0.97, "The catch is wiped out: 10 yards, replay the down" if res.pi_caught else "10 yards, replay the down", C_NEUTRAL)


static func _penalty(a: Dictionary, ctx: PlayContext, res: PlayResult) -> void:
	a["duration"] = 2.6
	var culprit: Matchup = null
	for m in ctx.matchups:
		if m.off_slot == res.penalty_slot and m.is_blocking():
			culprit = m
			break
	a["ball"] = [[0.0, Vector2(0.3, 0.0)], [0.1, Vector2(-3.6, 0.0)], [1.0, Vector2(-3.6, 0.0)]]
	# the play gets going before the flag: everyone makes their first steps
	for key in a["tracks"]:
		var k: String = String(key)
		var step: Vector2 = Vector2(0.7, 0.0)
		if k.begins_with("o:WR") or k.begins_with("d:CB"):
			step = Vector2(2.5, 0.0)
		elif k == "o:QB":
			step = Vector2(-1.0, 0.0)
		elif k == "o:RB":
			step = Vector2(-0.5, 0.0)
		_k(a, k, 0.25, sample(_tr(a, k), 0.0) + step)
	if culprit == null and res.penalty_kind == "opi":
		# (a first version: the receiver gets into his route and shoves his man; Phase 4 draws the full play)
		var rk: String = "o:" + res.penalty_slot
		var rp: Player = ctx.off_team.player_at(res.penalty_slot)
		_k(a, rk, 0.5, sample(_tr(a, rk), 0.0) + Vector2(5.0, 0.0))
		for m in ctx.matchups:
			if m.role == "route" and m.off_slot == res.penalty_slot:
				var dk2: String = "d:" + String(m.def_slot)
				# he closes on the receiver at a believable pace (a deep safety does not get all the way there), then gets shoved
				var dpos: Vector2 = sample(_tr(a, dk2), 0.25)
				var step2: Vector2 = (sample(_tr(a, rk), 0.5) + Vector2(0.6, 0.0) - dpos).limit_length(4.5)
				_k(a, dk2, 0.5, dpos + step2)
				_k(a, dk2, 0.75, dpos + step2 + Vector2(1.2, 0.6))
				break
		_say(a, 0.4, "%s pushes off..." % _nm(rp), C_BAD)
		a["flag"] = [0.6, sample(_tr(a, rk), 0.5) + Vector2(0.0, 1.2)]
		a["focus"] = rk
		_say(a, 0.65, "FLAG! Offensive pass interference on #%d %s" % [rp.number, _nm(rp)], C_FLAG)
		_say(a, 0.97, "10 yards, replay the down", C_NEUTRAL)
	elif culprit == null and res.penalty_def != "":
		var dk_off: String = "d:" + res.penalty_def
		var dp: Player = ctx.def_team.player_at(res.penalty_def)
		_k(a, dk_off, 0.5, sample(_tr(a, dk_off), 0.0) + Vector2(-1.0, 0.0))   # back behind the line
		var is_pi: bool = res.penalty_kind == "pi"
		_say(a, 0.35, ("%s grabs his man..." if is_pi else "%s jumps the snap...") % _nm(dp), C_BAD)
		a["flag"] = [0.55, sample(_tr(a, dk_off), 0.3) + Vector2(0.0, 1.2)]
		a["focus"] = dk_off
		_say(a, 0.6, "FLAG! %s on #%d %s" % ["Pass interference" if is_pi else "Offside", dp.number, _nm(dp)], C_FLAG)
		_say(a, 0.97, ("%d yards, first down" % res.yards) if is_pi else "5 yards, replay the down", C_NEUTRAL)
	if culprit != null:
		var o_key: String = "o:" + String(culprit.off_slot)
		# the grab happens right at the blocker, wherever his assignment started
		var grab: Vector2 = sample(_tr(a, o_key), 0.25) + Vector2(0.9, 0.0)
		# ...against whichever defender is closest to him (on screens his assigned man is far away)
		var near_slot: String = String(culprit.def_slot)
		var near_d: float = (DEF_ALIGN[near_slot] as Vector2).distance_to(grab)
		for s in DEF_ALIGN:
			var dd: float = (DEF_ALIGN[s] as Vector2).distance_to(grab)
			if dd < near_d - 0.5:
				near_d = dd
				near_slot = String(s)
		var d_key: String = "d:" + near_slot
		var culprit_def: Player = ctx.def_team.player_at(near_slot)
		_k(a, o_key, 0.45, grab - Vector2(0.5, 0.0))
		_k(a, o_key, 0.8, grab + Vector2(-1.6, 0.6))
		_k(a, d_key, 0.45, grab)
		_k(a, d_key, 0.8, grab + Vector2(-2.2, 0.0))
		_say(a, 0.45, "%s blows past %s..." % [_nm(culprit_def), _nm(culprit.off_player)], C_BAD)
		a["flag"] = [0.82, sample(_tr(a, o_key), 0.8) + Vector2(0.0, 1.2)]
		a["focus"] = o_key
		_say(a, 0.85, "FLAG! Holding on #%d %s" % [culprit.off_player.number, _nm(culprit.off_player)], C_FLAG)
		_say(a, 0.97, "10 yards, replay the down", C_NEUTRAL)
		(a["down"] as Dictionary)[d_key] = 2.0
	_sort_callouts(a)


# ------------------------------------------------------------------ run

static func _run(a: Dictionary, ctx: PlayContext, res: PlayResult, role: PlayerRole) -> void:
	var yards: float = float(res.yards)
	var cs: String = res.carrier_slot if res.carrier_slot != "" else "RB"
	var ckey: String = "o:" + cs
	var rb: Player = ctx.off_team.player_at(cs)
	var carry_m: Matchup = null
	var support_m: Matchup = null
	for m in ctx.matchups:
		if m.role == "carry":
			if carry_m == null:
				carry_m = m
			else:
				support_m = m
	var fumbled: bool = res.lines.has("FUMBLE!")
	var explosive: bool = res.explosive
	# the quarterback's own runs: no handoff. A sneak pushes behind the center, a draw shows pass first, the Zone Read keep rides the
	# mesh and goes outside the end he read, power and counter follow the pulling guard (counter: a jab step the other way first)
	var is_qb: bool = cs == "QB"
	var tags: Array = ctx.off_call.get("tags", [])
	var sneak: bool = is_qb and tags.has("sneak")
	var qb_draw: bool = is_qb and tags.has("draw")
	var keep: bool = is_qb and ctx.option_keep
	var counter: bool = is_qb and tags.has("counter")
	var pull_m: Matchup = null
	for pm0 in ctx.matchups:
		if pm0.role == "block" and bool(pm0.meta.get("pull", false)):
			pull_m = pm0
			break
	var q0: Vector2 = OFF_ALIGN["QB"]

	# where the hole opens: average lateral spot of blockers that won
	var wy: float = 0.0
	var wn: int = 0
	for m in ctx.matchups:
		if m.role == "block" and m.won and OFF_ALIGN.has(m.off_slot):
			wy += (OFF_ALIGN[m.off_slot] as Vector2).y
			wn += 1
	var hole_y: float = (wy / float(wn)) * 0.5 if wn > 0 else 0.0

	# who ends the play
	var tackled_early: bool = carry_m != null and not carry_m.won
	var tackler_slot: String = ""
	if tackled_early:
		tackler_slot = String(carry_m.def_slot)
	elif support_m != null and not support_m.won:
		tackler_slot = String(support_m.def_slot)
	var broke_free: bool = support_m != null and support_m.won
	if res.tackler_slot != "":
		tackler_slot = res.tackler_slot   # the resolver decided who made the tackle (stats agree)
	# A stuffed run is ended by the defender who beat his block, not by the carry matchup.
	var penetrator: Matchup = null
	if yards <= 0.0:
		var worst: int = -1
		for m in ctx.matchups:
			if m.role == "block" and not m.won:
				var sev: int = 2 if m.grade == "BEATEN BADLY" else 1
				if res.tackler_slot != "":
					if String(m.def_slot) != res.tackler_slot:
						continue
					sev = 3
				if sev > worst:
					worst = sev
					penetrator = m
		if penetrator != null:
			tackled_early = true
			tackler_slot = String(penetrator.def_slot)
			broke_free = false
	if res.tackler_slot != "" and penetrator == null:
		# a defender who beat his block runs the play down: he sheds the block and goes to the tackle spot
		for pm in ctx.matchups:
			if pm.role == "block" and String(pm.def_slot) == res.tackler_slot:   # won it, or shed it late
				penetrator = pm
				tackled_early = true
				broke_free = false
	var t_end: float = 0.78 if tackled_early else 0.92
	if explosive:
		t_end = 0.95
	# the back's chosen approach bends his path: bounce to the outside, cut back against the flow
	var approach: String = String(ctx.choices.get("rb_approach", "")) if cs == "RB" else ""
	if approach == "bounce":
		hole_y = (hole_y if absf(hole_y) > 1.0 else 2.0) * 1.0 + (4.5 if hole_y >= 0.0 else -4.5)
	elif approach == "cutback":
		hole_y = -hole_y * 0.8 if absf(hole_y) > 1.0 else -3.5
	var edge_y: float = float(ctx.off_call.get("carry", {}).get("edge", 0.0))
	if edge_y != 0.0:
		# a jet sweep: the motion man crosses the formation and keeps going, turning the corner on the FAR edge
		hole_y = edge_y * (-1.0 if (OFF_ALIGN[cs] as Vector2).y >= 0.0 else 1.0)
		if ctx.off_call.get("carry", {}).has("dir"):
			hole_y = edge_y * float(ctx.off_call["carry"]["dir"])   # a pitch goes to the called side
	var read_slot: String = ""
	if is_qb:
		if sneak:
			hole_y = 0.0
		elif keep:
			read_slot = ctx.real_d(String(ctx.off_call.get("option", {}).get("read", "DE_R")))
			var ry: float = (DEF_ALIGN.get(read_slot, Vector2(1.5, 5.5)) as Vector2).y
			hole_y = (1.0 if ry >= 0.0 else -1.0) * (absf(ry) + 2.0)      # outside the end who crashed on the back
		elif pull_m != null and DEF_ALIGN.has(String(pull_m.def_slot)):
			var ty: float = (DEF_ALIGN[String(pull_m.def_slot)] as Vector2).y
			var py: float = (OFF_ALIGN[pull_m.off_slot] as Vector2).y
			hole_y = clampf(ty * 0.6, -4.5, 4.5) if absf(ty) >= 2.0 else (-1.0 if py >= 0.0 else 1.0) * 2.0      # where the puller kicks out
		elif qb_draw:
			hole_y = clampf(hole_y, -2.5, 2.5)
		if hole_y == 0.0 and not sneak:
			hole_y = 1.5
	var rb_end: Vector2 = Vector2(yards, hole_y * 0.6)
	if edge_y != 0.0 or keep:
		rb_end.y = hole_y * 1.05       # a sweep (and the keep) turns the corner and runs UPFIELD out there; it never cuts back into the pile
	var mid_x: float = clampf(yards * 0.4, -1.0, 3.0)
	var hand_pt: Vector2 = Vector2(-3.0, 0.0)
	if float(ctx.off_call.get("carry", {}).get("edge", 0.0)) != 0.0:
		# he takes the ball on the move, already heading to the far side
		hand_pt = Vector2(-2.6, -2.0 * signf((OFF_ALIGN[cs] as Vector2).y))
	var hold_s: float = 0.0      # a beat at the handoff spot: the draw's pass look, the read at the mesh
	var sgn_h: float = 1.0 if hole_y >= 0.0 else -1.0
	if is_qb:
		if sneak:
			hand_pt = q0 + Vector2(0.5, 0.0)
		elif qb_draw:
			hand_pt = q0 + Vector2(-1.4, 0.0)
			hold_s = 0.5
		elif keep:
			hand_pt = q0 + Vector2(0.3, sgn_h * 0.4)
			hold_s = 0.3
		elif counter:
			hand_pt = q0 + Vector2(0.2, -sgn_h * 0.9)
		else:
			hand_pt = q0 + Vector2(0.4, sgn_h * 0.6)
	var hole_pt: Vector2 = Vector2(mid_x, hole_y)
	if is_qb and yards < 0.0:
		hole_pt.x = minf(hole_pt.x, yards + 1.0)      # he starts deep: a loss is a man meeting him early, not a pile driving him back
	if sneak:
		hole_pt = Vector2(clampf(yards - 0.8, -0.9, 0.0), 0.0)
		rb_end = Vector2(yards, 0.0)
	var hug: Vector2 = Vector2(-1.2, 0.9)

	var blocked: Dictionary = {}
	for m in ctx.matchups:
		if m.role == "block":
			blocked[String(m.def_slot)] = true
	var support_slot: String = String(support_m.def_slot) if support_m != null else ""
	var pile_x: float = clampf(yards, -0.6, 2.0)      # a sneak: where the pile ends up (a longer one: he pops out of it and runs on)

	# The back on a quarterback run leads through the hole (the keep: he carries out the dive fake and occupies the man the call has
	# on him; a sneak: he closes in behind and pushes). He meets his man on that man's way to the ball, unless the log has that man
	# making the play (the tackle, an assist, a missed tackle): then he gets by him.
	var lead_m: Matchup = null
	var lead: Dictionary = {}
	if is_qb:
		for lm in ctx.matchups:
			if lm.kind == "rb_lead_block" and OFF_ALIGN.has(lm.off_slot) and DEF_ALIGN.has(String(lm.def_slot)):
				lead_m = lm
	if lead_m != null and not sneak:
		var l0: Vector2 = OFF_ALIGN[lead_m.off_slot]
		var ld0: Vector2 = DEF_ALIGN[String(lead_m.def_slot)]
		var way: Array = []
		var meet_l: Vector2
		if keep:
			way = [q0 + Vector2(0.7, -sgn_h * 0.2), Vector2(0.2, -sgn_h * 1.6)]      # the mesh, then the dive fake into the line
			meet_l = Vector2(1.6, -sgn_h * 1.8)
		elif counter:
			way = [l0 + Vector2(0.8, -sgn_h * 2.0)]      # sells the fake the other way, then cuts off the backside
			meet_l = Vector2(1.4, -sgn_h * 2.8)
		else:
			way = [Vector2(-0.8, hole_y * 0.8)]
			meet_l = Vector2(maxf(hole_pt.x + 1.8, 1.6), hole_y * 0.8)
		var plen: float = _path_len(l0, way + [meet_l])
		var s_l: float = maxf(maxf(plen / (speed_of(lead_m.off_player) * 0.95), ld0.distance_to(meet_l) / (speed_of(lead_m.def_player) * 0.9)), 0.6)
		var plays: bool = String(lead_m.def_slot) == res.tackler_slot or res.assist_slots.has(String(lead_m.def_slot)) or res.broken.has(String(lead_m.def_slot))
		var doubled: bool = blocked.has(String(lead_m.def_slot))      # a lineman has him already
		lead = {"way": way, "meet": meet_l, "s": s_l, "len": plen, "plays": plays and not doubled, "doubled": doubled}
		if not plays:
			blocked[String(lead_m.def_slot)] = true

	# --- TIMING, solved in seconds from real speeds. The back must be able to run his path
	# and the tackler must be able to get to the spot where the back ends up.
	var v_rb: float = speed_of(rb) * 0.97
	var s1: float = maxf(0.35 if is_qb else 0.6, (OFF_ALIGN[cs] as Vector2).distance_to(hand_pt) / v_rb * 1.08)
	var s2: float = s1 + hold_s + maxf(0.5 if sneak else 0.7, hand_pt.distance_to(hole_pt) / v_rb * 1.08)
	var s_end: float = maxf(s2 + hole_pt.distance_to(rb_end) / v_rb, 2.8 if tackled_early else 3.2)
	if sneak:
		s_end = maxf(s2 + hole_pt.distance_to(rb_end) / v_rb, 2.2)      # a push at the line, over quickly
	if not lead.is_empty() and not bool(lead["plays"]):
		s_end = maxf(s_end, float(lead["s"]) + 0.3)

	# Receivers block downfield: each one runs at the defender over him and they engage. A won block
	# seals that defender away from the play; a lost one only delays him.
	var wr_pairs: Array = []        # {m, meet, t_s, push}
	var wr_lost: Dictionary = {}
	var budget_s: float = maxf(s_end, 3.0) * 0.78
	for wm in ctx.matchups:
		if wm.role != "wr_block" or blocked.has(String(wm.def_slot)) or (lead_m != null and wm == lead_m):
			continue
		var wd: String = String(wm.def_slot)
		if not res.touchdown and (wd == res.tackler_slot or res.assist_slots.has(wd) or res.broken.has(wd)):
			continue      # the log has him making the play: he slipped the receiver's block (it is not drawn as an engagement)
		var w0: Vector2 = OFF_ALIGN[wm.off_slot]
		var d_0: Vector2 = DEF_ALIGN[wm.def_slot]
		var vw: float = speed_of(wm.off_player) * 0.92
		var vdef: float = speed_of(wm.def_player) * 0.9
		var meet: Vector2 = d_0 + Vector2(-0.6, 0.0)
		if w0.distance_to(meet) / vw > budget_s:
			meet = w0 + (meet - w0).limit_length(vw * budget_s * 0.9)
		var t_s: float = maxf(0.55, maxf(w0.distance_to(meet) / vw, d_0.distance_to(meet) / vdef))
		if t_s > budget_s:
			continue   # cannot get there in time: he just runs downfield
		var push: float = 2.0 if wm.won else -1.0
		if wm.grade == "DOMINANT WIN":
			push = 3.2
		elif wm.grade == "BEATEN BADLY":
			push = -2.0
		wr_pairs.append({"m": wm, "meet": meet, "t_s": t_s, "push": push})
		if wm.won:
			blocked[String(wm.def_slot)] = true
		else:
			wr_lost[String(wm.def_slot)] = true

	# The defender with the best chance of reaching the spot makes the tackle (unless a fumble / TD).
	if not res.touchdown:
		var best_slot: String = ""
		var best_need: float = 1e9
		for s in DEF_ALIGN:
			if blocked.has(s) and not (penetrator != null and String(penetrator.def_slot) == String(s)):
				continue
			if String(s) == support_slot and broke_free:
				continue   # he just got beaten; he cannot be the one to run him down
			var vd: float = speed_of(ctx.def_team.player_at(String(s)))
			var need: float = 0.3 + (DEF_ALIGN[s] as Vector2).distance_to(rb_end + hug) / (0.95 * vd)
			if wr_lost.has(String(s)):
				need += 1.0   # he had to fight off a receiver first
			if need < best_need:
				best_need = need
				best_slot = String(s)
		if tackler_slot != "" and penetrator == null and res.tackler_slot == "":
			if blocked.has(tackler_slot):
				tackler_slot = best_slot   # the named man is tied up with a blocker (e.g. a pulling guard)
			else:
				# keep the matchup's named tackler unless he is hopelessly out of position
				var vn: float = speed_of(ctx.def_team.player_at(tackler_slot))
				var need_named: float = 0.3 + (DEF_ALIGN[tackler_slot] as Vector2).distance_to(rb_end + hug) / (0.95 * vn)
				if need_named > best_need + 1.5 and best_slot != "":
					tackler_slot = best_slot
		elif tackler_slot == "":
			tackler_slot = best_slot
		if tackler_slot != "":
			var vt: float = speed_of(ctx.def_team.player_at(tackler_slot))
			s_end = maxf(s_end, 0.3 + (DEF_ALIGN[tackler_slot] as Vector2).distance_to(rb_end + hug) / (0.95 * vt) + (1.2 if wr_lost.has(tackler_slot) else 0.0))
		for bsl in res.broken:      # a man he makes miss gets to him on the way (most of the way through the run)
			if DEF_ALIGN.has(String(bsl)) and String(bsl) != tackler_slot:
				var vb: float = speed_of(ctx.def_team.player_at(String(bsl)))
				s_end = maxf(s_end, (0.3 + (DEF_ALIGN[bsl] as Vector2).distance_to(rb_end) / (0.95 * vb)) / 0.8)
		for asl in res.assist_slots:      # a man in on the tackle gets there with the tackler (shedding a block first, if he has one)
			if DEF_ALIGN.has(String(asl)):
				var va: float = speed_of(ctx.def_team.player_at(String(asl)))
				s_end = maxf(s_end, 0.3 + (DEF_ALIGN[asl] as Vector2).distance_to(rb_end) / (0.95 * va) + (0.6 if blocked.has(String(asl)) or wr_lost.has(String(asl)) else 0.0))
	if tackler_slot != "" and DEF_ALIGN.has(tackler_slot):
		hug = _hug_for(DEF_ALIGN[tackler_slot], rb_end)      # he wraps up the man on the side he came from
	var dur: float = maxf(s_end / t_end, 3.4)
	a["duration"] = dur
	var scale: float = 3.4 / dur     # blocks and decoys keep their natural pace in seconds
	var t1: float = s1 / dur
	var t2: float = s2 / dur

	# RB: handoff, hole, (burst), finish (the quarterback on his own run: his first steps, the draw's pass look, the mesh)
	_k(a, ckey, t1, hand_pt)
	if hold_s > 0.0:
		_k(a, ckey, t1 + hold_s / dur, hand_pt + Vector2(0.15, 0.0))
	_k(a, ckey, t2, hole_pt)
	if explosive:
		_k(a, ckey, t2 + (t_end - t2) * 0.5, hole_pt.lerp(rb_end, 0.5) + Vector2(0.0, hole_y * 0.2))
	_k(a, ckey, t_end, rb_end)
	a["focus"] = ckey

	a["tackler"] = "d:" + tackler_slot if (tackler_slot != "" and not res.touchdown and not fumbled) else ""

	# QB hands off
	if cs != "QB":
		_k(a, "o:QB", 0.12 * scale, Vector2(-3.6, 0.6))
		_k(a, "o:QB", 0.5 * scale, Vector2(-3.2, 1.2))
	if sneak:
		for bs in ["RB", "FB"]:      # the backs close in behind and push the pile
			if OFF_ALIGN.has(bs):
				_k(a, "o:" + bs, 0.35 * scale, Vector2(q0.x - 0.6, 0.6 if bs == "RB" else -0.6))
				_k(a, "o:" + bs, t_end, Vector2(yards - 1.1, 0.6 if bs == "RB" else -0.6))

	# blocks (contact timing grows with how deep the defender is)
	for m in ctx.matchups:
		if m.role != "block":
			continue
		var d0: Vector2 = DEF_ALIGN[m.def_slot]
		var push: float = 1.8 if m.won else -1.2
		if m.grade == "DOMINANT WIN":
			push += 1.5
		elif m.grade == "BEATEN BADLY":
			push -= 1.0
		var t_hit: float = (0.28 + clampf(d0.x / 9.0, 0.0, 1.0) * 0.2) * scale
		var contact: Vector2 = Vector2(d0.x - 0.9, d0.y)
		var okey: String = "o:" + String(m.off_slot)
		var dkey: String = "d:" + String(m.def_slot)
		if bool(m.meta.get("pull", false)):
			# a puller drops back off the line and runs behind the others to his man: the time is his real running time
			var o_p: Vector2 = OFF_ALIGN[m.off_slot]
			var behind: Vector2 = Vector2(-1.4, lerpf(o_p.y, contact.y, 0.55))
			var run_len: float = o_p.distance_to(behind) + behind.distance_to(contact)
			var t_run: float = run_len / maxf(speed_of(m.off_player) * 1.02, 4.0) / dur
			t_hit = clampf(maxf(t_hit, t_run), 0.3, maxf(t_end - 0.12, 0.35))
			_k(a, okey, t_hit * o_p.distance_to(behind) / maxf(run_len, 0.1), behind)
		var d_hit: Vector2 = d0 + Vector2(-0.3, 0.0)
		if sneak:
			# the wedge: the line comes together on the center and moves the pile with the quarterback (or is driven back). A man off the
			# ball (a linebacker filling the gap) is met at the line, not four yards downfield: the play is a one-yard push.
			contact.y = clampf(d0.y * 0.75, -3.6, 3.6)
			if d0.x >= 2.5:
				contact.x = maxf(pile_x, 0.0) + 0.5
			d_hit = Vector2(contact.x + 0.95, contact.y)
			var d_end: float = maxf(pile_x + 0.45, d_hit.x + 0.6) if m.won else d_hit.x - 0.4
			push = d_end - 0.95 - contact.x
		_k(a, okey, t_hit, contact)
		_k(a, okey, t_end, contact + Vector2(push, 0.0))
		_k(a, dkey, t_hit, d_hit)
		if penetrator != null and m == penetrator:
			_k(a, dkey, t_end, rb_end + hug)
		elif res.assist_slots.has(String(m.def_slot)) and String(m.def_slot) != tackler_slot and not res.touchdown and not fumbled and not sneak:
			# in on the tackle: he sheds the block and runs to the ball (an intercept line), arriving with the tackler
			var agb: Vector2 = hug.rotated(1.2 if d0.y >= 0.0 else -1.2) * 1.2
			_chase(a, dkey, ckey, d0 + Vector2(-0.3, 0.0), speed_of(m.def_player) * 0.97, agb, t_end, dur, true, minf(t_hit + 0.12, t_end - 0.1), true, true)
			_k(a, dkey, t_end, rb_end + agb)
		elif sneak:
			_k(a, dkey, t_end, Vector2(contact.x + push + 0.95, contact.y))
		else:
			_k(a, dkey, t_end, d0 + Vector2(push, 0.0))
		_block_callout(a, m, t_hit + 0.02, role, true)
		if m.grade == "DOMINANT WIN":
			(a["down"] as Dictionary)[dkey] = t_hit + 0.12
		elif m.grade == "BEATEN BADLY":
			(a["down"] as Dictionary)[okey] = t_hit + 0.12

	# the back on the quarterback's run (see `lead` above). A man a lineman already has: the back joins the block (a double team).
	if not lead.is_empty():
		var lk: String = "o:" + String(lead_m.off_slot)
		var ldk: String = "d:" + String(lead_m.def_slot)
		var t_meet: float = minf(float(lead["s"]) / dur, t_end - 0.05)
		var meet_l2: Vector2 = lead["meet"]
		var doubled: bool = bool(lead.get("doubled", false))
		var prev_l: Vector2 = OFF_ALIGN[lead_m.off_slot]
		if doubled and _moved(a, ldk):
			for _it in 2:      # (where the man is when the back can get there)
				var dpos: Vector2 = sample(_tr(a, ldk), t_meet)
				meet_l2 = dpos + Vector2(-0.9, 0.9 if dpos.y <= hole_y else -0.9)
				var need_l: float = _path_len(prev_l, (lead["way"] as Array) + [meet_l2]) / (speed_of(lead_m.off_player) * 0.95) / dur
				t_meet = clampf(maxf(t_meet, need_l), 0.1, t_end - 0.02)
		var acc: float = 0.0
		var len_l: float = _path_len(prev_l, (lead["way"] as Array) + [meet_l2])
		for w in lead["way"]:
			acc += prev_l.distance_to(w)
			prev_l = w
			_k(a, lk, t_meet * acc / maxf(len_l, 0.1), w)
		if doubled:
			_k(a, lk, t_meet, meet_l2)
			_k(a, lk, t_end, sample(_tr(a, ldk), t_end) + (meet_l2 - sample(_tr(a, ldk), t_meet)))
		elif bool(lead["plays"]):
			_k(a, lk, t_meet, meet_l2)      # the man he was after is already by him, on his way to the ball
			_k(a, lk, t_end, meet_l2 + Vector2(0.8, 0.0))
		else:
			var push_l: float = 1.2 if lead_m.won else -0.6
			_k(a, lk, t_meet, meet_l2 + Vector2(-0.4, 0.0))
			_k(a, ldk, t_meet, meet_l2 + Vector2(0.5, 0.0))
			_k(a, lk, t_end, meet_l2 + Vector2(-0.4 + push_l, 0.0))
			_k(a, ldk, t_end, meet_l2 + Vector2(0.5 + push_l, 0.0))
			_block_callout(a, lead_m, t_meet + 0.02, role, false)

	# receivers block downfield
	var wr_engaged: Dictionary = {}   # defender slot -> contact point (for a lost block, he then pursues)
	for pr in wr_pairs:
		var wm2: Matchup = pr["m"]
		var okw: String = "o:" + String(wm2.off_slot)
		var dkw: String = "d:" + String(wm2.def_slot)
		var meet_pt: Vector2 = pr["meet"]
		if wm2.won:
			a["wr_defs"] = a.get("wr_defs", []) + [String(wm2.def_slot)]
		var t_h: float = float(pr["t_s"]) / dur
		var push_w: float = float(pr["push"])
		_k(a, okw, t_h, meet_pt + Vector2(-0.5, 0.0))
		_k(a, dkw, t_h, meet_pt + Vector2(0.4, 0.0))
		if wm2.won:
			_k(a, okw, t_end, meet_pt + Vector2(-0.5 + push_w, 0.0))
			_k(a, dkw, t_end, meet_pt + Vector2(0.4 + push_w, 0.0))
		else:
			_k(a, okw, t_end, meet_pt + Vector2(-0.5 + push_w, 0.0))
			wr_engaged[String(wm2.def_slot)] = meet_pt + Vector2(0.4, 0.0)
		_block_callout(a, wm2, t_h + 0.02, role, false)
		if wm2.grade == "DOMINANT WIN":
			(a["down"] as Dictionary)[dkw] = t_h + 0.12
		elif wm2.grade == "BEATEN BADLY":
			(a["down"] as Dictionary)[okw] = t_h + 0.12
	if cs != "RB" and OFF_ALIGN.has("RB") and not _moved(a, "o:RB"):
		# the back leads the sweep on the edge
		_k(a, "o:RB", 0.5 * scale, Vector2(-1.0, signf(hole_y) * 3.0))
		_k(a, "o:RB", t_end, Vector2(yards * 0.6, signf(hole_y) * 5.0))
	for s in _extra_slots():
		if _moved(a, "o:" + s):
			continue
		var w0: Vector2 = OFF_ALIGN[s]
		_k(a, "o:" + s, 0.6 * scale, w0 + Vector2(4.5, -w0.y * 0.1))
	if not _moved(a, "o:TE"):
		_k(a, "o:TE", 0.5 * scale, OFF_ALIGN["TE"] + Vector2(1.0, 0.0))

	# Unblocked defenders pursue at their own speed. The tackler reaches the carrier, a beaten
	# defender grasps at air behind him, everyone else runs flat out and trails the play.
	var i: int = 0
	var reach_s: float = maxf(s_end - 0.3, 0.5)
	var los: float = pile_x + 1.4 if sneak else 1.2      # where a chaser waits while the carrier is still behind the blockers
	for s in DEF_ALIGN:
		if blocked.has(s):
			continue
		var d1: Vector2 = DEF_ALIGN[s]
		var vd2: float = speed_of(ctx.def_team.player_at(String(s)))
		var key: String = "d:" + String(s)
		var assist_me: bool = res.assist_slots.has(String(s)) and String(s) != tackler_slot and not res.touchdown and not fumbled
		if sneak and yards <= 2.5 and not wr_engaged.has(String(s)):
			# the pile: everyone closes on it from the front (nobody runs through the wedge); the tackler and the men in on it get to the ball
			var pg: Vector2 = Vector2(pile_x + 2.6 + 0.5 * float(i % 2), clampf(d1.y * 0.35, -2.6, 2.6))
			if String(s) == tackler_slot and not res.touchdown:
				pg = rb_end + hug
			elif assist_me:
				pg = rb_end + Vector2(1.0, 1.0 if i % 2 == 0 else -1.0)
			_k(a, key, 0.25 * scale, d1 + (pg - d1).limit_length(0.5))
			_k(a, key, t_end, d1 + (pg - d1).limit_length(vd2 * reach_s))
			i += 1
			continue
		var t_from: float = 0.0
		if keep and String(s) == read_slot:
			# the end he read crashed down on the back at the mesh, then has to turn and chase the quarterback
			var crash: Vector2 = Vector2(1.4, d1.y * 0.45)
			crash = d1 + (crash - d1).limit_length(vd2 * t1 * dur * 0.9)
			_k(a, key, t1, crash)
			d1 = crash
			t_from = t1
		var goal: Vector2
		if String(s) == tackler_slot and not res.touchdown:
			goal = rb_end + hug
		elif String(s) == support_slot and broke_free and not assist_me:
			goal = d1 + ((rb_end + Vector2(-3.0, 1.8)) - d1).limit_length(vd2 * reach_s)
		else:
			var trail: Vector2 = Vector2(-1.6 - 0.5 * float(i % 3), -0.8 + 0.8 * float(i % 3))
			goal = d1 + ((rb_end + trail) - d1).limit_length(vd2 * reach_s)
		if wr_engaged.has(String(s)):
			# he fought off the receiver's block, then chases from there (never faster than he can run)
			var from_pt: Vector2 = wr_engaged[String(s)]
			var t_free: float = float(_tr(a, key)[_tr(a, key).size() - 1][0])
			var left_s: float = maxf((t_end - t_free) * dur, 0.3)
			var away_e: Vector2 = from_pt - rb_end
			var tgt: Vector2 = rb_end + hug if String(s) == tackler_slot and not res.touchdown else rb_end + (away_e.normalized() * 1.8 if away_e.length() > 0.8 else Vector2(-1.8, -0.8))
			if assist_me:
				tgt = rb_end + hug.rotated(1.2 if i % 2 == 0 else -1.2) * 1.2
			_k(a, key, t_end, from_pt + (tgt - from_pt).limit_length(vd2 * left_s * 0.9))
			i += 1
			continue
		if String(s) == tackler_slot and not res.touchdown:
			# the tackler closes on the carrier along an intercept line, not along a straight line to where the play will end
			_chase(a, key, ckey, d1, vd2 * 0.97, hug, t_end, dur, true, t_from, is_qb, true)
			_k(a, key, t_end, goal)
		elif assist_me and not (late_pursuit and _pursuit_rep(ctx, String(s)) != null and t_from == 0.0 and not (String(s) == support_slot and broke_free)):
			# in on the tackle: he closes on the carrier from another angle and gets there with the tackler (the safety he made
			# miss too: he recovers and is in on it)
			var ag: Vector2 = hug.rotated(1.2 if i % 2 == 0 else -1.2) * 1.2
			_chase(a, key, ckey, d1, vd2 * 0.97, ag, t_end, dur, true, t_from, true, true, los)
			_k(a, key, t_end, rb_end + ag)
		elif t_from > 0.0:
			_chase(a, key, ckey, d1, vd2 * 0.95, Vector2(-1.6, 0.8), t_end, dur, false, t_from, true, true, los)
		else:
			# everyone else chases the ball carrier where he is NOW (not where the engine will leave him), at his own speed
			var chase_trail: Vector2 = Vector2(-3.0, 1.8) if (String(s) == support_slot and broke_free) else Vector2(-1.6 - 0.5 * float(i % 3), -0.8 + 0.8 * float(i % 3))
			if sneak:
				chase_trail = Vector2(1.2 + 0.4 * float(i % 2), -1.4 + 1.4 * float(i % 3))      # out of a sneak they meet him from the front
			var prep: Matchup = _pursuit_rep(ctx, String(s))
			if late_pursuit and prep != null and not res.touchdown and not (String(s) == support_slot and broke_free):
				# a defender with a free-chase rep who did NOT make the tackle: he arrives when his rep says he does
				_late_pursuit(a, key, ckey, d1, vd2, t_end, dur, prep, res.assist_slots.has(String(s)), rb_end, 1.0 if i % 2 == 0 else -1.0)
			elif String(s).begins_with("S_") and not (String(s) == support_slot and broke_free):
				# a safety coming up finishes ON the carrier (in the pile), not off to one side of him
				_chase(a, key, ckey, d1, vd2 * 0.95, Vector2(-0.5, 0.3 * (1.0 if i % 2 == 0 else -1.0)), t_end, dur, true, 0.0, false, true, los)
			else:
				_chase(a, key, ckey, d1, vd2 * 0.95, chase_trail, t_end, dur, false, 0.0, false, true, los)
		i += 1

	# the men the log says he made miss: each gets to him on his way and goes down beside him
	var rb_n: String = _nm(rb)
	if true:      # (a fumble too: the misses came before it)
		var nb: int = 0
		var bseen: Dictionary = {}
		for bs in res.broken:
			var bk: String = "d:" + String(bs)
			if String(bs) == tackler_slot or bseen.has(bs) or res.assist_slots.has(bs) or not (a["tracks"] as Dictionary).has(bk):
				continue
			bseen[bs] = true
			var lo: float = t2 if not tackled_early else maxf(t1, t2 - 0.1)
			var t_m: float = _miss_at(a, ctx, bk, ckey, lo + (t_end - lo) * (0.15 + 0.2 * float(nb)), t_end - 0.06, 1.0 if nb % 2 == 0 else -1.0)
			if t_m >= 0.0:
				_say(a, t_m, "%s breaks %s's tackle" % [rb_n, _nm(ctx.def_team.player_at(String(bs)))], C_GOLD)
			nb += 1

	# captions and ball
	if approach != "":
		var lbl: Dictionary = {"bounce": "bounces it outside", "cutback": "cuts back against the flow", "press": "presses the line", "downhill": "hits it downhill"}
		if lbl.has(approach):
			_say(a, t2, "%s %s" % [rb_n, lbl[approach]], C_NEUTRAL)
	_say(a, 0.06, _run_open_caption(ctx, rb_n, sneak, qb_draw, keep, read_slot, pull_m) if is_qb else "Snap. %s takes the handoff" % rb_n, C_NEUTRAL)
	if qb_draw:
		_say(a, t1 + hold_s / dur, "%s takes off on the draw" % rb_n, C_NEUTRAL)
	if penetrator != null:
		_say(a, t2, "%s shoots through the line" % _nm(penetrator.def_player), C_BAD)
	elif carry_m != null:
		if tackled_early:
			_say(a, t2, "%s is met by %s" % [rb_n, _nm(carry_m.def_player)], C_BAD)
		elif yards >= 3.0:
			_say(a, t2, "%s gets past %s" % [rb_n, _nm(carry_m.def_player)], C_GOOD)
	if explosive:
		_say(a, t2 + (t_end - t2) * 0.3, "EXPLOSIVE RUN! %s breaks free and is gone" % rb_n, C_GOLD)
	elif broke_free:
		_say(a, t_end - 0.12, "%s breaks free and makes %s miss" % [rb_n, _nm(support_m.def_player)], C_GOLD)

	var ball: Array = [[0.0, Vector2(0.3, 0.0)], [0.1 * scale, Vector2(-3.6, 0.5)], [0.2 * scale, Vector2(-3.2, 0.3)]]
	if is_qb:
		ball = [[0.0, Vector2(0.3, 0.0)], [0.06 * scale, q0 + Vector2(0.3, 0.0)]]      # the snap: his ball from the start
		_follow(a, ball, ckey, 0.06 * scale + 0.01, t_end)
	else:
		_follow(a, ball, ckey, maxf(t1, 0.2 * scale + 0.02), t_end)
	var td: bool = res.touchdown
	if fumbled:
		var pop: Vector2 = rb_end + Vector2(0.6, 0.9)
		ball.append([t_end + 0.02, pop])
		ball.append([1.0, pop + Vector2(0.4, 0.4)])
		var rec_slot: String = tackler_slot if tackler_slot != "" else "LB_L"
		if res.outcome == "fumble_lost":
			_say(a, t_end, "FUMBLE! Recovered by %s" % _nm(ctx.def_team.player_at(rec_slot)), C_BAD)
		else:
			_say(a, t_end, "FUMBLE! %s falls on it" % rb_n, C_GOLD)
	elif td:
		_say(a, t_end, "%s crosses the goal line: TOUCHDOWN!" % rb_n, C_GOOD)
	else:
		var who: String = _nm(ctx.def_team.player_at(tackler_slot)) if tackler_slot != "" else "the defense"
		_say(a, t_end, "%s tackled by %s%s: %s" % [rb_n, who, _assist_text(ctx, res), _gain(res.yards)], C_NEUTRAL)
		if tackler_slot != "":
			(a["down"] as Dictionary)[ckey] = t_end
	a["ball"] = ball


## The opening caption of the quarterback's own run: what the play is (the log's words).
static func _run_open_caption(ctx: PlayContext, qn: String, sneak: bool, draw: bool, keep: bool, read_slot: String, pull_m: Matchup) -> String:
	if sneak:
		return "Snap. %s sneaks it behind %s" % [qn, _nm(ctx.off_team.player_at("C"))]
	if draw:
		return "Snap. %s drops back to pass... it is a draw" % qn
	if keep and read_slot != "":
		return "Snap. %s reads %s and keeps it" % [qn, _nm(ctx.def_team.player_at(read_slot))]
	if pull_m != null:
		return "Snap. %s follows %s on %s" % [qn, _nm(pull_m.off_player), String(ctx.off_call.get("name", "the run"))]
	return "Snap. %s keeps it on %s" % [qn, String(ctx.off_call.get("name", "the run"))]


## A man the log says the carrier made miss (a broken tackle, a spy he beat): he leaves his path in time to get to the carrier at the
## first moment he can between t_lo and t_hi, lunges at him from one side and goes down there. Returns the time of the miss (-1: no track).
static func _miss_at(a: Dictionary, ctx: PlayContext, key: String, ckey: String, t_lo: float, t_hi: float, side: float, t_min: float = 0.05) -> float:
	var tr: Array = _tr(a, key)
	var ct: Array = _tr(a, ckey)
	if tr.is_empty() or ct.is_empty():
		return -1.0
	var dur: float = float(a["duration"])
	var v: float = speed_of(ctx.def_team.player_at(key.substr(2))) * 0.97
	t_hi = maxf(t_hi, t_lo)
	var t_m: float = t_hi
	var t_b: float = 0.05
	var found: bool = false
	for n in 13:
		var t: float = lerpf(t_lo, t_hi, float(n) / 12.0)
		var tb: float = t - 0.06
		while tb > t_min:
			if _track_at(tr, tb).distance_to(_track_at(ct, t)) <= v * (t - tb) * dur:
				break
			tb -= 0.02
		if tb > t_min:
			t_m = t
			t_b = tb
			found = true
			break
	if not found:
		t_b = maxf(t_min, 0.05)
	var cpt: Vector2 = _track_at(ct, t_m)
	var dirc: Vector2 = _track_at(ct, minf(t_m + 0.03, 1.0)) - _track_at(ct, maxf(t_m - 0.03, 0.0))
	dirc = dirc.normalized() if dirc.length() > 0.05 else Vector2(1.0, 0.0)
	var perp: Vector2 = Vector2(-dirc.y, dirc.x) * side
	var p_b: Vector2 = _track_at(tr, t_b)
	var from_dir: Vector2 = (p_b - cpt).normalized() if p_b.distance_to(cpt) > 0.3 else perp
	var at: Vector2 = cpt + from_dir * 0.75 + perp * 0.25      # he lunges from where he came
	at = p_b + (at - p_b).limit_length(v * (t_m - t_b) * dur)
	var nt: Array = []
	for kf in tr:
		if float(kf[0]) < t_b - 0.001:
			nt.append(kf)
	nt.append([t_b, p_b])
	for i in range(1, 5):
		nt.append([t_b + (t_m - t_b) * float(i) / 4.0, p_b.lerp(at, float(i) / 4.0)])
	var fall: Vector2 = at + perp * 0.4 - dirc * 0.5      # he grabs at air and goes down behind the carrier
	var t_f: float = minf(t_m + 0.12, 1.0)
	if t_f > t_m + 0.001:
		nt.append([t_f, fall])
	if t_f < 1.0:
		nt.append([1.0, fall])
	a["tracks"][key] = nt
	(a["down"] as Dictionary)[key] = minf(t_m + 0.04, 1.0)
	a["misses"] = a.get("misses", []) + [key]
	return t_m


## The defender credited with a breakup is at the ball when it gets there: he closes from wherever his path had him, at a sprint
## (up to 1.15x his speed, 11.5 yd/s at most), starting early enough to cover the ground. He stays there afterwards.
static func _arrive_at_ball(a: Dictionary, ctx: PlayContext, slot: String, ball_pt: Vector2, t_catch: float, dur: float) -> void:
	var key: String = "d:" + slot
	if slot == "" or not (a["tracks"] as Dictionary).has(key):
		return
	var v: float = minf(speed_of(ctx.def_team.player_at(slot)) * 1.15, 11.5)      # a closing burst, still a believable speed
	var tr: Array = _tr(a, key)
	var t_from: float = clampf(t_catch - 0.45 / dur * 1.0, 0.2, t_catch - 0.05)
	# start earlier when the ground to cover needs it (never before 0.25 of the play)
	for _i in 6:
		var d_need: float = sample(tr, t_from).distance_to(ball_pt)
		var t_need: float = d_need / v / dur
		if t_catch - t_from >= t_need or t_from <= 0.25:
			break
		t_from = maxf(0.25, t_catch - t_need - 0.02)
	var p0: Vector2 = sample(tr, t_from)
	_truncate(a, key, t_from)
	_k(a, key, t_from, p0)
	var p1: Vector2 = p0 + (ball_pt - p0).limit_length(v * (t_catch - t_from) * dur)
	_k(a, key, t_catch, p1)
	_k(a, key, 1.0, p1 + (ball_pt - p1).limit_length(1.5))


## Where a tackler wraps up the carrier: on the side he came from (a safety from downfield is in front of the carrier, a lineman
## shooting through from the line is behind him), a little to one side, never on the same spot as another man.
static func _hug_for(start: Vector2, end_pt: Vector2) -> Vector2:
	var d: Vector2 = start - end_pt
	if d.length() < 0.5:
		return Vector2(-0.8, 0.6)
	var off: Vector2 = d.normalized() * 0.9
	if absf(off.y) < 0.4:
		off.y += 0.45 * (signf(d.y) if absf(d.y) > 0.05 else 1.0)
	return off


## Where a track is at time t (linear between keyframes).
static func _track_at(tr: Array, t: float) -> Vector2:
	if tr.is_empty():
		return Vector2.ZERO
	if t <= float(tr[0][0]):
		return tr[0][1]
	for i in range(1, tr.size()):
		if t <= float(tr[i][0]):
			var t0: float = float(tr[i - 1][0])
			var t1: float = float(tr[i][0])
			var u: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			return (tr[i - 1][1] as Vector2).lerp(tr[i][1], u)
	return tr[tr.size() - 1][1]


## Pursuit: from his spot, a defender runs at the carrier's CURRENT position (plus a trailing offset) in short legs, never faster than
## `speed` yd/s. One who is already ahead of the carrier closes to a spot in front of him instead of running through him.
static func _chase(a: Dictionary, key: String, carrier_key: String, start: Vector2, speed: float, trail: Vector2, t_end: float, dur: float, meet: bool = false, t_start: float = 0.0, intercept: bool = false, hold_los: bool = false, los_x: float = 1.2) -> void:
	var pos: Vector2 = start
	var steps: int = 12
	var t_prev: float = t_start
	var ctr: Array = _tr(a, carrier_key)
	var stopped_behind: bool = meet and _track_at(ctr, t_end).x < los_x - 0.4      # a stop behind the line: the tackler goes through to him
	if t_start > 0.0:
		_k(a, key, t_start, start)      # holds his spot until he breaks
	for n in range(1, steps + 1):
		var t: float = t_start + (t_end - t_start) * float(n) / float(steps)
		var cp: Vector2 = _track_at(ctr, t)
		if intercept:
			# a pursuit angle: he runs at the first spot on the carrier's path he can get to, not at where the carrier is now
			var ti: float = t_end
			for k2 in 11:
				var tc: float = lerpf(t, t_end, float(k2) / 10.0)
				if pos.distance_to(_track_at(ctr, tc)) <= speed * maxf(tc - t_prev, 0.0) * dur:
					ti = tc
					break
			cp = _track_at(ctr, ti)
		var target: Vector2 = cp + trail
		if not meet:
			# he closes on the side he comes from (a man downfield of the carrier stays in front of him, one behind trails him), so
			# the pursuit fans out around the ball instead of piling up on one spot behind it
			var away: Vector2 = pos - cp
			if away.length() > 0.8:
				var spread: float = trail.length() * (0.6 if away.x > 0.0 else 1.0)      # one coming from downfield closes right up to him
				target = cp + away.normalized() * spread + Vector2(0.0, trail.y * 1.8)
		var was_ahead: bool = pos.x > cp.x + 0.3
		if hold_los and not stopped_behind and pos.x > los_x - 0.4 and (not meet or (cp.x < los_x - 0.4 and absf(target.y) < 5.5 and n < steps)):
			target.x = maxf(target.x, los_x)      # on his side of the line he waits there: he does not run back through the blockers
		pos += (target - pos).limit_length(speed * (t - t_prev) * dur)
		if was_ahead and not meet:
			pos.x = maxf(pos.x, cp.x + 0.5)      # one who is still in front of the carrier stays in front (he does not run past him)
		_k(a, key, t, pos)
		t_prev = t


## A defender chasing a carrier who is going to score: he closes on him at his own speed (leading him), and the moment he is in reach he is
## beaten: he stumbles for a beat, then trails the carrier at full speed. One who starts behind the carrier simply runs him down in vain.
static func _td_chase(a: Dictionary, key: String, carrier_key: String, start: Vector2, v: float, t_start: float, dur: float, side: float) -> void:
	var pos: Vector2 = start
	var t_prev: float = t_start
	var engaged: float = -1.0
	_k(a, key, t_start, pos)
	for n in range(1, 15):
		var t: float = t_start + (1.0 - t_start) * float(n) / 14.0
		var ctrack: Array = _tr(a, carrier_key)
		var cp: Vector2 = _track_at(ctrack, t)
		var speed: float = v
		var target: Vector2 = _track_at(ctrack, minf(t + 0.08, 1.0))
		if engaged >= 0.0:
			target = cp + Vector2(-1.5, side * 0.9)
			if (t - engaged) * dur < 0.35:
				speed = v * 0.35      # lunges and misses, off balance for a beat
		elif pos.distance_to(cp) < 1.1:
			engaged = t
		pos += (target - pos).limit_length(speed * (t - t_prev) * dur)
		_k(a, key, t, pos)
		t_prev = t


## A touchdown does not end on the goal line: the carrier runs on into the end zone and pulls up a few yards deep, and the ball goes
## with him. The play is cut off where he crosses and extended in seconds; everyone else on the field eases to a stop from the speed he
## had at that moment (the chasers give up, the blockers stop), so nobody freezes the instant the ball breaks the plane.
static var td_finish: bool = true      # (a test switch: off = the old ending, the carrier stops on the goal line)


static func _td_finish(a: Dictionary, ctx: PlayContext, res: PlayResult) -> void:
	if not td_finish or not res.touchdown or (a["ball"] as Array).is_empty():
		return
	if res.lines.has("FUMBLE!"):
		return      # (he fell on his own fumble in the end zone: that is drawn as it is, the man on the loose ball)
	var goal_x: float = float(100 - ctx.ball_on)
	var tracks: Dictionary = a["tracks"]
	var ball_end: Vector2 = (a["ball"] as Array)[(a["ball"] as Array).size() - 1][1]
	var ckey: String = ""
	var best: float = 1.5      # the carrier is the offensive player the ball ends with
	for k in tracks:
		var tr0: Array = tracks[k]
		if not String(k).begins_with("o:") or tr0.is_empty():
			continue
		var d: float = (tr0[tr0.size() - 1][1] as Vector2).distance_to(ball_end)
		if d < best:
			best = d
			ckey = String(k)
	if ckey == "":
		return
	var ctr: Array = tracks[ckey]
	if (ctr[ctr.size() - 1][1] as Vector2).x < goal_x - 0.6:
		return      # (he never got there in the drawing: leave it)
	var t_g: float = -1.0      # when he breaks the plane WITH the ball (a receiver's route can cross it before the throw gets there)
	var steps: int = 400
	for i in range(steps + 1):
		var tt: float = float(i) / float(steps)
		var cp: Vector2 = sample(ctr, tt)
		if cp.x >= goal_x - 0.05 and sample(a["ball"], tt).distance_to(cp) < 1.0:
			t_g = tt
			break
	if t_g < 0.0:
		return
	var dur: float = float(a["duration"])
	var dt: float = 0.12 / dur      # (velocity measured over the last ~0.12 s before he crosses)
	var vel_of := func(tr: Array) -> Vector2:
		return (sample(tr, t_g) - sample(tr, maxf(t_g - dt, 0.0))) / maxf(minf(dt, t_g) * dur, 0.001)
	var cv: Vector2 = vel_of.call(ctr)
	var c_speed: float = clampf(cv.length(), 4.0, 9.5)
	var c_dir: Vector2 = (Vector2(1.0, 0.0) * 1.5 + (cv.normalized() if cv.length() > 0.5 else Vector2.ZERO)).normalized()
	var room: float = goal_x + 8.5 - sample(ctr, t_g).x      # (a catch already deep in the end zone: he has less room before the end line)
	var deep: float = minf(clampf(c_speed * 0.55, 3.0, 5.0), room)      # yards on before he stops (the end zone is 10 deep)
	if deep < 0.6:
		return
	var coast_s: float = 2.0 * deep / c_speed              # an even slow-down from his speed to a stop
	var hold_s: float = 0.45                               # a beat standing in the end zone with the ball
	var new_dur: float = t_g * dur + coast_s + hold_s
	# where everyone is and how fast he is going when the carrier crosses
	var at_g: Dictionary = {}
	for k in tracks:
		var tr1: Array = tracks[k]
		if tr1.is_empty():
			continue
		var v1: Vector2 = vel_of.call(tr1)
		at_g[k] = [sample(tr1, t_g), v1.limit_length(9.5)]
		_truncate(a, String(k), t_g)
		if float(tr1[tr1.size() - 1][0]) < t_g - 0.0005:
			tr1.append([t_g, at_g[k][0]])
	var ball: Array = a["ball"]
	while ball.size() > 1 and float(ball[ball.size() - 1][0]) > t_g:
		ball.pop_back()
	_rescale(a, dur, new_dur)
	var t0: float = t_g * dur / new_dur
	for tk in ["t_throw", "t_catch", "t_tuck", "rush_arrive"]:      # (the play's own marks are fractions of its length too)
		if a.has(tk):
			a[tk] = float(a[tk]) * dur / new_dur
	var n: int = 6
	var order: Array = at_g.keys()      # the offense first: a defender easing up keeps off the linemen as they ease up too
	order.sort_custom(func(x, y) -> bool: return String(x).begins_with("o:") and not String(y).begins_with("o:"))
	var line: Array = ["o:LT", "o:LG", "o:C", "o:RG", "o:RT"]
	for k in order:
		var p0: Vector2 = at_g[k][0]
		var v0: Vector2 = at_g[k][1]
		var is_c: bool = String(k) == ckey
		if is_c:
			v0 = c_dir * c_speed
		var stop_s: float = coast_s if is_c else clampf(v0.length() / 7.0, 0.3, coast_s + hold_s)
		for i in range(1, n + 1):
			var s: float = stop_s * float(i) / float(n)
			var u: float = s / stop_s
			var pos: Vector2 = p0 + v0 * stop_s * (u - 0.5 * u * u)      # constant deceleration to a stop
			if not is_c:
				pos.x = minf(pos.x, maxf(goal_x + 9.5, p0.x))      # (nobody runs on out the back of the end zone; a route already past it stays put)
			_k(a, String(k), t0 + s / new_dur, pos)
		_k(a, String(k), 1.0, sample(_tr(a, String(k)), 1.0))
		if String(k).begins_with("d:"):
			_keep_off_line(a, String(k), line, t0)
	_follow(a, a["ball"], ckey, t0 + 0.01, 1.0)      # (_rescale made a new ball array)


## A defender easing up after a touchdown does not run into the linemen as they ease up too: his track from `t0` on is sampled densely and
## the moment a step would take him inside a yard of a lineman he pulls up where he is (at the pile) and stays there. Blockers are solid;
## _separate has already done this for the play before the touchdown.
static func _keep_off_line(a: Dictionary, key: String, line: Array, t0: float) -> void:
	var tracks: Dictionary = a["tracks"]
	var tr: Array = tracks[key]
	var steps: int = 40
	var out: Array = []
	for kf in tr:
		if float(kf[0]) < t0 - 0.0005:
			out.append(kf)
	var held: bool = false
	var last: Vector2 = sample(tr, t0)
	for i in range(steps + 1):
		var t: float = t0 + (1.0 - t0) * float(i) / float(steps)
		var pos: Vector2 = last if held else sample(tr, t)
		if not held:
			for lk in line:
				if tracks.has(lk) and pos.distance_to(sample(tracks[lk], t)) < 1.0 and i > 0:
					held = true
					pos = last
					break
		last = pos
		out.append([t, pos])
	tracks[key] = out


static var late_pursuit: bool = true      # (a test switch: off = the old behaviour, every free chaser is at the ball when it ends)


## The free-chase ("pursuit") rep of a defender on this run, or null.
static func _pursuit_rep(ctx: PlayContext, slot: String) -> Matchup:
	for m in ctx.matchups:
		if m.role == "pursuit" and String(m.def_slot) == slot and m.rolled:
			return m
	return null


## A defender who ran the play down but did not make the tackle (the DL or a linebacker did). He reads, then runs at full speed, and ARRIVES after the
## stop by an amount his rep sets: right behind the tackler when he won it dominantly, a step late when he won, late and at a bad angle when he lost,
## and not at all (several yards off) when he lost it badly. A man in on the tackle (an assist) arrives with the tackler.
## (The matchup grade is the offense's: "BEATEN BADLY" is the defender winning big.)
static func _late_pursuit(a: Dictionary, key: String, carrier_key: String, start: Vector2, v: float, t_end: float, dur: float, pm: Matchup, assisted: bool, rb_end: Vector2, side: float) -> void:
	var lag: float = 0.3
	var trail: Vector2 = Vector2(0.3, 0.5 * side)      # (x is downfield: a late man from deep comes up on the carrier from the front)
	if assisted:
		lag = 0.0
		trail = Vector2(-0.2, 0.6 * side)
	else:
		match String(pm.grade):
			"BEATEN BADLY":
				lag = 0.5
				trail = Vector2(0.3, 0.5 * side)
			"LOSS":
				lag = 0.75
				trail = Vector2(0.9, 1.3 * side)
			"WIN":
				lag = 1.0
				trail = Vector2(1.6, 2.6 * side)
			"DOMINANT WIN":
				lag = 1.4
				trail = Vector2(3.0, 4.0 * side)
	var arrive_s: float = minf(t_end * dur + lag, 0.985 * dur)
	var d_est: float = start.distance_to(rb_end + trail) * 1.1
	# he runs the whole way, a little slower the later his rep says he is (never below a jog), and is there when the rep says
	var floor_v: float = 0.7 if (assisted or String(pm.grade) == "BEATEN BADLY") else 0.55      # a man in on the play never jogs
	var v_eff: float = clampf(d_est / maxf(arrive_s, 0.5), v * floor_v, v * 0.97)
	_chase(a, key, carrier_key, start, v_eff, trail, arrive_s / dur, dur, true, 0.0, assisted, true)      # (only runs use it: he holds the line; in on it: a pursuit angle)


## When does this defender first get to the ball carrier (within 1.6 yd) after the catch? (normalized time, 99 = never)
static func arrival(a: Dictionary, def_key: String, carrier_key: String) -> float:
	if not (a["tracks"] as Dictionary).has(def_key) or not (a["tracks"] as Dictionary).has(carrier_key):
		return 99.0
	var tr: Array = a["tracks"][def_key]
	var ct: Array = a["tracks"][carrier_key]
	var t0: float = maxf(float(a.get("t_catch", 0.3)), 0.05) + 0.12 / maxf(float(a["duration"]), 1.0)      # (a man already standing by the receiver at the catch has not "arrived": give it a beat)
	var i0: int = int(ceil(t0 * 200.0))
	for i in range(i0, 201):
		var t: float = float(i) / 200.0
		if _track_at(tr, t).distance_to(_track_at(ct, t)) <= 1.6:
			if (a["down"] as Dictionary).has(def_key) and float((a["down"] as Dictionary)[def_key]) <= t:
				return 99.0      # he was knocked down before he got there
			return t
	return 99.0


## When the credited tackler makes contact: the first time he is within 1.6 yd of the carrier, else the moment he is closest (he wraps him up from a bit further).
static func contact_time(a: Dictionary, def_key: String, carrier_key: String) -> float:
	var t: float = arrival(a, def_key, carrier_key)
	if t < 99.0:
		return t
	if not (a["tracks"] as Dictionary).has(def_key) or not (a["tracks"] as Dictionary).has(carrier_key):
		return 99.0
	var tr: Array = a["tracks"][def_key]
	var ct: Array = a["tracks"][carrier_key]
	var best: float = 1e9
	var best_t: float = 1.0
	for i in range(int(maxf(float(a.get("t_catch", 0.3)), 0.05) * 200.0), 201):
		var tt: float = float(i) / 200.0
		var d: float = _track_at(tr, tt).distance_to(_track_at(ct, tt))
		if d < best - 0.02:
			best = d
			best_t = tt
	return best_t


## The engine has decided who made the tackle and who was in on it; the animation must show exactly that. Every other defender is kept off the
## ball carrier until the credited tackler has him (a man with an assist arrives with him, the rest a beat later), so nobody visibly beats the
## tackler to the ball. A defender who was already close at the catch (the man in coverage) eases away rather than jumping.
static func _enforce_order(a: Dictionary, ctx: PlayContext, res: PlayResult) -> void:
	if res.touchdown or res.tackler_slot == "" or (res.lines.has("FUMBLE!") and not res.rec_fumble):      # (a catch fumbled away is still tackled first)
		return
	var cs: String = ""
	if res.pass_outcome() == "complete":
		cs = res.target_slot
	elif res.outcome == "run":
		cs = res.carrier_slot if res.carrier_slot != "" else "RB"
	if cs == "" or not (a["tracks"] as Dictionary).has("o:" + cs):
		return
	var ck: String = "o:" + cs
	var t_c: float = contact_time(a, "d:" + res.tackler_slot, ck)
	if t_c >= 99.0:
		return
	var dur: float = float(a["duration"])
	for k in (a["tracks"] as Dictionary).keys():
		if not String(k).begins_with("d:") or String(k) == "d:" + res.tackler_slot or (a.get("misses", []) as Array).has(String(k)):
			continue      # (a man he made miss has already been to him and is down)
		var held: bool = false
		for bm in ctx.matchups:
			if bm.role == "block" and "d:" + String(bm.def_slot) == String(k):
				held = true      # engaged with his blocker: he is not pursuing, and pushing him off the carrier would tear him off the block
		if (a.get("escort_defs", []) as Array).has(String(k).substr(2)):
			held = true      # blocked by a man escorting the scrambling quarterback
		if held and not res.assist_slots.has(String(k).substr(2)):
			continue
		var assist: bool = res.assist_slots.has(String(k).substr(2))
		if assist and arrival(a, String(k), ck) >= 99.0:
			_bring_in(a, String(k), ck, t_c, speed_of(ctx.def_team.player_at(String(k).substr(2))))      # he is credited with an assist: he has to be there
			continue
		var t_limit: float = (t_c - 0.06 / dur) if assist else (t_c + 0.35 / dur)
		if arrival(a, String(k), ck) >= t_limit:
			continue
		_hold_off(a, String(k), ck, t_limit, 1.9 if assist else 2.2)


## A defender the engine credits with an assist who never gets near the carrier: he runs to him (as fast as he can) and arrives with the tackler.
static func _bring_in(a: Dictionary, key: String, carrier_key: String, t_c: float, v: float) -> void:
	var tr: Array = a["tracks"][key]
	var ct: Array = a["tracks"][carrier_key]
	var dur: float = float(a["duration"])
	var t_start: float = maxf(float(a.get("t_catch", 0.3)), 0.05)
	var p0: Vector2 = _track_at(tr, t_start)
	var cpt: Vector2 = _track_at(ct, t_c)
	var goal: Vector2 = cpt + ((p0 - cpt).normalized() * 0.9 if p0.distance_to(cpt) > 0.5 else Vector2(-0.7, 0.6))      # from the side he comes from
	var run_s: float = p0.distance_to(goal) / maxf(v * 0.95, 1.0)
	var t0: float = maxf(t_start, t_c - run_s / dur)      # he breaks as late as he can and still be there
	var nt: Array = []
	for kf in tr:
		if float(kf[0]) <= t0:
			nt.append(kf)
	var from: Vector2 = _track_at(tr, t0)
	if nt.is_empty() or float(nt[nt.size() - 1][0]) < t0 - 0.001:
		nt.append([t0, from])
	var reach: float = v * 0.95 * (t_c - t0) * dur      # he runs as fast as he can: if he is too far he ends short rather than teleporting
	var end_pt: Vector2 = from + (goal - from).limit_length(reach)
	var steps: int = 8
	for i in range(1, steps + 1):
		var f: float = float(i) / float(steps)
		nt.append([t0 + (t_c - t0) * f, from.lerp(end_pt, f)])
	nt.append([1.0, end_pt])
	a["tracks"][key] = nt


## Rewrites a defender's track so he stays at least `dmin` yards from the carrier until `t_limit` (after the catch only). The push is smoothed
## so he eases off the carrier instead of jumping.
static func _hold_off(a: Dictionary, key: String, carrier_key: String, t_limit: float, dmin: float) -> void:
	var tr: Array = a["tracks"][key]
	var ct: Array = a["tracks"][carrier_key]
	if tr.is_empty():
		return
	var t_start: float = maxf(float(a.get("t_catch", 0.3)), 0.05)
	var d_catch: float = _track_at(tr, t_start).distance_to(_track_at(ct, t_start))
	var ts: Array = []
	var orig: Array = []
	var disp: Array = []
	var t: float = float(tr[0][0])
	var fade: float = 0.12      # after the limit the push eases out instead of ending in a jump
	var last_push: Vector2 = Vector2.ZERO
	var ref_dir: Vector2 = Vector2.ZERO      # the side he came from: he stays on it (never swings through the carrier to the other side)
	while t < minf(t_limit + fade, 1.0):
		var p: Vector2 = _track_at(tr, t)
		var push: Vector2 = Vector2.ZERO
		if t > t_limit:
			push = last_push * (1.0 - (t - t_limit) / fade)
		elif t >= t_start:
			var c: Vector2 = _track_at(ct, t)
			var allowed: float = lerpf(minf(d_catch, dmin), dmin, clampf((t - t_start) / 0.07, 0.0, 1.0))
			var d: float = p.distance_to(c)
			if d < allowed:
				var dir: Vector2 = (p - c).normalized() if d > 0.05 else Vector2.ZERO
				if ref_dir == Vector2.ZERO:
					ref_dir = dir if dir != Vector2.ZERO else Vector2(0.8, 0.6)
				elif dir == Vector2.ZERO or dir.dot(ref_dir) < 0.3:
					dir = ref_dir
				if dir == Vector2.ZERO:
					dir = ref_dir
				push = c + dir * allowed - p
			last_push = push
		ts.append(t)
		orig.append(p)
		disp.append(push)
		t += 0.02
	var nt: Array = []
	for i in ts.size():
		var sm: Vector2 = Vector2.ZERO
		var n: int = 0
		for k in range(maxi(i - 3, 0), mini(i + 4, ts.size())):
			sm += disp[k]
			n += 1
		nt.append([ts[i], (orig[i] as Vector2) + sm / float(maxi(n, 1))])
	for kf in tr:
		if float(kf[0]) > minf(t_limit + fade, 1.0) and (nt.is_empty() or float(kf[0]) > float((nt[nt.size() - 1] as Array)[0]) + 0.001):
			nt.append(kf)
	if nt.size() < 2:
		return
	a["tracks"][key] = nt


static func _gain(y: int) -> String:
	if y > 0:
		return "gain of %d" % y
	if y < 0:
		return "loss of %d" % -y
	return "no gain"


# ------------------------------------------------------------------ pass

const ROUTE_DEFAULT := {"short": "slant", "medium": "dig", "deep": "go"}


## Waypoints of a route AFTER the starting spot; the last one is where the ball is caught.
## x is downfield, y lateral; "outside" is away from the middle of the field.
static func _route_plan(rtype: String, start: Vector2, depth: float, screen: bool) -> Array:
	if screen:
		return [Vector2(-4.5, 5.0), Vector2(depth, 9.0)]
	var s: float = 1.0 if start.y >= 0.0 else -1.0
	var y0: float = start.y
	var d: float = maxf(depth, 1.5)
	if d < 4.0 and ["post", "dig", "sail", "wheel", "out", "curl", "seam", "go", "corner", "fade", "whip", "shallow", "choice"].has(rtype):
		rtype = "flat"
	var pts: Array = []
	match rtype:
		"go":
			pts = [Vector2(d * 0.5, y0 - s * 0.5), Vector2(d, y0 - s * 1.5)]
		"seam":
			pts = [Vector2(d * 0.35, y0 - s * 0.2), Vector2(d * 0.7, y0 - s * 1.2), Vector2(d, y0 - s * 1.6)]
		"dig":
			pts = [Vector2(d, y0 - s * 0.5), Vector2(d, y0 - s * 7.0)]
		"post":
			pts = [Vector2(d * 0.6, y0 - s * 1.0), Vector2(d, y0 - s * 6.0)]
		"out":
			pts = [Vector2(d, y0 - s * 0.3), Vector2(d, y0 + s * 5.0)]
		"sail":
			pts = [Vector2(d * 0.6, y0), Vector2(d, y0 + s * 5.5)]
		"wheel":
			pts = [Vector2(1.2, y0 + s * 4.0), Vector2(d * 0.55, y0 + s * 7.0), Vector2(d, y0 + s * 7.5)]
		"curl":
			pts = [Vector2(d + 2.0, y0 - s * 0.5), Vector2(d, y0 - s * 1.2)]
		"flat":
			pts = [Vector2(maxf(1.0, d * 0.3), y0 + s * 3.0), Vector2(d, y0 + s * 8.0)]
		"drag":
			pts = [Vector2(1.5, y0 - s * 1.0), Vector2(d, y0 - s * 9.0)]
		"corner":   # up the field, then to the pylon
			pts = [Vector2(d * 0.65, y0 - s * 0.3), Vector2(d, y0 + s * 5.5)]
		"fade":     # release outside and go up the sideline
			pts = [Vector2(d * 0.45, y0 + s * 1.0), Vector2(d, y0 + s * 2.4)]
		"spot":     # settle in the soft spot between the defenders
			pts = [Vector2(d * 0.8, y0 - s * 1.0), Vector2(d, y0 - s * 2.4)]
		"stick":    # stem, stop and turn to the quarterback
			pts = [Vector2(d, y0 - s * 0.2), Vector2(d, y0 + s * 0.8)]
		"texas":    # back or slot: to the flat, then back inside at an angle
			pts = [Vector2(1.5, y0 + s * 1.5), Vector2(d, y0 - s * 3.5)]
		"swing":    # back swings out behind the line
			pts = [Vector2(-1.2, y0 + s * 4.5), Vector2(d, y0 + s * 9.5)]
		"whip":     # fake inside, then break outside
			pts = [Vector2(d * 0.6, y0 - s * 2.5), Vector2(d, y0 + s * 4.5)]
		"shallow":  # shallow cross
			pts = [Vector2(2.0, y0 - s * 3.0), Vector2(d, y0 - s * 14.0)]
		"choice":   # read the defender: sit or break
			pts = [Vector2(d, y0 - s * 0.6), Vector2(d, y0 - s * 3.6)]
		_:   # slant
			pts = [Vector2(1.5, y0), Vector2(d, y0 - s * minf(d * 0.9, 8.0))]
	for i in pts.size():
		var p: Vector2 = pts[i]
		p.y = clampf(p.y, -24.0, 24.0)
		pts[i] = p
	return pts


static func _route_type(meta: Dictionary) -> String:
	var t: String = String(meta.get("route", ""))
	if t == "":
		t = String(ROUTE_DEFAULT.get(String(meta.get("class", "short")), "slant"))
	return t


static func _path_len(start: Vector2, pts: Array) -> float:
	var total: float = 0.0
	var prev: Vector2 = start
	for p in pts:
		total += prev.distance_to(p)
		prev = p
	return total


## The side a scramble breaks to: away from the man the log names (the rusher who got to him, the blitzer he beat), else away from the
## first rusher who beat his man, else either side.
static func scramble_side(ctx: PlayContext, res: PlayResult) -> float:
	var from: String = res.scramble_by
	if from == "":
		for m in ctx.matchups:
			if m.role == "rush" and m.rolled and not m.won:
				from = String(m.def_slot)
				break
	if from != "" and DEF_ALIGN.has(from) and absf((DEF_ALIGN[from] as Vector2).y) > 0.3:
		return -signf((DEF_ALIGN[from] as Vector2).y)
	return 1.0 if res.yards % 2 == 0 else -1.0


## Where a scramble ends: the yards the engine gave him, out to the side he broke to, outside the tackle box and wider the longer he runs
## (a sideline exit: at the sideline).
static func scramble_end(ctx: PlayContext, res: PlayResult) -> Vector2:
	var side: float = scramble_side(ctx, res)
	if res.lines.has("He gets out of bounds."):
		return Vector2(float(res.yards), side * SIDELINE_Y)
	return Vector2(float(res.yards), side * clampf(7.5 + absf(float(res.yards)) * 0.35, 7.5, 16.0))


## A scramble's path from the pocket to the end spot: (nobody open and nobody on him: he steps up first) out of the pocket outside the
## tackle box, then upfield past the edge.
static func scramble_path(ctx: PlayContext, res: PlayResult, drop_x: float, end_pt: Vector2) -> Array:
	var side: float = signf(end_pt.y) if end_pt.y != 0.0 else 1.0
	var pts: Array = []
	if res.scramble_kind == "covered" and res.scramble_by == "":
		pts.append(Vector2(drop_x + 2.0, side * 1.0))
	pts.append(Vector2(drop_x + 1.2, side * 5.8))
	if end_pt.x > -0.6:
		pts.append(Vector2(-0.6, side * 7.2))
	pts.append(end_pt)
	return pts


## Solves the pace of a pass play IN SECONDS from real speeds, so that
##  - the target can run his route to where the ball arrives (deep balls take longer),
##  - the ball can travel there at BALL_SPEED,
##  - after a catch he can run the extra yards the result says he gained, and
##  - the defender who ends the play can really get to that spot by then.
## Returns {dur, t_throw, t_catch, tackler ("d:SLOT" or ""), final (Vector2)}.
static func _plan_pass_timing(ctx: PlayContext, res: PlayResult, play: Dictionary, drop_x: float,
		quick: bool, is_screen: bool) -> Dictionary:
	var dur_default: float = 3.4 if quick else 3.9
	var throw_s: float = 0.8 if quick else 1.3
	if is_screen:
		throw_s = 1.0
	var fallback: Dictionary = {"dur": dur_default, "t_throw": throw_s / dur_default,
			"t_catch": (throw_s + 0.9) / dur_default, "tackler": "", "final": Vector2.ZERO}
	if res.scramble:
		# he tucks it when he would have thrown and runs to where the engine stopped him (t_throw = when he takes off)
		# he holds until the rush gets there (the rushers' own arrival time), then runs the path at his speed
		# (the run itself is timed by _scramble, which re-times the whole play in seconds)
		var dur_s: float = dur_default
		var go_s: float = throw_s + 0.35
		for em in ctx.matchups:
			if em.kind == "qb_escape" and em.won and res.scramble_kind == "escape" and DEF_ALIGN.has(String(em.def_slot)):
				var dq: float = (DEF_ALIGN[String(em.def_slot)] as Vector2).distance_to(Vector2(drop_x - 0.6, 0.4))
				go_s = maxf(go_s, dq / (maxf(speed_of(em.def_player), 6.0) * 1.1) + 0.05)      # the blitzer has to get there to be beaten
		dur_s = maxf(dur_s, go_s / 0.62)
		return {"dur": dur_s, "t_throw": throw_s / dur_s, "t_catch": minf((throw_s + 0.9) / dur_s, 0.9),      # (routes keep their normal pace)
				"tackler": ("d:" + res.tackler_slot) if res.tackler_slot != "" else "", "final": scramble_end(ctx, res), "t_go": go_s / dur_s}
	var tslot: String = res.target_slot
	var read: Dictionary = {}
	for rd in play["reads"]:
		if String(rd["slot"]) == tslot:
			read = rd
	if read.is_empty():
		# a check-down receiver is not a read on the play: use the route he was given
		for cm in ctx.matchups:
			if cm.role == "route" and String(cm.off_slot) == tslot and not cm.meta.is_empty():
				read = cm.meta
	if tslot == "" or read.is_empty():
		return fallback

	var recv: Player = ctx.off_team.player_at(tslot)
	var start: Vector2 = OFF_ALIGN[tslot]
	var complete: bool = res.pass_outcome() == "complete"
	var catch_x: float = float(res.air_yards) if complete else float(read.get("depth", 6))
	var plan_pts: Array = _route_plan(_route_type(read), start, catch_x, is_screen)
	var catch_pt: Vector2 = plan_pts[plan_pts.size() - 1]
	var y_end: float = catch_pt.y
	var v_r: float = speed_of(recv)
	var route_len: float = _path_len(start, plan_pts)
	var flight_s: float = maxf(0.4, Vector2(drop_x, 0.0).distance_to(catch_pt) / BALL_SPEED)
	var tc: float = maxf(throw_s + flight_s, route_len / (v_r * 0.92) + 0.15)
	var te: float = tc + 1.0
	var tackler: String = ""
	var final_pt: Vector2 = Vector2.ZERO

	if complete:
		final_pt = Vector2(float(res.yards), y_end + (1.0 if y_end >= 0.0 else -1.0))
		te = maxf(tc + 0.4, tc + catch_pt.distance_to(final_pt) / (v_r * 0.95) + 0.1)
		if not res.touchdown:
			var busy: Dictionary = {}
			var open_target: bool = false
			for m in ctx.matchups:
				if m.role == "rush" or m.role == "screen":
					busy[String(m.def_slot)] = true
				elif m.role == "route" and m.off_slot == tslot:
					open_target = m.won
			var goal: Vector2 = final_pt + Vector2(-1.2, 0.9)
			var cover_slot: String = ctx.cover_def(tslot)
			var best_slot: String = ""
			var best_need: float = 1e9
			var cover_need: float = 1e9
			for s in DEF_ALIGN:
				if busy.has(s):
					continue
				var vd: float = speed_of(ctx.def_team.player_at(String(s)))
				if String(s) == cover_slot:
					vd = maxf(vd, v_r * STICKY_SPEED)   # coverage men run stride for stride with their man
				var need: float
				if String(s) == cover_slot:
					var offs: Vector2 = Vector2(-1.4, 0.6) if open_target else Vector2(0.4, 0.5)
					need = (tc - 0.4) + (catch_pt + offs).distance_to(goal) / (0.95 * vd)
					cover_need = need
				else:
					need = 0.3 + (DEF_ALIGN[s] as Vector2).distance_to(goal) / (0.95 * vd)
				if need < best_need:
					best_need = need
					best_slot = String(s)
			# The resolver names who makes the tackle (the stats use the same man); the timing adapts to him.
			if res.tackler_slot != "" and DEF_ALIGN.has(res.tackler_slot):
				var ns: String = res.tackler_slot
				var vn: float = speed_of(ctx.def_team.player_at(ns))
				var need_n: float
				if ns == cover_slot:
					vn = maxf(vn, v_r * STICKY_SPEED)
					need_n = (tc - 0.4) + (catch_pt + (Vector2(-1.4, 0.6) if open_target else Vector2(0.4, 0.5))).distance_to(goal) / (0.95 * vn)
				else:
					need_n = 0.3 + (DEF_ALIGN[ns] as Vector2).distance_to(goal) / (0.95 * vn)
				tackler = "d:" + ns
				te = maxf(te, need_n)
			# Otherwise: the man covering him makes the tackle if he can get there in reasonable time;
			# the defender best placed to run him down does.
			elif cover_need < 1e8 and cover_need <= maxf(te, best_need) + 1.5:
				tackler = "d:" + cover_slot
				te = maxf(te, cover_need)
			elif best_slot != "":
				tackler = "d:" + best_slot
				te = maxf(te, best_need)
	# A completion ends when the tackle happens: stretching it to a minimum length would make the
	# receiver slow to a crawl after the catch. Other plays keep their natural minimum.
	var dur: float = maxf(2.6, te / 0.98) if (complete and tackler != "") else maxf(dur_default, te / 0.98)
	return {"dur": dur, "t_throw": (tc - flight_s) / dur, "t_catch": tc / dur, "tackler": tackler, "final": final_pt}


## Re-times an animation built for `old_dur` seconds to `new_dur` (every key keeps its time in seconds); keys past the new end are cut at it.
static func _rescale(a: Dictionary, old_dur: float, new_dur: float) -> void:
	var f: float = old_dur / maxf(new_dur, 0.1)
	var cut := func(tr: Array) -> Array:
		var out: Array = []
		for i in tr.size():
			var t2: float = float(tr[i][0]) * f
			if t2 <= 1.0:
				out.append([t2, tr[i][1]])
			else:
				if i > 0 and float(out[out.size() - 1][0]) < 1.0:
					var t_prev: float = float(tr[i - 1][0]) * f
					var u: float = (1.0 - t_prev) / maxf(t2 - t_prev, 0.0001)
					out.append([1.0, (tr[i - 1][1] as Vector2).lerp(tr[i][1], u)])
				break
		return out
	for k in (a["tracks"] as Dictionary).keys():
		a["tracks"][k] = cut.call(a["tracks"][k])
	a["ball"] = cut.call(a["ball"])
	for c in a["callouts"]:
		c[0] = minf(float(c[0]) * f, 0.99)
	for dk in (a["down"] as Dictionary).keys():
		a["down"][dk] = minf(float(a["down"][dk]) * f, 1.0)
	var fl: Array = a.get("flag", [])
	if fl.size() == 2:
		fl[0] = minf(float(fl[0]) * f, 0.99)
	if a.has("stunt"):
		for sk in ["t_c", "t_l"]:
			a["stunt"][sk] = minf(float(a["stunt"][sk]) * f, 1.0)
	a["duration"] = new_dur


## A scramble, from the tuck on. Everything before it is the pass play as drawn (the drop, the rush, the routes, the coverage). He takes
## off when the rush gets to him (an unblocked blitzer: as he makes him miss), out the side away from the man the log names, outside the
## tackle box and upfield to the spot the engine gave him. The play is re-timed in seconds so that everyone the log names really gets there:
## the tackler (on a slide: the man who touches him down; at the sideline: the man who pushes him out), the men in on it, the men he made
## miss (a broken tackle, the spy he beat). Everyone else breaks on him when he tucks it: the rush turns and chases (the men he left behind
## trail him), coverage comes off the receivers, and the receivers stop their routes and turn to block.
static func _scramble(a: Dictionary, ctx: PlayContext, res: PlayResult, drop_x: float, t_go0: float, t_set0: float) -> void:
	var dur0: float = float(a["duration"])
	var qb: Player = ctx.off_team.player_at("QB")
	var qn: String = _nm(qb)
	var qk: String = "o:QB"
	var vq: float = speed_of(qb) * 0.92
	var slide: bool = res.lines.has("He slides before the hit.")
	var sideline: bool = res.lines.has("He gets out of bounds.")
	var td: bool = res.touchdown
	var react: float = 0.25      # seconds: the defense sees him tuck it
	var go_s: float = maxf(t_go0, float(a.get("rush_arrive", 0.0)) + 0.1 / dur0) * dur0
	var p0: Vector2 = Vector2(drop_x, 0.0)
	var end_pt: Vector2 = scramble_end(ctx, res)
	var side: float = signf(end_pt.y) if end_pt.y != 0.0 else 1.0
	var pts: Array = scramble_path(ctx, res, drop_x, end_pt)
	var plen: float = _path_len(p0, pts)
	var run_s: float = plen / vq
	var tracks: Dictionary = a["tracks"]
	var path_at := func(f: float) -> Vector2:      # where he is a fraction f of the way along his path
		var want: float = plen * clampf(f, 0.0, 1.0)
		var acc: float = 0.0
		var prev: Vector2 = p0
		for w in pts:
			var seg: float = prev.distance_to(w)
			if acc + seg >= want:
				return prev.lerp(w, (want - acc) / maxf(seg, 0.001))
			acc += seg
			prev = w
		return end_pt

	# who the log names
	var tk: String = "" if td else res.tackler_slot
	var assists: Array = [] if td else res.assist_slots.duplicate()
	var misses: Array = []
	for b in res.broken:
		if String(b) != tk and not assists.has(b) and not misses.has(b):
			misses.append(String(b))
	if res.scramble_spy != "" and res.scramble_spy_beaten and not misses.has(res.scramble_spy) and res.scramble_spy != tk:
		misses.append(res.scramble_spy)
	var blitzer: String = ""
	if res.scramble_kind == "escape":
		for em in ctx.matchups:
			if em.kind == "qb_escape" and em.won:
				blitzer = String(em.def_slot)
	var at_tuck := func(key: String) -> Vector2:
		return sample(tracks[key], clampf((go_s + react) / dur0, 0.0, 1.0)) if tracks.has(key) else Vector2.ZERO
	var goal_of: Dictionary = {}
	if tk != "" and tracks.has("d:" + tk):
		var from_t: Vector2 = at_tuck.call("d:" + tk)
		var g: Vector2 = end_pt + _hug_for(from_t, end_pt)
		if sideline:
			g = end_pt + Vector2(-0.3, -side * 0.8)      # he pushes him out from the inside
		goal_of[tk] = g
	var ai: int = 0
	for asl in assists:
		if tracks.has("d:" + String(asl)):
			var hug_a: Vector2 = _hug_for(at_tuck.call("d:" + String(asl)), end_pt)
			goal_of[String(asl)] = end_pt + hug_a.rotated(1.2 if ai % 2 == 0 else -1.2) * 1.2
			ai += 1
	# the run lasts long enough for all of them (he slows when he has to: he is dodging), within reason
	var need: float = run_s
	var need_tk: float = run_s      # the tackler always gets there (he cuts him off: the quarterback has to slow and dodge)
	for gs in goal_of:
		var vd: float = speed_of(ctx.def_team.player_at(String(gs))) * 0.95
		var n_g: float = react + (at_tuck.call("d:" + String(gs)) as Vector2).distance_to(goal_of[gs]) / vd
		need = maxf(need, n_g)
		if String(gs) == tk:
			need_tk = maxf(need_tk, n_g + 0.05)
	for mi in misses.size():
		var mk: String = "d:" + String(misses[mi])
		if tracks.has(mk):
			var f_m: float = minf(0.45 + 0.15 * float(mi), 0.8)
			var vm: float = speed_of(ctx.def_team.player_at(String(misses[mi]))) * 0.97
			need = maxf(need, (react + (at_tuck.call(mk) as Vector2).distance_to(path_at.call(f_m)) / vm) / f_m)
	var run_t: float = maxf(minf(need, maxf(run_s * 2.5, run_s + 2.5)), need_tk)
	var end_s: float = go_s + run_t
	var dur: float = maxf(end_s / 0.97, 2.6)
	_rescale(a, dur0, dur)
	var tg: float = go_s / dur
	var te: float = end_s / dur
	var tr_: float = minf((go_s + react) / dur, te - 0.02)
	a["t_tuck"] = tg
	a["t_catch"] = tg      # (what the defense reacts to; the audits look at coverage then)
	a["tackler"] = "d:" + tk if tk != "" and tracks.has("d:" + tk) else ""
	a["focus"] = qk

	# the quarterback: set, hold, then the path at an even pace
	_truncate(a, qk, t_set0 * dur0 / dur)
	_k(a, qk, t_set0 * dur0 / dur, p0)
	_k(a, qk, tg, p0)
	var acc_l: float = 0.0
	var prev_q: Vector2 = p0
	for w in pts:
		acc_l += prev_q.distance_to(w)
		prev_q = w
		_k(a, qk, tg + (te - tg) * acc_l / maxf(plen, 0.01), w)
	if sideline:
		_k(a, qk, 1.0, end_pt + Vector2(0.2, side * 0.7))      # he runs on out of bounds
	else:
		_k(a, qk, 1.0, end_pt)

	# coverage: a man who won his rep is on his receiver when the quarterback decides to go (that is why he went), so he closes on him
	# over the second before the tuck
	var t_a: float = maxf(tg - 1.2 / dur, 0.15)
	var cover_on: Dictionary = {}      # def key -> the receiver he closes on (one man covering two: the nearer one)
	for cm in ctx.matchups:
		if cm.role != "route" or not cm.rolled or cm.won:
			continue
		var cdk0: String = "d:" + String(cm.def_slot)
		var cok0: String = "o:" + String(cm.off_slot)
		if not tracks.has(cdk0) or not tracks.has(cok0) or String(cm.def_slot) == blitzer or goal_of.has(String(cm.def_slot)):
			continue      # (the men who make the tackle are timed from where they are: they break on him from there)
		var dnew: float = sample(tracks[cdk0], t_a).distance_to(sample(tracks[cok0], tg))
		if not cover_on.has(cdk0) or dnew < sample(tracks[cdk0], t_a).distance_to(sample(tracks[cover_on[cdk0]], tg)):
			cover_on[cdk0] = cok0
	for cdk in cover_on:
		var cok: String = cover_on[cdk]
		var vc: float = speed_of(ctx.def_team.player_at(String(cdk).substr(2))) * 0.95
		var cp: Vector2 = sample(tracks[cdk], t_a)
		if cp.distance_to(sample(tracks[cok], tg)) <= 1.8:
			continue
		_truncate(a, cdk, t_a)
		_k(a, cdk, t_a, cp)
		var n_c: int = 6
		for ci in range(1, n_c + 1):
			var tc2: float = lerpf(t_a, tr_, float(ci) / float(n_c))
			var rp2: Vector2 = sample(tracks[cok], tc2)
			var want_c: Vector2 = rp2 + (cp - rp2).normalized() * 0.8
			want_c.x = maxf(want_c.x, 1.2)
			cp += (want_c - cp).limit_length(vc * (tc2 - lerpf(t_a, tr_, float(ci - 1) / float(n_c))) * dur)
			_k(a, cdk, tc2, cp)

	# the defense
	var rush_m: Dictionary = {}      # def slot -> his rush rep
	for m in ctx.matchups:
		if m.role == "rush" and not bool(m.meta.get("dropping", false)):
			rush_m[String(m.def_slot)] = m
	var di: int = 0
	var miss_keys: Array = []
	for dk in tracks.keys():
		var dks: String = String(dk)
		if not dks.begins_with("d:"):
			continue
		var sl: String = dks.substr(2)
		var vd2: float = speed_of(ctx.def_team.player_at(sl))
		if sl == blitzer:
			# the unblocked man gets to him as he takes off and he makes him miss: the blitzer flies past and goes down
			var bp: Vector2 = sample(tracks[dks], tg)
			var dirb: Vector2 = (p0 - bp).normalized() if bp.distance_to(p0) > 0.2 else Vector2(-1.0, 0.0)
			_truncate(a, dks, tg)
			_k(a, dks, tg, bp)
			_k(a, dks, minf(tg + 0.3 / dur, 1.0), p0 + dirb * 1.2 + Vector2(0.0, -side * 0.6))
			_k(a, dks, 1.0, p0 + dirb * 1.5 + Vector2(0.0, -side * 0.6))
			(a["down"] as Dictionary)[dks] = minf(tg + 0.25 / dur, 1.0)
			miss_keys.append(dks)
			continue
		if misses.has(sl):
			continue      # (below, once the chase is drawn)
		if goal_of.has(sl):
			# the tackler and the men in on it run to where he will be stopped, arriving with him
			var ps: Vector2 = sample(tracks[dks], tr_)
			_truncate(a, dks, tr_)
			_k(a, dks, tr_, ps)
			var gl: Vector2 = goal_of[sl]
			gl = ps + (gl - ps).limit_length(vd2 * 0.95 * (1.0 - tr_) * dur)      # (never faster than he can run: a man too far away is late)
			var t_arr: float = maxf(te, tr_ + ps.distance_to(gl) / (vd2 * 0.95) / dur)
			for q in [0.35, 0.7]:
				_k(a, dks, lerpf(tr_, t_arr, q), ps.lerp(gl, q))
			_k(a, dks, minf(t_arr, 1.0), gl)
			if t_arr < 1.0:
				_k(a, dks, 1.0, gl)
			continue
		var rm: Matchup = rush_m.get(sl)
		if rm != null and rm.won:
			# still engaged with his blocker: he gets off it late and chases
			var t_off: float = minf(tg + 0.45 / dur, te - 0.05)
			var pe: Vector2 = sample(tracks[dks], t_off)
			_truncate(a, dks, t_off)
			_chase(a, dks, qk, pe, vd2 * 0.8, Vector2(-1.6, -side * 1.0), 1.0, dur, false, t_off)
		elif rm != null:
			# he got to the pocket and the quarterback got away from him: he turns and trails the play
			var pb: Vector2 = sample(tracks[dks], tg)
			_truncate(a, dks, tg)
			_chase(a, dks, qk, pb, vd2 * 0.95, Vector2(-1.4, -side * (0.6 + 0.5 * float(di % 2))), 1.0, dur, false, tg)
		else:
			# coverage and zone men come off what they were doing and break on him
			var pc: Vector2 = sample(tracks[dks], tr_)
			_truncate(a, dks, tr_)
			_chase(a, dks, qk, pc, vd2 * 0.95, Vector2(-1.6 - 0.5 * float(di % 3), -0.8 + 0.8 * float(di % 3)), 1.0, dur, false, tr_, true)
		di += 1
	# the men he makes miss: they come off their man when he tucks it and get to him on the way
	var nm_i: int = 0
	for ms in misses:
		var mk2: String = "d:" + String(ms)
		if not tracks.has(mk2):
			continue
		var f_lo: float = minf(0.45 + 0.15 * float(nm_i), 0.8)
		var t_m: float = _miss_at(a, ctx, mk2, qk, tg + (te - tg) * f_lo, te - 0.05, 1.0 if nm_i % 2 == 0 else -1.0, tr_)
		if t_m >= 0.0:
			var who_m: String = _nm(ctx.def_team.player_at(String(ms)))
			if String(ms) == res.scramble_spy:
				_say(a, t_m, "%s makes %s, the spy, miss" % [qn, who_m], C_GOLD)
			else:
				_say(a, t_m, "%s breaks %s's tackle" % [qn, who_m], C_GOLD)
		nm_i += 1
	a["misses"] = (a.get("misses", []) as Array) + miss_keys

	# the receivers stop their routes and turn to find someone to block
	for s in _recv_slots():
		var rk: String = "o:" + s
		if not tracks.has(rk) or not _moved(a, rk):
			continue
		var t_r: float = minf(tr_, 0.95)
		var rp: Vector2 = sample(tracks[rk], t_r)
		var dir_r: Vector2 = rp - sample(tracks[rk], maxf(t_r - 0.05, 0.0))
		dir_r = dir_r.normalized() if dir_r.length() > 0.05 else Vector2(1.0, 0.0)
		_truncate(a, rk, t_r)
		_k(a, rk, t_r, rp)
		var stop: Vector2 = rp + dir_r * 1.2
		_k(a, rk, minf(t_r + 0.6 / dur, 1.0), stop)
		if t_r + 0.6 / dur < 1.0:
			_k(a, rk, 1.0, stop + (end_pt - stop).limit_length(2.5))

	# his own men escort him: the receivers, the back and the linemen nearest the chase pick up the men coming at him
	var named: Array = misses.duplicate()
	named.append_array(assists)
	for nx in [tk, blitzer, res.scramble_spy]:
		if String(nx) != "":
			named.append(String(nx))
	var lead_k: String = _scramble_lead(a, ctx, qk, named, tr_, te, dur)
	_scramble_escorts(a, ctx, qk, named, tr_, te, dur, lead_k)

	# the ball is his from the snap
	var ball: Array = [[0.0, Vector2(0.3, 0.0)], [0.08 * dur0 / dur, sample(tracks[qk], 0.08 * dur0 / dur)]]
	_follow(a, ball, qk, 0.15 * dur0 / dur, 1.0)
	a["ball"] = ball

	# captions (the log's words)
	match res.scramble_kind:
		"escape":
			_say(a, tg, "%s makes the unblocked %s miss and takes off" % [qn, _nm(ctx.def_team.player_at(blitzer)) if blitzer != "" else "blitzer"], C_GOLD)
		"pressure":
			_say(a, tg, "%s escapes the pressure from %s and scrambles" % [qn, _nm(ctx.def_team.player_at(res.scramble_by)) if res.scramble_by != "" else "the rush"], C_NEUTRAL)
		_:
			_say(a, tg, "Nobody open: %s tucks it and scrambles" % qn, C_NEUTRAL)
	if res.scramble_spy != "" and not res.scramble_spy_beaten:
		_say(a, lerpf(tg, te, 0.5), "%s, the spy, is right there" % _nm(ctx.def_team.player_at(res.scramble_spy)), C_BAD)
	if res.explosive:
		_say(a, lerpf(tg, te, 0.4), "EXPLOSIVE! %s is out of the pocket and gone" % qn, C_GOLD)
	var txt: String
	if td:
		txt = "%s runs it in: TOUCHDOWN!" % qn
	elif slide:
		txt = "%s slides as %s closes: %s" % [qn, _nm(ctx.def_team.player_at(tk)) if tk != "" else "the defense", _gain(res.yards)]
		(a["down"] as Dictionary)[qk] = te
	elif sideline:
		txt = "%s steps out of bounds: %s" % [qn, _gain(res.yards)]
	else:
		txt = "%s tackled by %s%s: %s" % [qn, _nm(ctx.def_team.player_at(tk)) if tk != "" else "the defense", _assist_text(ctx, res), _gain(res.yards)]
		(a["down"] as Dictionary)[qk] = minf(te + 0.01, 1.0)
	_say(a, te, txt, C_GOOD if td else C_NEUTRAL)


static var escorts: bool = true      # (a test switch: off = the old scramble, nobody blocks for him)
const ESCORT_MAX := 5         # blocks his own men throw for a scrambling quarterback
const ESCORT_MAX_OL := 1      # of them by linemen (they are slow: mostly they stay on the man they had)
const ESCORT_PILE := 5.0      # a chaser is worth blocking if his chase ends this close to the quarterback (he would be in the pile)
const ESCORT_NEAR := 7.0      # and the block happens around the quarterback: the man is within this of him when he is picked up
const ESCORT_OL_LAG := 0.6    # seconds: a lineman's block is ranked as if this much later (the skill players get to it first)


## The quarterback's own men on a scramble: from the moment the offense sees him take off (`t0`), each of the men best placed to get
## there (the receivers coming back to him, the back, the tight end; one lineman at most, and only on the man he was blocking) picks up
## one of the chasers who would otherwise end up in the pile around him. Pairs are made earliest-block first (a lineman's ranked later): a
## blocker takes a man he can really get to (at his own speed) within ESCORT_NEAR of the quarterback, before that man gets to him, gets
## between them and holds him there to the end of the play. The men the log names (`named`: the tackler, the men in on it, the men he
## makes miss, the blitzer he beat, the spy) are never blocked: they make the play. The blocked men are listed in a["escort_defs"] (held:
## _enforce_order leaves them be, _separate steers them only around the other blockers), their blockers in a["escort_offs"] (solid: the
## other chasers run around them; _escort_glue keeps each on his man) with the block times in a["escort_t"].
static func _scramble_escorts(a: Dictionary, ctx: PlayContext, qk: String, named: Array, t0: float, te: float, dur: float, lead_k: String = "") -> void:
	if not escorts:
		return
	var tracks: Dictionary = a["tracks"]
	var downs: Dictionary = a["down"]
	var t_hi: float = te - 0.25 / dur      # (a block in the last instant before the tackle does not read as one)
	if t_hi <= t0 + 0.02:
		return
	var q_end: Vector2 = sample(tracks[qk], 1.0)
	var chasers: Array = []
	for dk in tracks.keys():
		var dks: String = String(dk)
		if not dks.begins_with("d:") or named.has(dks.substr(2)) or downs.has(dks) or (a.get("misses", []) as Array).has(dks):
			continue
		if sample(tracks[dks], 1.0).distance_to(q_end) <= ESCORT_PILE:
			chasers.append(dks)
	if chasers.is_empty():
		return
	var line: Array = ["LT", "LG", "C", "RG", "RT"]
	var rushers: Dictionary = {}      # a lineman only stays on the man he was blocking (he does not leave for the second level)
	for m in ctx.matchups:
		if m.role == "rush":
			rushers["o:%s>d:%s" % [m.off_slot, m.def_slot]] = true
	var n_steps: int = 30
	var pairs: Array = []      # [rank, off key, def key, meet point, t_block]
	for ok in tracks.keys():
		var oks: String = String(ok)
		if not oks.begins_with("o:") or oks == qk or oks == lead_k or downs.has(oks):
			continue
		var op: Player = ctx.off_team.player_at(oks.substr(2))
		if op == null:
			continue
		var vo: float = speed_of(op) * 0.95
		var o0: Vector2 = sample(tracks[oks], t0)
		for dks2 in chasers:
			if line.has(oks.substr(2)) and not rushers.has(oks + ">" + dks2):
				continue
			var dtr: Array = tracks[dks2]
			for i in range(1, n_steps + 1):
				var t: float = lerpf(t0, t_hi, float(i) / float(n_steps))
				var dp: Vector2 = sample(dtr, t)
				var qp: Vector2 = sample(tracks[qk], t)
				if dp.distance_to(qp) < 2.0:
					break      # he is on the quarterback before anyone can get to him
				if dp.distance_to(qp) > ESCORT_NEAR:
					continue      # (still far from the play: a block there is not an escort)
				var meet: Vector2 = dp + (qp - dp).normalized() * 0.8      # between the man and the quarterback
				if o0.distance_to(meet) <= vo * (t - t0) * dur:
					pairs.append([t + (ESCORT_OL_LAG / dur if line.has(oks.substr(2)) else 0.0), oks, dks2, meet, t])
					break
	pairs.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var used: Dictionary = {}
	var n_ol: int = 0
	var e_defs: Array = []
	var e_offs: Array = []
	var e_ts: Array = []
	for pr in pairs:
		if e_defs.size() >= ESCORT_MAX:
			break
		var oks2: String = pr[1]
		var dks3: String = pr[2]
		var is_ol: bool = line.has(oks2.substr(2))
		if used.has(oks2) or used.has(dks3) or (is_ol and n_ol >= ESCORT_MAX_OL):
			continue
		used[oks2] = true
		used[dks3] = true
		if is_ol:
			n_ol += 1
		var t_b: float = pr[4]
		_escort_block(a, oks2, dks3, t0, t_b, pr[3], q_end, dur)
		e_defs.append(dks3.substr(2))
		e_offs.append(oks2.substr(2))
		e_ts.append(t_b)
		if e_defs.size() == 1:
			_say(a, t_b, "%s picks up %s for him" % [_nm(ctx.off_team.player_at(oks2.substr(2))), _nm(ctx.def_team.player_at(dks3.substr(2)))], C_NEUTRAL)
	# the man leading him peels off onto a chaser still coming at him late in the run (he breaks off his lead a moment before the block)
	if lead_k != "" and tracks.has(lead_k):
		var vl: float = speed_of(ctx.off_team.player_at(lead_k.substr(2))) * 0.95
		var t_lj: float = float(a.get("escort_lead_t", t0))
		var lead_s: float = 0.35 / dur
		var best: Array = []
		var t_lo4: float = maxf(t_lj + lead_s, lerpf(t_lj, te, 0.6))      # (late in the run: until then he is out in front, leading)
		for dks4 in chasers:
			if used.has(dks4) or t_lo4 >= t_hi:
				continue
			for i in range(0, n_steps + 1):
				var t4: float = lerpf(t_lo4, t_hi, float(i) / float(n_steps))
				var dp4: Vector2 = sample(tracks[dks4], t4)
				var qp4: Vector2 = sample(tracks[qk], t4)
				if dp4.distance_to(qp4) < 2.0:
					break
				var qf4: Vector2 = sample(tracks[qk], minf(t4 + 0.03, 1.0)) - sample(tracks[qk], maxf(t4 - 0.03, 0.0))
				if dp4.distance_to(qp4) > LEAD_PEEL_NEAR or (qf4.length() > 0.05 and (dp4 - qp4).dot(qf4) <= 0.0):
					continue      # (only a man close and coming at him from in front: the one the lead is there for)
				var meet4: Vector2 = dp4 + (qp4 - dp4).normalized() * 0.8
				var l_from: Vector2 = sample(tracks[lead_k], t4 - lead_s)
				if l_from.distance_to(meet4) <= vl * lead_s * dur and _clear_of(tracks, named, l_from, meet4, t4 - lead_s, t4, 1.1):
					if best.is_empty() or t4 < float(best[0]):
						best = [t4, dks4, meet4]
					break
		if not best.is_empty():
			var t_pb: float = best[0]
			_escort_block(a, lead_k, best[1], t_pb - lead_s, t_pb, best[2], q_end, dur)
			e_defs.append(String(best[1]).substr(2))
			e_offs.append(lead_k.substr(2))
			e_ts.append(t_pb)
			_say(a, t_pb, "%s, leading him, takes out %s" % [_nm(ctx.off_team.player_at(lead_k.substr(2))), _nm(ctx.def_team.player_at(String(best[1]).substr(2)))], C_NEUTRAL)
	a["escort_defs"] = e_defs
	a["escort_offs"] = e_offs
	a["escort_t"] = e_ts
	a["escort_named"] = named


## Does a man running straight from `p0` (at t0) to `p1` (at t1), then standing there to the end, stay `gap` yards clear of every defender
## in `named` (the men the log has making the play)?
static func _clear_of(tracks: Dictionary, named: Array, p0: Vector2, p1: Vector2, t0: float, t1: float, gap: float) -> bool:
	for nm in named:
		var nk: String = "d:" + String(nm)
		if not tracks.has(nk):
			continue
		for i in range(21):
			var t: float = lerpf(t0, 1.0, float(i) / 20.0)
			var p: Vector2 = p0.lerp(p1, clampf((t - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0))
			if p.distance_to(sample(tracks[nk], t)) < gap:
				return false
	return true


## One escort block: the blocker leaves what he was doing at `t_from` and runs to `meet` (between the man and the quarterback) by `t_b`;
## from then on the man works toward where the quarterback ends for a step or so and the blocker gives ground with him.
static func _escort_block(a: Dictionary, ok: String, dk: String, t_from: float, t_b: float, meet: Vector2, q_end: Vector2, dur: float) -> void:
	var tracks: Dictionary = a["tracks"]
	var dp: Vector2 = sample(tracks[dk], t_b)
	var o_from: Vector2 = sample(tracks[ok], t_from)
	_truncate(a, ok, t_from)
	_k(a, ok, t_from, o_from)
	_k(a, ok, lerpf(t_from, t_b, 0.5), o_from.lerp(meet, 0.5))
	_k(a, ok, t_b, meet)
	var give: Vector2 = (q_end - dp).normalized() * minf(1.2, (1.0 - t_b) * dur * 0.9) if dp.distance_to(q_end) > 0.5 else Vector2.ZERO
	_truncate(a, dk, t_b)
	_k(a, dk, t_b, dp)
	_k(a, dk, lerpf(t_b, 1.0, 0.5), dp + give * 0.6)
	_k(a, dk, 1.0, dp + give)
	_k(a, ok, lerpf(t_b, 1.0, 0.5), meet + give * 0.6)
	_k(a, ok, 1.0, meet + give)


const LEAD_AHEAD := 2.0       # yards: the man leading a scramble runs this far in front of the quarterback
const LEAD_INSIDE := 0.9      # and this far to the inside of his line (between him and the pursuit from the middle of the field)
const LEAD_PEEL_NEAR := 4.5   # yards: late in the run, the lead takes on a chaser this close in front of the quarterback
const LEAD_CLEAR := 1.3       # yards he keeps off the men the log has making the play (they get by him, not through him)


## The man who leads a scramble: the receiver, tight end or back who can get out in front of the quarterback first (in the first half of
## his run, and fast enough to stay there). From then on he runs a couple of yards ahead of him and to the inside, looking for someone to
## hit; in the last stretch he drifts to beside him, so he is there when the run ends. He keeps clear of the men the log names (the
## tackler, the men in on it, the men he makes miss). Returns his track key ("" if nobody can get there); a["escort_lead"] is his slot,
## a["escort_lead_t"] when he gets in front. (_scramble_escorts may then send him onto a late chaser.)
static func _scramble_lead(a: Dictionary, ctx: PlayContext, qk: String, named: Array, t0: float, te: float, dur: float) -> String:
	if not escorts:
		return ""
	var tracks: Dictionary = a["tracks"]
	var downs: Dictionary = a["down"]
	var qtr: Array = tracks[qk]
	var t_mid: float = lerpf(t0, te, 0.5)
	if t_mid <= t0 + 0.02:
		return ""
	var avoid: Array = []
	for nm in named:
		if tracks.has("d:" + String(nm)):
			avoid.append("d:" + String(nm))
	var fwd_at := func(t: float) -> Vector2:      # the way he is running (after the run ends: the way he was running)
		var tt: float = minf(t, te - 0.01)
		var f: Vector2 = sample(qtr, minf(tt + 0.03, 1.0)) - sample(qtr, maxf(tt - 0.03, 0.0))
		return f.normalized() if f.length() > 0.05 else Vector2(1.0, 0.0)
	var inside_of := func(qp: Vector2, f: Vector2) -> Vector2:
		var perp: Vector2 = Vector2(-f.y, f.x)
		return perp if absf((qp + perp).y) < absf((qp - perp).y) else -perp
	var q_te: Vector2 = sample(qtr, te)
	var f_te: Vector2 = fwd_at.call(te)
	var beside: Vector2 = q_te + (inside_of.call(q_te, f_te) as Vector2) * 1.5 + f_te * 0.6
	var t_bl: float = maxf(te - 0.6 / dur, t0)      # (when he starts drifting from in front of him to beside him)
	var target := func(t: float) -> Vector2:
		var qp: Vector2 = sample(qtr, minf(t, te))
		var f: Vector2 = fwd_at.call(t)
		var ahead: Vector2 = qp + f * LEAD_AHEAD + (inside_of.call(qp, f) as Vector2) * LEAD_INSIDE
		if t <= t_bl:
			return ahead
		return ahead.lerp(beside, clampf((t - t_bl) / maxf(te - t_bl, 0.001), 0.0, 1.0))
	var clear := func(p: Vector2, t: float) -> Vector2:
		for ak in avoid:
			var dp: Vector2 = sample(tracks[ak], t)
			if p.distance_to(dp) < LEAD_CLEAR:
				p = dp + ((p - dp).normalized() if p.distance_to(dp) > 0.05 else Vector2(0.0, 1.0)) * LEAD_CLEAR
		return p
	var line: Array = ["LT", "LG", "C", "RG", "RT"]
	var best_k: String = ""
	var best_t: float = 99.0
	var best_pts: Array = []
	for ok in tracks.keys():
		var oks: String = String(ok)
		if not oks.begins_with("o:") or oks == qk or downs.has(oks) or line.has(oks.substr(2)):
			continue
		var op: Player = ctx.off_team.player_at(oks.substr(2))
		if op == null:
			continue
		var v: float = speed_of(op)
		var o0: Vector2 = sample(tracks[oks], t0)
		var t_j: float = -1.0
		for i in range(1, 25):
			var t: float = lerpf(t0, t_mid, float(i) / 24.0)
			if o0.distance_to(target.call(t)) <= v * 0.95 * (t - t0) * dur:
				t_j = t
				break
		if t_j < 0.0 or t_j >= best_t:
			continue
		# from there on he stays in front of him: only a man fast enough to keep that pace can lead him
		var pts: Array = []
		var ok_pace: bool = true
		var o_j: Vector2 = target.call(t_j)
		var prev: Vector2 = o0
		var prev_t: float = t0
		for i in range(1, 37):
			# out to him (6 steps), then with him (30): never faster than he can run; where the spot jumps (a cut, keeping clear of
			# a man) he is a step behind it for a moment, and a man who falls too far behind cannot lead him
			var t2: float = lerpf(t0, t_j, float(i) / 6.0) if i <= 6 else lerpf(t_j, 1.0, float(i - 6) / 30.0)
			var want2: Vector2 = clear.call(o0.lerp(o_j, float(i) / 6.0) if i <= 6 else target.call(t2), t2)
			var p2: Vector2 = prev + (want2 - prev).limit_length(v * (t2 - prev_t) * dur)
			if p2.distance_to(want2) > 2.5 and t2 > t_j:
				ok_pace = false
				break
			for ak2 in avoid:
				if p2.distance_to(sample(tracks[ak2], t2)) < 0.9:
					ok_pace = false      # (he would be in the way of a man the log has making the play)
			if not ok_pace:
				break
			pts.append([t2, p2])
			prev = p2
			prev_t = t2
		if not ok_pace:
			continue
		best_k = oks
		best_t = t_j
		best_pts = pts
	if best_k == "":
		return ""
	var from: Vector2 = sample(tracks[best_k], t0)
	_truncate(a, best_k, t0)
	_k(a, best_k, t0, from)
	for kp in best_pts:
		_k(a, best_k, float(kp[0]), kp[1])
	a["escort_lead"] = best_k.substr(2)
	a["escort_lead_t"] = best_t
	_say(a, best_t, "%s gets out in front of him" % _nm(ctx.off_team.player_at(best_k.substr(2))), C_NEUTRAL)
	return best_k


## The blockers escorting a scrambling quarterback stay on their men: once _separate has steered the blocked men around the other
## blockers, each escort's track from the moment he makes his block is redrawn on his man, a step to the quarterback's side of him.
static func _escort_glue(a: Dictionary, ctx: PlayContext) -> void:
	var tracks: Dictionary = a["tracks"]
	var dur: float = float(a["duration"])
	var e_defs: Array = a.get("escort_defs", [])
	for ei in e_defs.size():
		var dk: String = "d:" + String(e_defs[ei])
		var ok: String = "o:" + String(a["escort_offs"][ei])
		var t_b: float = float(a["escort_t"][ei])
		if not tracks.has(dk) or not tracks.has(ok) or t_b >= 1.0:
			continue
		var d_b: Vector2 = sample(tracks[dk], t_b)
		var q_b: Vector2 = sample(tracks["o:QB"], t_b)
		var side: Vector2 = (q_b - d_b).normalized() if q_b.distance_to(d_b) > 0.3 else Vector2(-1.0, 0.0)      # (he keeps the side he took him on)
		var vmax: float = speed_of(ctx.off_team.player_at(String(a["escort_offs"][ei]))) * 1.05
		_truncate(a, ok, t_b)
		var tr: Array = tracks[ok]
		if tr.size() > 1 and float(tr[tr.size() - 1][0]) >= t_b - 0.0005:
			tr.pop_back()      # (the block point itself is redrawn on him)
		var n: int = 12
		for i in range(n + 1):
			var t: float = lerpf(t_b, 1.0, float(i) / float(n))
			var want: Vector2 = sample(tracks[dk], t) + side * 0.8
			var last: Array = tr[tr.size() - 1]
			if float(last[0]) >= t - 0.0005:
				continue
			# never faster than he can run: if his man was steered away from where he met him, he gets back on him over a few steps
			want = (last[1] as Vector2) + (want - (last[1] as Vector2)).limit_length(vmax * (t - float(last[0])) * dur)
			tr.append([t, want])


## A defender doubling the best receiver (man call): from the snap he plays on that receiver, over the top (a safety) or
## underneath (a backer), a step off the man covering him. When the ball goes to that receiver he is there at the catch.
static func _double_track(a: Dictionary, ctx: PlayContext, res: PlayResult, zk: String, zreal: String, zb: String, zp: Vector2,
		vz: float, dur: float, t_catch: float, ball_pt: Vector2, tackle_goal: Vector2) -> void:
	var dbl_slot: String = ctx.real_o(ctx.double_on)
	var rtk: Array = _tr(a, "o:" + dbl_slot)
	var over: bool = zb.begins_with("S_")
	var offd: Vector2 = Vector2(3.2, 0.9) if over else Vector2(-1.6, 1.3)
	var is_target: bool = dbl_slot == res.target_slot and ball_pt.x > -90.0
	var prev_t: float = 0.0
	for td in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9]:
		if is_target and td >= t_catch - 0.01:
			break
		var want: Vector2 = sample(rtk, td) + offd * (0.5 + 0.5 * td)
		want.x = maxf(want.x, 1.2)
		zp += (want - zp).limit_length(vz * (td - prev_t) * dur)
		prev_t = td
		_k(a, zk, td, zp)
	if is_target:
		# the ball comes to his man: he closes on it (an interception or a big hit makes him the one who gets there)
		var hot: bool = res.int_by == zreal or res.big_hit == zreal
		var to_ball: Vector2 = ball_pt if res.int_by == zreal else ball_pt + (Vector2(1.0, -0.6) if over else Vector2(-0.8, 0.6))
		zp += (to_ball - zp).limit_length(vz * (1.25 if hot else 1.0) * (t_catch - prev_t) * dur)
		_k(a, zk, t_catch, zp)
		prev_t = t_catch
	if res.pass_outcome() == "complete" and not res.touchdown and prev_t < 0.97:
		zp += (tackle_goal - zp).limit_length(vz * (1.0 - prev_t) * dur * 0.8)
	_k(a, zk, 1.0, zp)


## Defensive line twists, drawn only. The engine pairs every rusher with one blocker and rolls who won; a stunt is a way of SHOWING
## those same results: one man crashes into the next gap and the other loops around behind him. Each rusher still meets his own
## engine blocker (the blockers follow their men across, there is no pass-off), so grades, captions, sack credit and blame all stay true.
## Picked from a hash of the snap (never the game's random numbers), so sims are unaffected.
##   T-E: the tackle crashes outside, the end loops inside.  E-T: the end crashes inside, the tackle loops outside.
##   T-T: one tackle crashes into the A gap, the other loops behind him to the outside.
const STUNT_RATE: float = 0.2
const STUNT_FRONTS: Dictionary = {"over": ["TE", "ET", "TT"], "under": ["TE", "ET", "TT"], "odd": ["ET", "TT"], "bear": ["ET", "TT"]}


static func _stunt(a: Dictionary, ctx: PlayContext, res: PlayResult, role: PlayerRole, dur: float) -> void:
	var kinds: Array = STUNT_FRONTS.get(ctx.front, [])
	if kinds.is_empty():
		return
	# the rush pairs of the four down linemen: real defensive slot -> matchup (only a lineman on his own side's guard or tackle)
	var pairs: Dictionary = {}
	for m in ctx.matchups:
		var mm: Matchup = m
		if mm.role != "rush" or bool(mm.meta.get("dropping", false)):
			continue
		var ds: String = String(mm.def_slot)
		if not (ds.begins_with("DE_") or ds.begins_with("DT_")) or not DEF_ALIGN.has(ds) or not OFF_ALIGN.has(String(mm.off_slot)):
			continue
		if pairs.has(ds):
			pairs[ds] = null      # two blockers on one man: leave him alone
			continue
		pairs[ds] = mm
	var want: Dictionary = {"DE_L": "LT", "DT_L": "LG", "DT_R": "RG", "DE_R": "RT"}
	var skip: Dictionary = {}
	if not ctx.dbl.is_empty():
		for k in ["rusher", "blocker", "helper"]:
			skip[String(ctx.dbl[k])] = true
	if ctx.human_slot != "" and role != null and role.side == "defense":
		skip[ctx.human_slot] = true      # a human lineman's rush is his own (not in a stunt yet); a human blocker can face one
	var ok := func(ds: String) -> bool:
		var pm: Variant = pairs.get(ds)
		return pm != null and String((pm as Matchup).off_slot) == want[ds] and not skip.has(ds) and not skip.has(String((pm as Matchup).off_slot)) \
				and not (role != null and role.side == "defense" and _is_you(a, pm))
	var options: Array = []      # [kind, crasher slot, looper slot]
	for sd in ["L", "R"]:
		if ok.call("DE_" + sd) and ok.call("DT_" + sd):
			if kinds.has("TE"):
				options.append(["TE", "DT_" + sd, "DE_" + sd])
			if kinds.has("ET"):
				options.append(["ET", "DE_" + sd, "DT_" + sd])
	if kinds.has("TT") and ok.call("DT_L") and ok.call("DT_R"):
		options.append(["TT", "DT_L", "DT_R"])
		options.append(["TT", "DT_R", "DT_L"])
	if options.is_empty():
		return
	var rate: float = STUNT_RATE
	if ctx.down >= 3 and ctx.to_go >= 7:
		rate += 0.12      # obvious passing downs: rush games
	if ctx.def_call.has("shows"):
		rate += 0.15      # simulated pressures and disguises like to add a game up front
	if not (ctx.def_call.get("extra_pairs", {}) as Dictionary).is_empty():
		rate -= 0.1       # a real blitz: the line usually rushes straight
	var key: String = "%s|%s|%d|%d|%d|%s|%d" % [ctx.off_call.get("id", ""), ctx.def_call.get("id", ""), ctx.down, ctx.to_go, ctx.ball_on, res.outcome, res.yards]
	for m2 in ctx.matchups:
		key += "|" + String((m2 as Matchup).grade)
	var h: int = absi(key.hash())
	if float(h % 1000) / 1000.0 >= rate:
		return
	var pick: Array = options[(h / 1000) % options.size()]
	_draw_stunt(a, ctx, res, String(pick[0]), pairs[pick[1]], pairs[pick[2]], dur)


static func _draw_stunt(a: Dictionary, ctx: PlayContext, res: PlayResult, kind: String, cm: Matchup, lm: Matchup, dur: float) -> void:
	var c_d0: Vector2 = DEF_ALIGN[cm.def_slot]
	var l_d0: Vector2 = DEF_ALIGN[lm.def_slot]
	var c_o0: Vector2 = OFF_ALIGN[cm.off_slot]
	var l_o0: Vector2 = OFF_ALIGN[lm.off_slot]
	var c_new: Vector2      # where the crasher and his blocker meet ("contact", as in _pass: the rusher 0.6 upfield of it, the blocker 0.6 behind)
	var l_new: Vector2
	var l_way: Array = []   # the looper's path to it
	var lb_way: Array = []  # his blocker's path (he follows him across, deeper than the crash)
	var txt: String = ""
	match kind:
		"TE":
			var outw: float = signf(l_o0.y)
			var mid: float = (c_o0.y + l_o0.y) * 0.5
			c_new = Vector2(-0.3, mid + 0.2 * outw)
			l_new = Vector2(-0.3, c_o0.y - 0.6 * outw)
			l_way = [l_d0 + Vector2(-0.6, 0.3 * outw), Vector2(c_d0.x + 0.4, c_d0.y + 0.2 * outw)]
			lb_way = [l_o0 + Vector2(-1.0, 0.0), Vector2(-2.0, mid)]
			txt = "T-E stunt: %s crashes outside, %s loops inside" % [_nm(cm.def_player), _nm(lm.def_player)]
		"ET":
			var outw2: float = signf(c_o0.y)
			var mid2: float = (c_o0.y + l_o0.y) * 0.5
			c_new = Vector2(-0.3, mid2 - 0.2 * outw2)
			l_new = Vector2(-0.3, c_o0.y + 1.3 * outw2)
			l_way = [l_d0 + Vector2(-0.5, -0.3 * outw2), Vector2(c_d0.x + 0.4, c_d0.y + 0.3 * outw2)]
			lb_way = [l_o0 + Vector2(-1.0, 0.0), Vector2(-2.0, mid2)]
			txt = "E-T stunt: %s crashes inside, %s loops outside" % [_nm(cm.def_player), _nm(lm.def_player)]
		"TT":
			var sgc: float = signf(c_o0.y)
			c_new = Vector2(-0.3, c_o0.y - 0.9 * sgc)
			l_new = Vector2(-0.3, c_o0.y + 0.6 * sgc)
			l_way = [l_d0 + Vector2(-0.5, 0.0), Vector2(c_d0.x + 0.5, c_d0.y)]
			lb_way = [l_o0 + Vector2(-1.0, 0.0), Vector2(-2.5, 0.0)]
			txt = "Tackle twist: %s crashes the A gap, %s loops around him" % [_nm(cm.def_player), _nm(lm.def_player)]
	var plan_c: Dictionary = _restage(a, ctx, cm, c_new, [], [c_o0 + Vector2(-1.0, 0.0)], 0.0, dur)
	if plan_c.is_empty():
		return
	var plan_l: Dictionary = _restage(a, ctx, lm, l_new, l_way, lb_way, 0.08, dur)
	if plan_l.is_empty():
		return
	for p in [plan_c, plan_l]:
		a["tracks"][p["dk"]] = p["dtr"]
		a["tracks"][p["ok"]] = p["otr"]
	a["stunt"] = {"kind": kind, "crasher": String(cm.def_slot), "looper": String(lm.def_slot), "c_block": String(cm.off_slot), "l_block": String(lm.off_slot),
			"t_c": plan_c["t"], "t_l": plan_l["t"]}
	_say(a, 0.12, txt, C_NEUTRAL)
	if not _is_you(a, lm):
		# the looper's result is told as the loop, in place of the plain "X beats Y"
		var beats: String = "%s beats %s" % [_nm(lm.def_player), _nm(lm.off_player)]
		a["callouts"] = (a["callouts"] as Array).filter(func(c: Array) -> bool: return String(c[1]) != beats)
		var sacked: bool = res.outcome == "sack" or (res.outcome == "fumble_lost" and not res.rec_fumble)
		if lm.won:
			_say(a, float(plan_l["t"]) + 0.02, "%s rides %s across and picks him up on the loop" % [_nm(lm.off_player), _nm(lm.def_player)], C_NEUTRAL)
		elif not (sacked and res.blame_slot == lm.off_slot):
			_say(a, float(plan_l["t"]) + 0.02, "%s loops free past %s" % [_nm(lm.def_player), _nm(lm.off_player)], C_BAD)


## New paths for one rush pair up to a moved contact point: the rusher through `d_way`, the blocker through `o_way`, meeting at `c_new`
## (the rusher 0.6 upfield of it, the blocker 0.6 behind it). The meeting is `delay` later than before, or later still if either man
## needs the time to really get there. After it: a won block stays together (moved with the contact point); a rusher who won keeps his
## run at the quarterback. Returns {} (no stunt) when the pair cannot get there in time.
static func _restage(a: Dictionary, ctx: PlayContext, m: Matchup, c_new: Vector2, d_way: Array, o_way: Array, delay: float, dur: float) -> Dictionary:
	var dk: String = "d:" + String(m.def_slot)
	var okey: String = "o:" + String(m.off_slot)
	var dtr: Array = a["tracks"][dk]
	var otr: Array = a["tracks"][okey]
	if dtr.size() < 3 or otr.size() < 3:
		return {}
	var t_old: float = float(dtr[1][0])
	var c_old: Vector2 = (dtr[1][1] as Vector2) - Vector2(0.6, 0.0)
	var t_next: float = float(dtr[2][0])
	var d_pts: Array = [dtr[0][1]] + d_way + [c_new + Vector2(0.6, 0.0)]
	var o_pts: Array = [otr[0][1]] + o_way + [c_new + Vector2(-0.6, 0.0)]
	var vd: float = speed_of(m.def_player)
	var vo: float = speed_of(m.off_player)
	var t_new: float = maxf(t_old + delay, maxf(_path_len(d_pts[0], d_pts.slice(1)) / (vd * dur), _path_len(o_pts[0], o_pts.slice(1)) / (vo * dur)) + 0.03)
	if t_new > t_next - 0.04:
		return {}
	if not m.won and (c_new + Vector2(0.6, 0.0)).distance_to(dtr[2][1]) / (vd * dur) > t_next - t_new:
		return {}      # he won: from the new meeting point he could not reach the quarterback by the engine's time
	var delta: Vector2 = Vector2.ZERO if not m.won else c_new - c_old      # (m.won: the offense won, the pair stays engaged)
	return {"dk": dk, "ok": okey, "t": t_new, "dtr": _retime(dtr, d_pts, t_new, delta), "otr": _retime(otr, o_pts, t_new, delta)}


## A track rebuilt as `pts` (spread over 0..t_new by distance), then its old keyframes after t_new, moved by `delta`.
static func _retime(tr: Array, pts: Array, t_new: float, delta: Vector2) -> Array:
	var total: float = maxf(_path_len(pts[0], pts.slice(1)), 0.01)
	var out: Array = [[0.0, pts[0]]]
	var run: float = 0.0
	for i in range(1, pts.size()):
		run += (pts[i - 1] as Vector2).distance_to(pts[i])
		out.append([maxf(t_new * run / total, float(out[out.size() - 1][0]) + 0.001), pts[i]])
	out[out.size() - 1][0] = t_new
	for kf in tr:
		if float(kf[0]) > t_new + 0.0005:
			out.append([float(kf[0]), (kf[1] as Vector2) + delta])
	return out


const T_HIT: float = 0.93      # a catch fumbled away: when the hit lands and the ball comes out


## The end of a catch that was fumbled (res.rec_fumble): the ball rides with the receiver to the hit, pops out at the tackle and is
## fallen on: by the defender who recovered it (he dives on it), or back by the offense. A big hit says so.
static func _catch_fumble_beat(a: Dictionary, ctx: PlayContext, res: PlayResult, ball: Array, okey: String, recv_n: String, tackler_name: String,
		role: PlayerRole) -> void:
	var down_at: Vector2 = sample(_tr(a, okey), 1.0)      # where he goes down: the ball squirts out beside him
	var pop: Vector2 = down_at + Vector2(0.7, 0.9)
	ball.append([T_HIT + 0.03, down_at.lerp(pop, 0.5)])
	ball.append([1.0, pop])
	if res.fumble_hit != "":
		_say(a, T_HIT, "%s LAYS THE WOOD on %s: the ball comes out!" % [tackler_name, recv_n], C_GOOD if role == null else C_NEUTRAL)
	elif res.forced_by != "":
		_say(a, T_HIT, "%s punches the ball out!" % _nm(ctx.def_team.player_at(res.forced_by)), C_GOOD if role == null else C_NEUTRAL)
	if res.outcome == "fumble_lost":
		var rk: String = "d:" + res.recovered_by
		var blocked: bool = false      # a man still tied up in a block stays in it
		for bm in ctx.matchups:
			if (bm.role == "block" or bm.role == "rush" or bm.role == "screen") and String(bm.def_slot) == res.recovered_by:
				blocked = true
		if res.recovered_by != "" and not blocked and (a["tracks"] as Dictionary).has(rk):      # he goes for the loose ball (at his own speed)
			var rtr: Array = _tr(a, rk)
			var lt: float = float(rtr[rtr.size() - 1][0])
			if lt < 0.99:
				var from: Vector2 = rtr[rtr.size() - 1][1]
				var reach: float = speed_of(ctx.def_team.player_at(res.recovered_by)) * (1.0 - lt) * float(a["duration"]) * 0.9
				_k(a, rk, 1.0, from + (pop + Vector2(0.3, 0.2) - from).limit_length(reach))
		var who: String = _nm(ctx.def_team.player_at(res.recovered_by)) if res.recovered_by != "" else "the defense"
		_say(a, 0.97, "FUMBLE! Recovered by %s" % who, C_BAD if role == null or role.side == "offense" else C_GOOD)
	else:
		_say(a, 0.97, "FUMBLE! %s fall on it" % ctx.off_team.nickname, C_GOLD)


static func _pass(a: Dictionary, ctx: PlayContext, res: PlayResult, role: PlayerRole) -> void:
	var play: Dictionary = ctx.off_call
	var qb: Player = ctx.off_team.player_at("QB")
	var qb_n: String = _nm(qb)
	var is_screen: bool = bool(play.get("screen", false))
	var quick: bool = float(play.get("pass_pro_bonus", 0.0)) > 5.0
	var sacked: bool = res.outcome == "sack" or (res.outcome == "fumble_lost" and not res.rec_fumble)
	var drop_x: float = -3.5 if quick else -7.0
	a["focus"] = "o:QB"

	# pace solved from real speeds (route, ball flight, run after the catch, tackler's arrival)
	var timing: Dictionary = _plan_pass_timing(ctx, res, play, drop_x, quick, is_screen)
	var dur: float = float(timing["dur"])
	a["duration"] = dur
	var t_throw: float = float(timing["t_throw"])
	var t_catch: float = float(timing["t_catch"])
	var tackler_key: String = String(timing["tackler"])
	var final_pt: Vector2 = timing["final"]
	var tackle_goal: Vector2 = final_pt + Vector2(-1.2, 0.9)
	if tackler_key != "" and DEF_ALIGN.has(tackler_key.substr(2)):
		tackle_goal = final_pt + _hug_for(DEF_ALIGN[tackler_key.substr(2)], final_pt)
	a["tackler"] = tackler_key
	a["t_catch"] = t_catch
	a["t_throw"] = t_throw

	# --- QB
	var t_sack: float = 0.72
	var t_set: float = maxf(0.05, t_throw - 0.4 / dur)
	_k(a, "o:QB", t_set, Vector2(drop_x, 0.0))
	if sacked:
		_k(a, "o:QB", t_sack, Vector2(drop_x - 1.0, 0.6))
		_k(a, "o:QB", 1.0, Vector2(drop_x - 1.2, 0.6))
	elif res.scramble:
		pass      # he sets in the pocket and holds: the run is drawn by _scramble, from the tuck on
	else:
		_k(a, "o:QB", 1.0, Vector2(drop_x + 0.5, 0.0))
	var qb_hold: Array = [[0.0, OFF_ALIGN["QB"]], [t_set, Vector2(drop_x, 0.0)]]
	_say(a, 0.06, "Snap. %s drops back" % qb_n, C_NEUTRAL)
	if is_screen:
		_say(a, 0.3, "Interior line slips out to set up the screen; the rush is let through", C_NEUTRAL)

	# --- pass rush vs protection (and scripted screen blocks)
	var rushing: Dictionary = {}
	var screen_shed: bool = false      # the tackler beat his screen block: his run to the carrier is already planned
	var any_beaten: bool = false
	for m in ctx.matchups:
		if m.role == "route" or m.role == "carry" or m.role == "yac" or m.role == "route_rep" or m.role == "wr_block" or m.role == "pursuit" or m.role == "help":
			continue
		if m.role == "rush" and _is_zone_drop(ctx, m) and (m.won or (absf(DEF_ALIGN[m.def_slot].y) >= 7.0 and not (sacked and res.blame_slot == m.off_slot))):
			# the call has this linebacker dropping into his zone: the lineman just sets, nobody is "engaged"
			var okd: String = "o:" + String(m.off_slot)
			var o0d: Vector2 = OFF_ALIGN[m.off_slot]
			_k(a, okd, 0.15, o0d + Vector2(-1.2, 0.0))
			_k(a, okd, 0.5, o0d + Vector2(-1.6, 0.0))
			_k(a, okd, 1.0, o0d + Vector2(-1.6, 0.0))
			continue
		var d0: Vector2 = DEF_ALIGN[m.def_slot]
		var dkey: String = "d:" + String(m.def_slot)
		rushing[String(m.def_slot)] = true
		if m.role == "screen":
			var o_s: Vector2 = OFF_ALIGN[m.off_slot]
			# The blocker and the defender run AT each other, each at his own real speed, so they meet where
			# both could actually get to (a lineman is slower, so the defender covers most of the ground).
			var o_go: Vector2 = o_s + Vector2(-0.8, 0.0)
			var v_blk: float = speed_of(ctx.off_team.player_at(String(m.off_slot)))
			var v_def: float = speed_of(ctx.def_team.player_at(String(m.def_slot)))
			var gap: float = o_go.distance_to(d0)
			var tm: float = clampf(gap / (v_blk + v_def) / dur, 0.2, 0.9)
			var meet: Vector2 = o_go + (d0 - o_go) * (v_blk / (v_blk + v_def))
			var okey_s: String = "o:" + String(m.off_slot)
			_k(a, okey_s, 0.08, o_go)
			_k(a, okey_s, tm, meet)
			_k(a, okey_s, 1.0, meet + Vector2(1.5 if m.won else -0.5, 0.0))
			_k(a, dkey, tm, meet + Vector2(0.9, 0.0))
			if not m.won and dkey == tackler_key and res.pass_outcome() == "complete":
				# he beat the block: he sheds it and runs the ball carrier down (at his own speed), not stays hooked up with the blocker
				var shed_from: Vector2 = meet + Vector2(0.9, 0.0)
				var reach: Vector2 = shed_from + (tackle_goal - shed_from).limit_length(0.9 * maxf(v_def, 5.0) * (1.0 - tm - 0.04) * dur)
				var t_run: float = clampf(tm + 0.04 + shed_from.distance_to(reach) / (0.9 * maxf(v_def, 5.0)) / dur, tm + 0.08, 1.0)
				_k(a, dkey, t_run, reach)
				_k(a, dkey, 1.0, reach)
				screen_shed = true
			else:
				_k(a, dkey, 1.0, meet + Vector2(2.2 if m.won else 0.3, 0.0))
			_block_callout(a, m, minf(tm + 0.03, 0.95), role, true)
			continue
		var is_qb_escape: bool = m.off_slot == "QB"
		var beaten: bool = not m.won
		if beaten:
			any_beaten = true
		var blamed: bool = sacked and res.blame_slot == m.off_slot
		var t_arrive: float = t_sack if blamed else clampf(t_throw + 0.04, 0.3 + 0.9 / dur, 0.62)
		if is_qb_escape:
			t_arrive = t_sack if sacked else 0.85
			if res.scramble and res.scramble_kind == "escape" and not beaten:
				t_arrive = float(timing["t_go"])      # he gets there as the quarterback makes him miss
			if not sacked:
				# an unblocked rusher who starts far away (a blitzing corner) needs the time to really get there
				var dist_q: float = d0.distance_to(Vector2(drop_x - 0.6, 0.4))
				t_arrive = maxf(t_arrive, minf(0.95, dist_q / (maxf(speed_of(m.def_player), 6.0) * 1.1) / dur))
			var mid_q: Vector2 = d0.lerp(Vector2(drop_x + 3.0, 0.0), 0.5)
			var leg1: float = d0.distance_to(mid_q)
			var leg2: float = mid_q.distance_to(Vector2(drop_x - 0.6, 0.4))
			_k(a, dkey, t_arrive * leg1 / maxf(leg1 + leg2, 0.1), mid_q)
			_k(a, dkey, t_arrive, Vector2(drop_x - 0.6, 0.4) if sacked else sample(qb_hold, t_arrive))
			if not beaten:
				_k(a, dkey, minf(t_arrive + 0.1, 1.0), Vector2(drop_x + 1.2, 1.4))
			if beaten and not sacked:
				_say(a, 0.6, "%s comes free off the edge" % _nm(m.def_player), C_BAD)
			if beaten:
				a["rush_arrive"] = maxf(float(a.get("rush_arrive", 0.0)), t_arrive)
			continue
		var o0: Vector2 = OFF_ALIGN[m.off_slot]
		# a rusher who starts far outside (a blitzing corner) meets his blocker near the pocket, and takes longer to get there
		var contact: Vector2 = Vector2(-0.3, clampf(d0.y * 0.9, -6.5, 6.5))
		var t_meet: float = 0.3
		var far: float = d0.distance_to(contact)
		if far > 7.0:
			t_meet = clampf(far / (maxf(speed_of(m.def_player), 6.0) * 1.1) / dur, 0.3, 0.6)
		var near_o: float = o0.distance_to(contact)
		if near_o > 3.0:
			# the blocker has to slide over to him: give him the time to really get there
			t_meet = maxf(t_meet, clampf(0.15 + near_o / (maxf(speed_of(m.off_player), 5.0) * 1.0) / dur, 0.3, 0.62))
		if beaten:
			if not blamed:
				# he still has to run from the contact point to the (possibly deep) quarterback
				var qb_pt: Vector2 = Vector2(drop_x - 0.5, 0.4 if d0.y >= 0.0 else -0.4)
				t_arrive = maxf(t_arrive, minf(0.95, t_meet + contact.distance_to(qb_pt) / (maxf(speed_of(m.def_player), 6.0) * 1.15) / dur))
			t_meet = minf(t_meet, maxf(t_arrive - 0.06, 0.2))
		var okey: String = "o:" + String(m.off_slot)
		_k(a, okey, minf(0.15, t_meet * 0.5), o0 + Vector2(-1.2, 0.0))
		if role != null and role.side == "defense" and _is_you(a, m):
			# the rush move bends the human defender's path
			var mv: String = String(ctx.choices.get("dl_rush", ""))
			var sgn: float = 1.0 if d0.y >= 0.0 else -1.0
			match mv:
				"speed":
					_k(a, dkey, 0.15, d0 + Vector2(0.8, sgn * 2.2))
				"swim":
					_k(a, dkey, 0.15, d0 + Vector2(0.7, -sgn * 1.0))
				"spin":
					_k(a, dkey, 0.1, d0 + Vector2(0.4, sgn * 1.4))
					_k(a, dkey, 0.2, d0 + Vector2(0.9, -sgn * 0.9))
			var names: Dictionary = {"speed": "speed-rushes", "bull": "bull-rushes", "swim": "swims past", "spin": "spins inside"}
			if names.has(mv):
				_say(a, 0.2, "You %s %s" % [names[mv], _nm(m.off_player)], C_NEUTRAL)
		_k(a, okey, t_meet, contact + Vector2(-0.6, 0.0))
		_k(a, dkey, t_meet, contact + Vector2(0.6, 0.0))
		if beaten:
			var qb_at: Vector2 = Vector2(drop_x - 0.5, 0.4 if d0.y >= 0.0 else -0.4)
			a["rush_arrive"] = maxf(float(a.get("rush_arrive", 0.0)), t_arrive)
			_k(a, dkey, t_arrive, qb_at + Vector2(0.8, 0.0))
			_k(a, okey, t_arrive, qb_at + Vector2(2.0, d0.y * 0.1))
			_k(a, dkey, 1.0, qb_at + Vector2(0.5, 0.3))
			_k(a, okey, 1.0, qb_at + Vector2(1.8, d0.y * 0.1))
			if not blamed:
				_say(a, 0.45, "%s beats %s" % [_nm(m.def_player), _nm(m.off_player)] if not _is_you(a, m)
						else "YOU vs %s: %s" % [_nm(m.off_player) if role.side == "defense" else _nm(m.def_player), role.grade_text(m)],
						C_GOOD if role.you_won(m) else C_BAD)
			if m.grade == "BEATEN BADLY":
				(a["down"] as Dictionary)[okey] = t_arrive
		else:
			_k(a, okey, 0.8, contact + Vector2(-1.2, 0.0))
			_k(a, dkey, 0.8, contact + Vector2(0.2, 0.0))
			_k(a, okey, 1.0, contact + Vector2(-1.3, 0.0))
			_k(a, dkey, 1.0, contact + Vector2(0.1, 0.0))
			if _is_you(a, m):
				_say(a, 0.35, "YOU vs %s: %s" % [_nm(m.off_player) if role.side == "defense" else _nm(m.def_player), role.grade_text(m)],
						C_GOOD if role.you_won(m) else C_BAD)
			elif m.grade == "DOMINANT WIN":
				_say(a, 0.35, "%s shuts down %s" % [_nm(m.off_player), _nm(m.def_player)], C_GOLD)
		if beaten and _is_you(a, m) and sacked and blamed:
			_say(a, 0.45, "YOU vs %s: %s" % [_nm(m.off_player) if role.side == "defense" else _nm(m.def_player), role.grade_text(m)], C_BAD)

	# a twist up front (drawn only: the pairs and their results are the engine's)
	if not is_screen and not quick:
		_stunt(a, ctx, res, role, dur)

	# a double team on the best rusher: a neighbour with no rusher of his own slides over and helps; a neighbour who leaves his
	# man to help only gets the caption (his man comes free)
	if not ctx.dbl.is_empty():
		var hk: String = "o:" + String(ctx.dbl["helper"])
		var rk: String = "d:" + String(ctx.dbl["rusher"])
		var bk: String = "o:" + String(ctx.dbl["blocker"])
		var hpl: Player = ctx.off_team.player_at(String(ctx.dbl["helper"]))
		var bpl: Player = ctx.off_team.player_at(String(ctx.dbl["blocker"]))
		var rpl: Player = ctx.def_team.player_at(String(ctx.dbl["rusher"]))
		if bool(ctx.dbl["free"]) and not _moved(a, hk) and _moved(a, bk) and _moved(a, rk):
			var hp: Vector2 = sample(_tr(a, hk), 0.0)
			var side: float = signf(hp.y - sample(_tr(a, bk), 0.0).y)
			if side == 0.0:
				side = 1.0
			var vh: float = speed_of(hpl)
			var prev_h: float = 0.0
			for th in [0.2, 0.4, 0.6, 0.8, 1.0]:
				var want_h: Vector2 = sample(_tr(a, bk), th) + Vector2(0.0, side * 1.3)
				hp += (want_h - hp).limit_length(vh * (th - prev_h) * dur)
				prev_h = th
				_k(a, hk, th, hp)
		_say(a, 0.3, "%s and %s double-team %s" % [_nm(bpl), _nm(hpl), _nm(rpl)] if bool(ctx.dbl["free"]) else "%s leaves his man to help on %s" % [_nm(hpl), _nm(rpl)], C_NEUTRAL)

	# defenders with a coverage or help assignment of their own are not borrowed to cover someone else
	var reserved_defs: Array = []
	for rmx in ctx.matchups:
		if rmx.role == "help" or rmx.role == "route" or rmx.role == "route_rep":
			reserved_defs.append(String(rmx.def_slot))
	a["reserved"] = reserved_defs

	# --- receivers
	var target_m: Matchup = null
	var route_ms: Dictionary = {}
	for m in ctx.matchups:
		if m.role == "route":
			route_ms[String(m.off_slot)] = m
			if m.off_slot == res.target_slot:
				target_m = m
	# Receivers who are not the read still run their route (the QB looks elsewhere).
	for m in ctx.matchups:
		if m.role == "route_rep" and not route_ms.has(String(m.off_slot)):
			route_ms[String(m.off_slot)] = m
	for s in _recv_slots():
		var start: Vector2 = OFF_ALIGN[s]
		var okey2: String = "o:" + s
		if route_ms.has(s):
			var rm: Matchup = route_ms[s]
			var depth: float = float(rm.meta.get("depth", 6))
			if s == res.target_slot and res.pass_outcome() == "complete":
				depth = float(res.air_yards)   # caught exactly where the result says
			var rtype: String = _route_type(rm.meta)
			var is_scr: bool = is_screen and rm.role == "route"
			var pts: Array = _route_plan(rtype, start, depth, is_scr)
			if rm.role == "route_rep":
				# a decoy only runs as far as he can actually get in the time available
				var reach: float = speed_of(ctx.off_team.player_at(s)) * t_catch * dur * 0.7
				var guard: int = 0
				while _path_len(start, pts) > reach and guard < 12:
					depth *= 0.85
					pts = _route_plan(rtype, start, depth, false)
					guard += 1
			var y_end: float = (pts[pts.size() - 1] as Vector2).y
			depth = (pts[pts.size() - 1] as Vector2).x
			var total_len: float = maxf(_path_len(start, pts), 0.01)
			var run_len: float = 0.0
			var prev_pt: Vector2 = start
			for p in pts:
				run_len += prev_pt.distance_to(p)
				prev_pt = p
				_k(a, okey2, maxf(t_catch * run_len / total_len, 0.02), p)
			if role != null and _is_you(a, rm) and rm.rolled:
				_say(a, maxf(0.2, t_catch - 0.12), "YOU vs %s: %s" % [_nm(rm.off_player) if role.side == "defense" else _nm(rm.def_player), role.grade_text(rm)],
						C_GOOD if role.you_won(rm) else C_BAD)
			if s == res.target_slot and res.pass_outcome() == "complete":
				_k(a, okey2, 1.0, Vector2(float(res.yards), y_end + (1.0 if y_end >= 0.0 else -1.0)))
			else:
				_k(a, okey2, 1.0, Vector2(depth + 4.0, y_end))
		elif not _moved(a, okey2):
			if s == "TE" or s == "RB" or s.begins_with("TE"):
				_k(a, okey2, 0.5, start + Vector2(-1.0 if s == "TE" else 0.0, 0.0))
			else:
				_k(a, okey2, 1.0, Vector2(10.0, start.y * 0.8))

	# the fullback steps into the protection
	if OFF_ALIGN.has("FB") and not _moved(a, "o:FB"):
		_k(a, "o:FB", 0.25, OFF_ALIGN["FB"] + Vector2(1.5, -1.0))
		_k(a, "o:FB", 0.7, OFF_ALIGN["FB"] + Vector2(1.5, -1.6))

	# --- coverage and zone drops (the target's defender is assigned first so the
	# play always has the right man near the catch / tackle)
	if tackler_key != "" and not screen_shed and not res.scramble and tackler_key != "d:" + ctx.cover_def(res.target_slot):
		# the defender best placed to run him down breaks toward the spot
		var tk_start: Vector2 = sample(_tr(a, tackler_key), 0.0)
		_k(a, tackler_key, 0.3 / dur, tk_start)
		var vt2: float = speed_of(ctx.def_team.player_at(tackler_key.substr(2)))
		if res.target_slot != "" and (a["tracks"] as Dictionary).has("o:" + res.target_slot):
			# he breaks on the catch and runs the receiver down at full speed (an intercept line to the man, not a slow drift to the end spot)
			var t_go: float = clampf(minf(t_catch - 0.12 / dur, 1.0 - tk_start.distance_to(tackle_goal) / (0.9 * vt2) / dur), 0.3 / dur, 0.85)
			_chase(a, tackler_key, "o:" + res.target_slot, tk_start, vt2 * 0.97, tackle_goal - final_pt, 1.0, dur, true, t_go)
		_k(a, tackler_key, 1.0, tackle_goal)
	var order: Array = _recv_slots()
	if res.target_slot != "" and order.has(res.target_slot):
		order.erase(res.target_slot)
		order.push_front(res.target_slot)
	var zone_mode: bool = not ctx.zone_set.is_empty()
	for pass_i in [0, 1]:
		for s in order:
			if ctx.cover_def(s) == "" or not _moved(a, "o:" + s):
				continue
			if zone_mode and s != res.target_slot:
				continue   # a zone man does not follow a receiver around: he sits in his zone (below)
			var rm2: Matchup = route_ms.get(s)
			var cover_slot_s: String = ctx.cover_def(s)
			if pass_i == 1:
				# second pass: a linebacker with a hook-zone assignment on this receiver (his only real rep) stays with him too
				cover_slot_s = ""
				for hm in ctx.matchups:
					if hm.role == "route_rep" and hm.off_slot == s and bool(hm.meta.get("hook", false)):
						rm2 = hm
						cover_slot_s = String(hm.def_slot)
				if cover_slot_s == "":
					continue
			var lost_rep: bool = rm2 != null and rm2.rolled and not rm2.won
			var dk: String = "d:" + cover_slot_s
			if _moved(a, dk):
				if not lost_rep:
					continue
				# His assigned man is busy covering someone else: the nearest free defender
				# takes him, so a lost route rep still looks covered.
				dk = _free_helper(a, sample(_tr(a, "o:" + s), 0.8))
				if dk == "":
					continue
			if screen_shed and dk == tackler_key:
				continue      # he already beat his screen block and is running the carrier down
			var offs: Vector2 = Vector2(-1.2, 0.8)
			if rm2 != null and rm2.rolled:
				offs = Vector2(-1.9, 0.9) if rm2.won else Vector2(0.4, 0.5)
			var ends_early: bool = res.outcome == "interception" and s == res.target_slot
			var t_stop: float = t_catch if ends_early else 1.0
			# Chase the receiver, but never faster than a real player can run.
			var prev_t: float = 0.0
			var prev_p: Vector2 = sample(_tr(a, dk), 0.0)
			var v_cover: float = speed_of(ctx.def_team.player_at(dk.substr(2)))
			v_cover = maxf(v_cover, speed_of(ctx.off_team.player_at(s)) * STICKY_SPEED)   # stays on his hip
			var zl_owner: Vector4 = Vector4(0.0, 0.0, 0.0, 0.0)
			if zone_mode and pass_i == 0 and ctx.zone_set.has(ctx.base_d(cover_slot_s)) and dk == "d:" + cover_slot_s:
				# the zone man who owns this route first drops to his landmark, then picks the receiver up as he enters it
				var zl0: Vector4 = ctx.zone_set[ctx.base_d(cover_slot_s)]
				zl_owner = zl0
				prev_p += (Vector2(zl0.x, zl0.y) - prev_p).limit_length(v_cover * 0.4 * dur)
				prev_t = 0.4
				_k(a, dk, 0.4, prev_p)
			var is_tackler: bool = dk == tackler_key and s == res.target_slot
			if is_tackler:
				t_stop = minf(t_stop, maxf(0.15, t_catch - 0.4 / dur))   # then he converges on the spot
			var shadow_ts: Array = []
			for tt0 in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]:
				if tt0 <= t_stop and tt0 > prev_t + 0.001:
					shadow_ts.append(tt0)
			if is_tackler and (shadow_ts.is_empty() or float(shadow_ts[shadow_ts.size() - 1]) < t_stop - 0.01):
				shadow_ts.append(t_stop)   # be right on his man at the catch, THEN converge on the tackle
			for tt in shadow_ts:
				var rtrack: Array = _tr(a, "o:" + s)
				var dirv: Vector2 = sample(rtrack, minf(tt + 0.04, 1.0)) - sample(rtrack, maxf(tt - 0.04, 0.0))
				dirv = dirv.normalized() if dirv.length() > 0.05 else Vector2(1.0, 0.0)
				# trail him along his actual direction of travel (routes cut across the field now)
				var want: Vector2 = sample(rtrack, tt) + (dirv * offs.x + Vector2(-dirv.y, dirv.x) * offs.y) * (0.5 + 0.5 * tt)
				if zl_owner.z > 0.0 and not is_tackler:
					want = _in_zone(want, zl_owner)      # (a zone man does not follow a receiver out of his area)
				# A coverage man never runs backwards through the offensive line after a back or
				# receiver who is still behind the line of scrimmage: he waits on his side of it.
				want.x = maxf(want.x, 1.2)
				var step: Vector2 = (want - prev_p).limit_length(v_cover * (tt - prev_t) * dur)
				prev_p += step
				prev_t = tt
				_k(a, dk, tt, prev_p)
			if is_tackler:
				_k(a, dk, 1.0, tackle_goal)
	# zone drops: every zone man takes his landmark and sits there; the one the ball is thrown into (and anyone waiting in the same
	# window) breaks on it, an interception goes to whoever the resolver says took it
	if zone_mode or not ctx.free_set.is_empty() or ctx.double_on != "":
		var ball_pt: Vector2 = Vector2(-99.0, 0.0)
		if res.target_slot != "" and _moved(a, "o:" + res.target_slot):
			ball_pt = sample(_tr(a, "o:" + res.target_slot), t_catch)
		var drops: Dictionary = ctx.zone_set if zone_mode else ctx.free_set.duplicate()
		if not zone_mode:
			# the defenders doubling the best receiver (man call): they play on him, not in a zone
			for ds in ctx.double_by:
				if not drops.has(String(ds)):
					drops[String(ds)] = Vector4(10.0, 0.0, 1.0, 1.0)
		for zb in drops:
			var zreal: String = ctx.real_d(String(zb))
			var zk: String = "d:" + zreal
			if not DEF_ALIGN.has(zreal) or _moved(a, zk):
				continue
			var zl: Vector4 = drops[zb]
			var land: Vector2 = Vector2(zl.x, zl.y)
			var vz: float = speed_of(ctx.def_team.player_at(zreal))
			var zp: Vector2 = sample(_tr(a, zk), 0.0)
			if not zone_mode and ctx.double_on != "" and ctx.double_by.has(String(zb)) \
					and _moved(a, "o:" + ctx.real_o(ctx.double_on)):
				_double_track(a, ctx, res, zk, zreal, String(zb), zp, vz, dur, t_catch, ball_pt, tackle_goal)
				continue
			zp += (land - zp).limit_length(vz * 0.45 * dur)
			_k(a, zk, 0.45, zp)
			var t_last: float = 0.45          # the time of his last keyframe (the final moves are limited by what is left of it)
			var breaks: bool = ball_pt.x > -90.0 and (res.window_slots.has(zreal) or res.int_by == zreal or res.big_hit == zreal) and res.target_slot != ""
			if breaks:
				var vb: float = vz * (1.25 if (res.int_by == zreal or res.big_hit == zreal) else 1.0)
				var to_ball: Vector2 = ball_pt + Vector2(-0.8, 0.5)
				var t_go: float = clampf(t_throw, 0.45, t_catch - 0.05)
				_k(a, zk, t_go, zp)
				zp = to_ball if res.int_by == zreal else zp + (to_ball - zp).limit_length(vb * (t_catch - t_go) * dur)
				_k(a, zk, t_catch, zp)
				t_last = maxf(t_catch, t_go)
			else:
				# the receiver he owns who is NOT getting the ball: he stays with him as he works through the zone (right on him when
				# the defender won the rep, a few steps off when the receiver did), otherwise he only shades toward the ball
				var cover_m: Matchup = null
				for mm in ctx.matchups:
					if (mm.role == "route" or mm.role == "route_rep") and mm.def_slot == zreal and mm.off_slot != res.target_slot 							and _moved(a, "o:" + String(mm.off_slot)) and not bool(mm.meta.get("keyed", false)):
						if cover_m == null or (cover_m.won and not mm.won):
							cover_m = mm
				if cover_m != null and (zone_mode or not ctx.double_by.has(String(zb))):
					var rtk: Array = _tr(a, "o:" + String(cover_m.off_slot))
					var offz: Vector2 = Vector2(-2.6, 1.4) if cover_m.won else Vector2(-1.2, 0.7)
					var prev_tz: float = 0.45
					for tz in [0.6, 0.75, 0.9]:
						var want_z: Vector2 = _in_zone(sample(rtk, tz) + offz, zl)
						want_z.x = maxf(want_z.x, 1.2)
						zp += (want_z - zp).limit_length(vz * (tz - prev_tz) * dur)
						prev_tz = tz
						_k(a, zk, tz, zp)
						t_last = tz
				elif ball_pt.x > -90.0 and t_catch > t_last + 0.01:
					zp += ((ball_pt - zp) * 0.2).limit_length(vz * (t_catch - t_last) * dur)   # shades toward the ball
					_k(a, zk, t_catch, zp)
					t_last = t_catch
			if res.pass_outcome() == "complete" and not res.touchdown and t_last < 0.97:
				zp += (tackle_goal - zp).limit_length(vz * (1.0 - t_last) * dur * 0.8)
			_k(a, zk, 1.0, zp)
	# deep help: the safety plays over the top of his receiver (closer and tighter if the receiver beats him)
	for hm in ctx.matchups:
		if hm.role != "help":
			continue
		var dkh: String = "d:" + String(hm.def_slot)
		var okh: String = "o:" + String(hm.off_slot)
		if _moved(a, dkh) or not _moved(a, okh):
			continue
		var vh: float = speed_of(ctx.def_team.player_at(String(hm.def_slot)))
		var prev_ph: Vector2 = sample(_tr(a, dkh), 0.0)
		var prev_th: float = 0.0
		# He lost his deep-help rep and the receiver he was over the top of takes it the distance: he cannot stay ahead of him.
		# On a bad loss he may slip (gray, down); otherwise he takes a bad angle and ends up trailing. A safety who won never does.
		# (a matchup's `won` means the OFFENSE won: the safety lost his rep when it is true)
		var burned: bool = res.pass_outcome() == "complete" and res.explosive and hm.won and String(hm.off_slot) == res.target_slot
		var slips: bool = burned and hm.grade == "DOMINANT WIN" and ((res.yards + String(hm.def_slot).length()) % 3 != 2)      # only a bad loss makes him fall
		var trail: bool = hm.won or (burned and not slips)
		for tth in [0.2, 0.4, 0.6, 0.8, 1.0]:
			var rp: Vector2 = sample(_tr(a, okh), tth)
			var want_h: Vector2 = rp + (Vector2(3.5, 0.6) if not trail else Vector2(-0.8, 0.5))
			want_h.x = maxf(want_h.x, 6.0 if not trail else 2.0)
			if not trail and tth > t_catch and res.pass_outcome() == "complete" and String(hm.off_slot) == res.target_slot:
				# the ball is caught: he is no longer "over the top", he comes up and meets the carrier (he does not run ahead of him)
				want_h = rp + Vector2(0.6, 0.3)
			if burned and not slips and tth > t_catch:
				want_h = rp + Vector2(-2.5 - 3.0 * (tth - t_catch), 1.0)   # a step behind and falling further back
			prev_ph += (want_h - prev_ph).limit_length(vh * (tth - prev_th) * dur)
			prev_th = tth
			_k(a, dkh, tth, prev_ph)
		if slips:
			var t_slip: float = clampf(t_catch + (1.0 - t_catch) * 0.2, 0.3, 0.85)
			var slip_at: Vector2 = sample(_tr(a, dkh), t_slip)
			_truncate(a, dkh, t_slip)
			_k(a, dkh, t_slip, slip_at)
			_k(a, dkh, 1.0, slip_at + Vector2(0.7, 0.3))   # he slides a little and stays down
			(a["down"] as Dictionary)[dkh] = t_slip
			_say(a, t_slip, "%s slips as %s gets over the top" % [_nm(hm.def_player), _nm(hm.off_player)], C_NEUTRAL)
		elif burned:
			_say(a, t_catch + 0.04, "%s takes a bad angle and %s is gone" % [_nm(hm.def_player), _nm(hm.off_player)], C_NEUTRAL)
	for s in DEF_ALIGN:
		var dk2: String = "d:" + s
		if _moved(a, dk2):
			continue
		var d1: Vector2 = DEF_ALIGN[s]
		if s.begins_with("LB"):
			_k(a, dk2, 0.6, Vector2(5.5, d1.y * 1.1))
		elif s.begins_with("S_"):
			_k(a, dk2, 0.6, Vector2(d1.x + 2.0, d1.y * 0.9))
		elif s.begins_with("CB"):
			_k(a, dk2, 0.6, d1 + Vector2(3.0, 0.0))
		elif is_screen:
			# Linemen were allowed upfield: get to the QB, then peel off after the screen.
			var qb_spot: Vector2 = sample(_tr(a, "o:QB"), 0.7)
			_k(a, dk2, 0.4, d1.lerp(qb_spot, 0.55))
			_k(a, dk2, 0.7, qb_spot + Vector2(0.9, d1.y * 0.05))
			# then he peels off after the ball, at his own speed (never faster than he can run)
			var vd3: float = speed_of(ctx.def_team.player_at(s))
			var peel_to: Vector2 = sample(_tr(a, "o:RB"), 0.95) + Vector2(-2.0, d1.y * 0.1)
			_k(a, dk2, 1.0, (qb_spot + Vector2(0.9, d1.y * 0.05)) + (peel_to - (qb_spot + Vector2(0.9, d1.y * 0.05))).limit_length(vd3 * 0.3 * dur * 0.95))
		else:
			# Not blocked and not blitzing from the line: this lineman drops into a hook zone.
			_k(a, dk2, 0.6, Vector2(d1.x + 2.5, d1.y * 0.8))

	# a completion that goes the distance: nobody stands and watches. Every defensive back and backer not tied up in a block breaks on
	# the carrier at his own real speed once he has the ball (the man he beat trails him, the rest run to cut him off).
	if res.pass_outcome() == "complete" and res.touchdown and res.target_slot != "" and (a["tracks"] as Dictionary).has("o:" + res.target_slot):
		var td_key: String = "o:" + res.target_slot
		for s in DEF_ALIGN:
			if rushing.has(s) or not (s.begins_with("S_") or s.begins_with("CB") or s.begins_with("LB")):
				continue
			var dk_td: String = "d:" + String(s)
			if not (a["tracks"] as Dictionary).has(dk_td):
				continue
			var td_from: Vector2 = sample(_tr(a, dk_td), t_catch)
			_truncate(a, dk_td, t_catch)
			var side_td: float = 1.0 if (DEF_ALIGN[s] as Vector2).y >= sample(_tr(a, td_key), t_catch).y else -1.0
			_td_chase(a, dk_td, td_key, td_from, speed_of(ctx.def_team.player_at(String(s))), t_catch, dur, side_td)

	# --- ball and result captions
	var ball: Array = [[0.0, Vector2(0.3, 0.0)], [0.08, sample(qb_hold, 0.08)]]
	if sacked:
		_follow(a, ball, "o:QB", 0.15, 1.0)
		var sacker: String = ""
		for m in ctx.matchups:
			if m.off_slot == res.blame_slot and m.role == "rush":
				sacker = _nm(m.def_player)
		_say(a, t_sack, "%s SACKS %s: loss of %d" % [sacker, qb_n, -res.yards], C_BAD)
		if res.outcome == "fumble_lost":
			var pop: Vector2 = Vector2(drop_x - 0.2, 1.8)
			ball.append([t_sack + 0.05, pop])
			ball.append([1.0, pop + Vector2(0.5, 0.6)])
			_say(a, 0.9, "FUMBLE! Recovered by the defense", C_BAD)
		a["ball"] = ball
		(a["down"] as Dictionary)["o:QB"] = t_sack
		return
	if res.scramble:
		_scramble(a, ctx, res, drop_x, float(timing["t_go"]), t_set)
		return
	_follow(a, ball, "o:QB", 0.15, t_throw)
	if target_m == null:
		# Thrown away: it sails out of bounds behind the receivers, not to anybody.
		ball.append([t_catch, Vector2(1.0, 24.5)])
		ball.append([1.0, Vector2(1.5, 26.0)])
		_say(a, t_throw, "Nobody is open", C_NEUTRAL)
		_say(a, t_catch + 0.05, "%s throws it away" % qb_n, C_NEUTRAL)
		a["ball"] = ball
		return

	var recv_n: String = _nm(target_m.off_player)
	var def_n: String = _nm(target_m.def_player)
	var okey3: String = "o:" + String(target_m.off_slot)
	var rpos: Vector2 = sample(_tr(a, okey3), t_catch)
	var open_target: bool = target_m.won
	a["focus"] = okey3
	_say(a, t_throw, "%s throws to %s" % [qb_n, recv_n] if open_target else "%s forces it to %s" % [qb_n, recv_n], C_NEUTRAL)
	match res.pass_outcome():      # (a catch fumbled away: the catch, then the ball comes out at the tackle)
		"complete":
			ball.append([t_catch, rpos])
			_follow(a, ball, okey3, t_catch + 0.05, T_HIT if res.rec_fumble else 1.0)
			_say(a, t_catch + 0.02, "%s catches it%s" % [recv_n, "" if open_target else " in tight coverage"],
					C_GOOD if open_target else C_GOLD)
			if res.explosive:
				var boom_t: float = t_catch + (1.0 - t_catch) * 0.3
				if res.explosive_kind == "deep":
					_say(a, t_catch + 0.03, "EXPLOSIVE! %s beats %s over the top" % [recv_n, def_n], C_GOLD)
				else:
					_say(a, boom_t, "EXPLOSIVE! %s breaks free after the catch" % recv_n, C_GOLD)
			var tackler_name: String = def_n
			if tackler_key != "":
				tackler_name = _nm(ctx.def_team.player_at(tackler_key.substr(2)))
			var end_txt: String = "%s tackled by %s%s: %s" % [recv_n, tackler_name, _assist_text(ctx, res), _gain(res.yards)]
			if res.touchdown:
				end_txt = "%s into the end zone: TOUCHDOWN!" % recv_n
			if res.rec_fumble:
				_catch_fumble_beat(a, ctx, res, ball, okey3, recv_n, tackler_name, role)
			else:
				_say(a, 0.97, end_txt, C_NEUTRAL if not res.touchdown else C_GOOD)
			if not res.touchdown:
				(a["down"] as Dictionary)[okey3] = 1.0
		"interception":
			var pick_slot: String = res.int_by if res.int_by != "" else String(target_m.def_slot)
			var dk3: String = "d:" + pick_slot
			if pick_slot != String(target_m.def_slot):
				def_n = _nm(ctx.def_team.player_at(pick_slot))
			ball.append([t_catch, rpos + Vector2(0.4, 0.3)])
			var back: Vector2 = rpos + Vector2(-minf(float(res.return_yards) * 0.5, 6.0) - 2.0, 0.8)
			_truncate(a, dk3, t_catch - 0.3)
			_k(a, dk3, t_catch, rpos + Vector2(0.4, 0.3))
			_k(a, dk3, 1.0, back)
			_follow(a, ball, dk3, t_catch + 0.05, 1.0)
			_say(a, t_catch + 0.02, "INTERCEPTED by %s!" % def_n, C_BAD)
		_:
			var miss: Vector2
			if res.big_hit != "":
				# a big hit over the middle: the hitter arrives with the ball, the receiver goes down and the ball pops out
				miss = rpos + Vector2(1.8, -1.8)
				var hk: String = "d:" + res.big_hit
				if _moved(a, hk):
					_k(a, hk, t_catch, rpos + Vector2(-0.4, 0.3))
				(a["down"] as Dictionary)[okey3] = t_catch + 0.04
				_say(a, t_catch + 0.02, "%s LAYS THE WOOD on %s: the ball is knocked loose!" % [_nm(ctx.def_team.player_at(res.big_hit)), recv_n], C_GOOD if role == null else C_NEUTRAL)
			elif res.defended_by != "" and open_target:
				# the receiver won his rep, but the defender still got a hand on the ball
				miss = rpos + Vector2(0.6, -0.8)
				_arrive_at_ball(a, ctx, res.defended_by, rpos + Vector2(-0.5, 0.5), t_catch, dur)
				_say(a, t_catch + 0.02, "%s gets a hand on it and breaks it up" % _nm(ctx.def_team.player_at(res.defended_by)), C_GOOD if role == null else C_NEUTRAL)
			elif res.defended_by != "":
				miss = rpos + Vector2(0.6, -0.8)
				_arrive_at_ball(a, ctx, res.defended_by, rpos + Vector2(-0.5, 0.5), t_catch, dur)      # the man the engine credits makes the play
				_say(a, t_catch + 0.02, "%s breaks it up" % _nm(ctx.def_team.player_at(res.defended_by)), C_GOOD if role == null else C_NEUTRAL)
			else:
				# Nobody broke it up: the engine says the quarterback missed (or the receiver dropped it). Show exactly that: the ball is
				# clearly off target, away from the defender too, so nobody looks like he should have made a play on it.
				var dk_pos: Vector2 = sample(_tr(a, "d:" + String(target_m.def_slot)), t_catch) if _moved(a, "d:" + String(target_m.def_slot)) else rpos + Vector2(-1.0, 0.6)
				var away: Vector2 = (rpos - dk_pos).normalized() if rpos.distance_to(dk_pos) > 0.3 else Vector2(1.0, 0.0)
				var cands: Array = []
				var line: String = ""
				match res.miss_reason:
					"dropped":
						cands = [rpos + away * 0.9]      # it hits his hands and falls on the side away from the defender
						line = "%s puts it on %s and he drops it" % [qb_n, recv_n]
					"overthrown":
						cands = [rpos + Vector2(5.0, 0.0), rpos + Vector2(5.0, 3.0), rpos + Vector2(5.0, -3.0), rpos + Vector2(6.5, 1.5), rpos + Vector2(6.5, -1.5)]
						line = "%s overthrows %s" % [qb_n, recv_n]
					"underthrown":
						cands = [rpos + Vector2(-4.2, 0.0), rpos + Vector2(-4.2, 3.0), rpos + Vector2(-4.2, -3.0), rpos + Vector2(-3.0, 4.0), rpos + Vector2(-3.0, -4.0)]
						line = "%s underthrows %s" % [qb_n, recv_n]
					"hurried":
						cands = [rpos + Vector2(5.5, 3.0), rpos + Vector2(5.5, -3.0), rpos + Vector2(7.0, 0.0), rpos + Vector2(-5.0, 3.5), rpos + Vector2(-5.0, -3.5)]
						line = "%s is hurried: the throw sails" % qb_n
					_:
						cands = [rpos + Vector2(0.0, 4.5), rpos + Vector2(0.0, -4.5), rpos + Vector2(2.0, 5.0), rpos + Vector2(2.0, -5.0), rpos + Vector2(-2.0, 5.0), rpos + Vector2(-2.0, -5.0)]
						line = "%s's pass is wide of %s" % [qb_n, recv_n]
				# the spot that is farthest from every defender (the ball must be clearly off target, with nobody who looks like he should have played it)
				miss = cands[0]
				if res.miss_reason != "dropped":
					var best_gap: float = -1.0
					for cpt in cands:
						var gap: float = 1e9
						for dk in (a["tracks"] as Dictionary):
							if String(dk).begins_with("d:"):
								gap = minf(gap, sample(_tr(a, String(dk)), minf(t_catch + 0.06, 1.0)).distance_to(cpt))
						gap = minf(gap, 2.2 * rpos.distance_to(cpt))      # (and clearly away from the receiver too)
						if gap > best_gap:
							best_gap = gap
							miss = cpt
				_say(a, t_catch + 0.02, line, C_NEUTRAL)
			ball.append([t_catch, miss])
			ball.append([1.0, miss + Vector2(0.4, 0.4)])
			_say(a, 0.97, "Incomplete", C_NEUTRAL)
	a["ball"] = ball
