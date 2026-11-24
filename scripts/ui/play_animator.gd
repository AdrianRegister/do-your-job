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
		a["duration"] = 2.6
		var kick_x: float = float(res.yards)
		a["ball"] = [[0.0, Vector2(0.0, 0.0)], [0.12, Vector2(-13.0, 0.0)], [0.3, Vector2(-13.0, 0.0)],
				[0.9, Vector2(kick_x, 0.0)]]
		_say(a, 0.15, "Snap to the punter", C_NEUTRAL)
		_say(a, 0.85, "Punt: %d yards" % res.yards, C_NEUTRAL)
		return a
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
	if ctx.kind == "field_goal":
		a["duration"] = 2.6
		var goal_x: float = float(100 - ctx.ball_on) + 10.0
		var good: bool = res.outcome == "field_goal_good"
		a["ball"] = [[0.0, Vector2(-6.0, 0.0)], [0.3, Vector2(-6.0, 0.0)], [0.9, Vector2(goal_x, 0.0 if good else 3.5)]]
		_say(a, 0.15, "Snap and hold", C_NEUTRAL)
		_say(a, 0.85, "The kick is GOOD!" if good else "The kick is NO GOOD", C_GOOD if good else C_BAD)
		return a
	_init_tracks(a)
	if res.outcome == "penalty":
		_penalty(a, ctx, res)
		return a
	if String(ctx.off_call["type"]) == "run":
		_run(a, ctx, res, role)
	else:
		_pass(a, ctx, res, role)
	_separate(a, ctx)
	if role != null:
		var cap: String = role.choice_caption(ctx)
		if cap != "":
			_say(a, 0.1, cap, C_NEUTRAL)
	_sort_callouts(a)
	if not ctx.motion.is_empty():
		_apply_motion_preroll(a, ctx)
	return a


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
	if a.has("t_catch"):
		a["t_catch"] = p + float(a["t_catch"]) * f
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
	if not String(m.def_slot).begins_with("LB"):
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
		_say(a, t, "%s %s %s" % [off_n, "pancakes" if verb_block else "locks up", def_n], C_GOLD)
	elif m.grade == "BEATEN BADLY":
		_say(a, t, "%s beats %s" % [def_n, off_n], Color(1.0, 0.7, 0.4))


# ---------------------------------------------------------------- penalty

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
	if culprit == null and res.penalty_def != "":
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
	var rb_end: Vector2 = Vector2(yards, hole_y * 0.6)
	var mid_x: float = clampf(yards * 0.4, -1.0, 3.0)
	var hand_pt: Vector2 = Vector2(-3.0, 0.0)
	if float(ctx.off_call.get("carry", {}).get("edge", 0.0)) != 0.0:
		# he takes the ball on the move, already heading to the far side
		hand_pt = Vector2(-2.6, -2.0 * signf((OFF_ALIGN[cs] as Vector2).y))
	var hole_pt: Vector2 = Vector2(mid_x, hole_y)
	var hug: Vector2 = Vector2(-1.2, 0.9)

	var blocked: Dictionary = {}
	for m in ctx.matchups:
		if m.role == "block":
			blocked[String(m.def_slot)] = true
	var support_slot: String = String(support_m.def_slot) if support_m != null else ""

	# --- TIMING, solved in seconds from real speeds. The back must be able to run his path
	# and the tackler must be able to get to the spot where the back ends up.
	var v_rb: float = speed_of(rb) * 0.97
	var s1: float = maxf(0.6, (OFF_ALIGN[cs] as Vector2).distance_to(hand_pt) / v_rb * 1.08)
	var s2: float = s1 + maxf(0.7, hand_pt.distance_to(hole_pt) / v_rb * 1.08)
	var s_end: float = maxf(s2 + hole_pt.distance_to(rb_end) / v_rb, 2.8 if tackled_early else 3.2)

	# Receivers block downfield: each one runs at the defender over him and they engage. A won block
	# seals that defender away from the play; a lost one only delays him.
	var wr_pairs: Array = []        # {m, meet, t_s, push}
	var wr_lost: Dictionary = {}
	var budget_s: float = maxf(s_end, 3.0) * 0.78
	for wm in ctx.matchups:
		if wm.role != "wr_block" or blocked.has(String(wm.def_slot)):
			continue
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
	var dur: float = maxf(s_end / t_end, 3.4)
	a["duration"] = dur
	var scale: float = 3.4 / dur     # blocks and decoys keep their natural pace in seconds
	var t1: float = s1 / dur
	var t2: float = s2 / dur

	# RB: handoff, hole, (burst), finish
	_k(a, ckey, t1, hand_pt)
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
		_k(a, okey, t_hit, contact)
		_k(a, okey, t_end, contact + Vector2(push, 0.0))
		_k(a, dkey, t_hit, d0 + Vector2(-0.3, 0.0))
		if penetrator != null and m == penetrator:
			_k(a, dkey, t_end, rb_end + hug)
		else:
			_k(a, dkey, t_end, d0 + Vector2(push, 0.0))
		_block_callout(a, m, t_hit + 0.02, role, true)
		if m.grade == "DOMINANT WIN":
			(a["down"] as Dictionary)[dkey] = t_hit + 0.12
		elif m.grade == "BEATEN BADLY":
			(a["down"] as Dictionary)[okey] = t_hit + 0.12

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
	for s in DEF_ALIGN:
		if blocked.has(s):
			continue
		var d1: Vector2 = DEF_ALIGN[s]
		var vd2: float = speed_of(ctx.def_team.player_at(String(s)))
		var key: String = "d:" + String(s)
		var goal: Vector2
		if String(s) == tackler_slot and not res.touchdown:
			goal = rb_end + hug
		elif String(s) == support_slot and broke_free:
			goal = d1 + ((rb_end + Vector2(-3.0, 1.8)) - d1).limit_length(vd2 * reach_s)
		else:
			var trail: Vector2 = Vector2(-1.6 - 0.5 * float(i % 3), -0.8 + 0.8 * float(i % 3))
			goal = d1 + ((rb_end + trail) - d1).limit_length(vd2 * reach_s)
		if wr_engaged.has(String(s)):
			# he fought off the receiver's block, then chases from there (never faster than he can run)
			var from_pt: Vector2 = wr_engaged[String(s)]
			var t_free: float = float(_tr(a, key)[_tr(a, key).size() - 1][0])
			var left_s: float = maxf((t_end - t_free) * dur, 0.3)
			var tgt: Vector2 = rb_end + hug if String(s) == tackler_slot and not res.touchdown else rb_end + Vector2(-1.8, -0.8)
			_k(a, key, t_end, from_pt + (tgt - from_pt).limit_length(vd2 * left_s * 0.9))
			i += 1
			continue
		_k(a, key, t_end * 0.4, d1.lerp(goal, 0.4))
		_k(a, key, t_end * 0.75, d1.lerp(goal, 0.75))
		_k(a, key, t_end, goal)
		i += 1

	# captions and ball
	var rb_n: String = _nm(rb)
	if approach != "":
		var lbl: Dictionary = {"bounce": "bounces it outside", "cutback": "cuts back against the flow", "press": "presses the line", "downhill": "hits it downhill"}
		if lbl.has(approach):
			_say(a, t2, "%s %s" % [rb_n, lbl[approach]], C_NEUTRAL)
	_say(a, 0.06, "Snap. %s takes the handoff" % rb_n, C_NEUTRAL)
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
	var complete: bool = res.outcome == "complete"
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


static func _pass(a: Dictionary, ctx: PlayContext, res: PlayResult, role: PlayerRole) -> void:
	var play: Dictionary = ctx.off_call
	var qb: Player = ctx.off_team.player_at("QB")
	var qb_n: String = _nm(qb)
	var is_screen: bool = bool(play.get("screen", false))
	var quick: bool = float(play.get("pass_pro_bonus", 0.0)) > 5.0
	var sacked: bool = res.outcome == "sack" or res.outcome == "fumble_lost"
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
	a["tackler"] = tackler_key
	a["t_catch"] = t_catch

	# --- QB
	var t_sack: float = 0.72
	var t_set: float = maxf(0.05, t_throw - 0.4 / dur)
	_k(a, "o:QB", t_set, Vector2(drop_x, 0.0))
	if sacked:
		_k(a, "o:QB", t_sack, Vector2(drop_x - 1.0, 0.6))
		_k(a, "o:QB", 1.0, Vector2(drop_x - 1.2, 0.6))
	else:
		_k(a, "o:QB", 1.0, Vector2(drop_x + 0.5, 0.0))
	var qb_hold: Array = [[0.0, OFF_ALIGN["QB"]], [t_set, Vector2(drop_x, 0.0)]]
	_say(a, 0.06, "Snap. %s drops back" % qb_n, C_NEUTRAL)
	if is_screen:
		_say(a, 0.3, "Interior line slips out to set up the screen; the rush is let through", C_NEUTRAL)

	# --- pass rush vs protection (and scripted screen blocks)
	var rushing: Dictionary = {}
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
			if s == res.target_slot and res.outcome == "complete":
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
			if s == res.target_slot and res.outcome == "complete":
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
	if tackler_key != "" and tackler_key != "d:" + ctx.cover_def(res.target_slot):
		# the defender best placed to run him down breaks toward the spot
		_k(a, tackler_key, 0.3 / dur, sample(_tr(a, tackler_key), 0.0))
		_k(a, tackler_key, 1.0, tackle_goal)
	var order: Array = _recv_slots()
	if res.target_slot != "" and order.has(res.target_slot):
		order.erase(res.target_slot)
		order.push_front(res.target_slot)
	for pass_i in [0, 1]:
		for s in order:
			if ctx.cover_def(s) == "" or not _moved(a, "o:" + s):
				continue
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
			var is_tackler: bool = dk == tackler_key and s == res.target_slot
			if is_tackler:
				t_stop = minf(t_stop, maxf(0.15, t_catch - 0.4 / dur))   # then he converges on the spot
			var shadow_ts: Array = []
			for tt0 in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]:
				if tt0 <= t_stop:
					shadow_ts.append(tt0)
			if is_tackler and (shadow_ts.is_empty() or float(shadow_ts[shadow_ts.size() - 1]) < t_stop - 0.01):
				shadow_ts.append(t_stop)   # be right on his man at the catch, THEN converge on the tackle
			for tt in shadow_ts:
				var rtrack: Array = _tr(a, "o:" + s)
				var dirv: Vector2 = sample(rtrack, minf(tt + 0.04, 1.0)) - sample(rtrack, maxf(tt - 0.04, 0.0))
				dirv = dirv.normalized() if dirv.length() > 0.05 else Vector2(1.0, 0.0)
				# trail him along his actual direction of travel (routes cut across the field now)
				var want: Vector2 = sample(rtrack, tt) + (dirv * offs.x + Vector2(-dirv.y, dirv.x) * offs.y) * (0.5 + 0.5 * tt)
				# A coverage man never runs backwards through the offensive line after a back or
				# receiver who is still behind the line of scrimmage: he waits on his side of it.
				want.x = maxf(want.x, 1.2)
				var step: Vector2 = (want - prev_p).limit_length(v_cover * (tt - prev_t) * dur)
				prev_p += step
				prev_t = tt
				_k(a, dk, tt, prev_p)
			if is_tackler:
				_k(a, dk, 1.0, tackle_goal)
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
		# He won his deep-help rep, yet the receiver he was over the top of still takes it the distance: he cannot stay
		# ahead of him like a lead blocker. Either he slips (gray, down) or takes a bad angle and ends up trailing.
		var burned: bool = res.outcome == "complete" and res.explosive and not hm.won and String(hm.off_slot) == res.target_slot
		var slips: bool = burned and ((res.yards + String(hm.def_slot).length()) % 3 != 2)
		var trail: bool = hm.won or (burned and not slips)
		for tth in [0.2, 0.4, 0.6, 0.8, 1.0]:
			var rp: Vector2 = sample(_tr(a, okh), tth)
			var want_h: Vector2 = rp + (Vector2(3.5, 0.6) if not trail else Vector2(-0.8, 0.5))
			want_h.x = maxf(want_h.x, 6.0 if not trail else 2.0)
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
	match res.outcome:
		"complete":
			ball.append([t_catch, rpos])
			_follow(a, ball, okey3, t_catch + 0.05, 1.0)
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
			_say(a, 0.97, end_txt, C_NEUTRAL if not res.touchdown else C_GOOD)
			if not res.touchdown:
				(a["down"] as Dictionary)[okey3] = 1.0
		"interception":
			var dk3: String = "d:" + String(target_m.def_slot)
			ball.append([t_catch, rpos + Vector2(0.4, 0.3)])
			var back: Vector2 = rpos + Vector2(-minf(float(res.return_yards) * 0.5, 6.0) - 2.0, 0.8)
			_truncate(a, dk3, t_catch - 0.3)
			_k(a, dk3, t_catch, rpos + Vector2(0.4, 0.3))
			_k(a, dk3, 1.0, back)
			_follow(a, ball, dk3, t_catch + 0.05, 1.0)
			_say(a, t_catch + 0.02, "INTERCEPTED by %s!" % def_n, C_BAD)
		_:
			var miss: Vector2
			if open_target:
				miss = rpos + Vector2(3.0, 2.6)   # off target, sails past a covered-by-nobody receiver
				_say(a, t_catch + 0.02, "%s's pass is off target" % qb_n, C_NEUTRAL)
			else:
				miss = rpos + Vector2(0.6, -0.8)
				_say(a, t_catch + 0.02, "%s breaks it up" % def_n, C_GOOD if role == null else C_NEUTRAL)
			ball.append([t_catch, miss])
			ball.append([1.0, miss + Vector2(0.4, 0.4)])
			_say(a, 0.97, "Incomplete", C_NEUTRAL)
	a["ball"] = ball
