class_name SpecialTeams
extends RefCounted
## Kicks, punts and returns, decided by the ratings of the people involved (the specialists K, P and LS, and the two returners).
## The special teams coordinators pick the calls (StCoordinator) and set how well drilled each unit is (Team.unit_edge, -1 to +1);
## `opts` carries both into the kick: {call, rcall, cov, ret} (cov = the kicking team's edge, ret = the receiving team's). A plain
## {} is a standard call by two average units. Every function takes the rng of the game and returns a plain Dictionary, so
## GameState decides what it means (spot, score, clock).
##
## Reference (a league-average specialist is 75): field goals about 97% inside 30 yards, 85% from the 40s, 70% from 50 to 55,
## 40% at 60+; extra points 94%; a punt averages 46 gross and 41 net; a kickoff starts the drive near the 30.

## Field goal chance by the distance of the kick (attempt length in yards, with the snap and hold included): [yards, chance].
const FG_TABLE: Array = [[18.0, 0.995], [30.0, 0.97], [35.0, 0.945], [40.0, 0.905], [45.0, 0.85], [50.0, 0.76], [55.0, 0.62], [60.0, 0.43], [65.0, 0.24], [70.0, 0.11], [80.0, 0.02]]
const AVERAGE: float = 75.0     # the rating of a stand-in specialist (a team with none on its roster)


# ------------------------------------------------------------------- ratings

## How well the kicker kicks field goals: accuracy and leg together (0-100).
static func fg_skill(k: Player) -> float:
	return 0.5 * k.stat("kick_accuracy") + 0.5 * k.stat("kick_power")


static func snap_skill(ls: Player) -> float:
	return 0.6 * ls.stat("snap_accuracy") + 0.4 * ls.stat("snap_speed")


## The returner's rating (0-100) from the stats he has.
static func return_skill(p: Player) -> float:
	return DepthRules.return_rating(p.stats)


# ---------------------------------------------------------------- field goals

## Chance a kick of `dist` yards (the attempt length) is good, with this kicker and this snapper.
static func fg_chance(k: Player, ls: Player, dist: float) -> float:
	var shift: float = (fg_skill(k) - AVERAGE) * 0.36
	if dist >= 48:
		shift += (k.stat("kick_power") - AVERAGE) * 0.10 * clampf(float(dist - 48) / 10.0, 0.0, 1.0)   # a long one is mostly leg
	var eff: float = dist - shift
	var p: float = _table(FG_TABLE, eff)
	p *= 1.0 - clampf((78.0 - snap_skill(ls)) * 0.0012, -0.01, 0.03)      # a rushed or bad snap and hold costs a little
	return clampf(p, 0.01, 0.995)


## A role player's or backup's game grade for his special teams work alone (returns and gunner reps), from his counters; -1 when he had none.
static func duty_grade(line: Dictionary) -> float:
	var kr: float = float(line.get("kr", 0.0))
	var pr: float = float(line.get("pr", 0.0))
	var fc: float = float(line.get("pr_fc", 0.0))
	var reps: float = float(line.get("gun_reps", 0.0))
	if kr + pr + fc + reps <= 0.0:
		return -1.0
	var g: float = 68.0
	if kr > 0.0:
		g += clampf((float(line.get("kr_yds", 0.0)) / kr - 22.0) * 0.9, -12.0, 14.0) + 6.0 * float(line.get("kr_td", 0.0))
	if pr > 0.0:
		g += clampf((float(line.get("pr_yds", 0.0)) / pr - 9.0) * 1.2, -10.0, 14.0)
	if reps > 0.0:
		g += clampf((float(line.get("gun_wins", 0.0)) / reps - 0.5) * 24.0, -9.0, 9.0) + 2.5 * float(line.get("downs", 0.0)) + 1.5 * float(line.get("st_tackles", 0.0))
	g -= 9.0 * float(line.get("fumbles", 0.0))
	return clampf(g, 25.0, 95.0)


const AVERAGE_XP: float = 0.9475      # what an average kicker makes of an extra point

static var _avg_k: Player
static var _avg_ls: Player


## What an average kicker (and snapper) makes of a field goal from `dist`: the baseline a human kicker's grade is measured against.
static func average_fg(dist: int) -> float:
	if _avg_k == null or _avg_ls == null:
		var k := Player.new()
		k.stats = {"kick_power": AVERAGE, "kick_accuracy": AVERAGE, "kickoff": AVERAGE}
		var ls := Player.new()
		ls.stats = {"snap_accuracy": AVERAGE, "snap_speed": AVERAGE, "blocking": 70.0}
		_avg_ls = ls
		_avg_k = k      # (both are complete before either is visible: games run on several threads)
	return fg_chance(_avg_k, _avg_ls, float(dist))


static func _table(tbl: Array, x: float) -> float:
	if x <= float((tbl[0] as Array)[0]):
		return float((tbl[0] as Array)[1])
	for i in range(1, tbl.size()):
		var a: Array = tbl[i - 1]
		var b: Array = tbl[i]
		if x <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (x - float(a[0])) / (float(b[0]) - float(a[0])))
	return float((tbl[tbl.size() - 1] as Array)[1])


## A field goal try. Returns {good, blocked, chance}.
static func field_goal(k: Player, ls: Player, dist: int, rng: RandomNumberGenerator, opts: Dictionary = {}) -> Dictionary:
	var block_p: float = clampf(0.010 - (ls.stat("blocking") - 70.0) * 0.00008, 0.004, 0.02)
	block_p *= clampf(1.0 - 0.5 * float(opts.get("cov", 0.0)) + 0.5 * float(opts.get("ret", 0.0)), 0.4, 2.0)      # the protection against the rush
	block_p *= float(opts.get("block", 1.0))
	if rng.randf() < block_p:
		return {"good": false, "blocked": true, "chance": 0.0}
	var p: float = fg_chance(k, ls, float(dist) + float(opts.get("dshift", 0.0)))      # (a human kicker's technique and the wind shift the distance)
	return {"good": rng.randf() < p, "blocked": false, "chance": p}


static func xp_chance(k: Player, dshift: float = 0.0) -> float:
	return clampf(0.955 + (k.stat("kick_accuracy") - 78.0) * 0.0025 - dshift * 0.012, 0.85, 0.995)


# --------------------------------------------------------------------- punts

## A punt from the punting team's `ball_on` (yards from their own goal line). Returns
## {kind: "touchback" | "fair_catch" | "out" | "downed" | "return" | "blocked", gross, land (yards from the punting team's goal line),
##  ret (return yards), spot (where the other team's drive starts, yards from THEIR goal line), net}.
static func punt(p: Player, ls: Player, ret: Player, ball_on: int, rng: RandomNumberGenerator, opts: Dictionary = {}) -> Dictionary:
	var power: float = p.stat("punt_power")
	var acc: float = p.stat("punt_accuracy")
	var hang: float = p.stat("hang_time")
	var cov: float = float(opts.get("cov", 0.0))        # the punting team's coverage and protection
	var rdg: float = float(opts.get("ret", 0.0))        # the receiving team's blocking and rush
	var call: String = String(opts.get("call", "standard"))
	var rcall: String = String(opts.get("rcall", "return"))
	var rpick: String = String(opts.get("rpick", "as_called"))      # a human returner's own catch decision
	if rpick == "fair" and rcall != "rush":
		rcall = "safe"
	elif rpick == "return" and rcall == "safe":
		rcall = "return"
	var block_p: float = clampf(0.006 - (ls.stat("blocking") - 70.0) * 0.00005, 0.002, 0.012)
	block_p *= clampf(1.0 - 0.45 * cov + 0.45 * rdg, 0.4, 2.0)
	if rcall == "rush":
		block_p *= 3.2
	block_p *= float(opts.get("block", 1.0))         # a human snapper's snap and block
	if rng.randf() < block_p:
		var back: int = rng.randi_range(0, 6)
		return {"kind": "blocked", "gross": 0, "land": ball_on - back, "ret": 0, "spot": clampi(100 - (ball_on - back), 1, 99), "net": -back}
	var mean: float = 48.2 + (power - AVERAGE) * 0.17 + (hang - AVERAGE) * 0.04
	mean += float(opts.get("gshift", 0.0))       # the wind
	if call == "directional":
		mean -= 3.0           # placed for the sideline, not for distance
	var gross: int = clampi(roundi(rng.randfn(mean, 7.0)), 20, 78)
	var land: int = ball_on + gross
	if land >= 92 and rng.randf() < clampf(0.38 + (acc - AVERAGE) * 0.01 + (0.25 if call == "directional" else 0.0), 0.2, 0.95):
		gross = maxi(20, 100 - ball_on - rng.randi_range(2, 12))      # near the goal line the punter aims short of it (a directional or coffin-corner kick)
		land = ball_on + gross
	if land >= 100:
		# into the end zone: a good punter drops it inside the ten (a coffin-corner kick) more often than not when it is close
		var drop_p: float = clampf(0.28 + (acc - AVERAGE) * 0.012 + (hang - AVERAGE) * 0.006, 0.05, 0.6)
		if land <= 112 and rng.randf() < drop_p:
			var inside: int = rng.randi_range(1, 9)
			return {"kind": "downed", "gross": 100 - inside - ball_on, "land": 100 - inside, "ret": 0, "spot": inside, "net": 100 - inside - ball_on}
		return {"kind": "touchback", "gross": gross, "land": land, "ret": 0, "spot": 20, "net": 80 - ball_on}
	var fair_p: float = clampf(0.35 + (hang - AVERAGE) * 0.004 - (return_skill(ret) - AVERAGE) * 0.002, 0.15, 0.55)
	var out_p: float = clampf(0.065 + (AVERAGE - acc) * 0.0012, 0.02, 0.14)
	var down_p: float = clampf(0.09 + (acc - AVERAGE) * 0.002 + (hang - AVERAGE) * 0.0015, 0.04, 0.2)
	down_p += 0.04 * cov                # a drilled coverage unit gets down the ball more often
	if call == "directional":
		out_p += 0.06 * (0.5 + clampf((acc - 60.0) / 40.0, 0.0, 1.0))
		down_p += 0.04
		fair_p -= 0.08
	var gun: int = int(opts.get("gun", 0))          # a human gunner's rep: +1 he beat the jam, -1 he was jammed
	if gun > 0:
		down_p += 0.10
		fair_p += 0.05
	elif gun < 0:
		down_p -= 0.04
	if rcall == "safe":
		fair_p = 0.8
	elif rcall == "rush":
		fair_p = 0.05
	if land >= 65:
		down_p += 0.06                # a short field: the coverage team downs it
	var r: float = rng.randf()
	var theirs: int = 100 - land      # the receiving team's yard line where it comes down
	# fielding the punt cleanly: a returner with poor hands muffs one now and then (the punting team recovers most of them)
	var hands: float = ret.stat("hands") if ret.stats.has("hands") else ret.stat("ball_skills")
	var muff_p: float = clampf(0.014 + (70.0 - hands) * 0.0004, 0.005, 0.04)
	if rcall == "rush" and rng.randf() < 0.14:
		return {"kind": "rough", "gross": gross, "land": land, "ret": 0, "spot": theirs, "net": 0}      # roughing the kicker: a first down for the punting team
	if r < fair_p:
		if rng.randf() < muff_p * 0.35:
			return {"kind": "fumble", "muff": true, "gross": gross, "land": land, "ret": 0, "spot": theirs, "net": gross}
		return {"kind": "fair_catch", "gross": gross, "land": land, "ret": 0, "spot": theirs, "net": gross}
	r -= fair_p
	if r < out_p:
		return {"kind": "out", "gross": gross, "land": land, "ret": 0, "spot": theirs, "net": gross}
	r -= out_p
	if r < down_p:
		var roll: int = rng.randi_range(0, 7)          # it bounces on before the gunners down it
		var spot: int = maxi(theirs - roll, 1)
		return {"kind": "downed", "gross": gross + roll, "land": land + roll, "ret": 0, "spot": spot, "net": gross + roll}
	if rng.randf() < muff_p * 0.5:
		return {"kind": "fumble", "muff": true, "gross": gross, "land": land, "ret": 0, "spot": theirs, "net": gross}
	var mean_r: float = 6.2 + (return_skill(ret) - AVERAGE) * 0.11 - (hang - AVERAGE) * 0.05
	mean_r += 1.5 * rdg - 1.7 * cov       # the blocking in front of him against the coverage chasing him
	if call == "directional":
		mean_r -= 2.5
	if rcall == "rush":
		mean_r -= 3.0                      # no wall was set up
	mean_r += float(opts.get("rmean", 0.0)) - 1.5 * float(gun)
	var ry: int = roundi(rng.randfn(mean_r, 6.0 * float(opts.get("rsd", 1.0))))
	# a breakdown in coverage: a bad unit gives these up, a good one seldom does
	var long_p: float = (0.025 + (return_skill(ret) - AVERAGE) * 0.0005) * clampf(1.0 + 0.9 * (rdg - cov), 0.3, 2.2) * float(opts.get("rlong", 1.0))
	if rcall == "rush":
		long_p *= 0.4
	long_p *= 0.7 if gun > 0 else (1.3 if gun < 0 else 1.0)
	if rng.randf() < long_p:
		ry += rng.randi_range(14, 38)         # a long return
	ry = clampi(ry, -4, 70)
	var td_p: float = 0.009 * pow(return_skill(ret) / AVERAGE, 2.0) * clampf(1.0 + 0.9 * (rdg - cov), 0.3, 2.2) * float(opts.get("rtd", 1.0))
	if rcall != "safe" and rng.randf() < td_p:
		return {"kind": "td", "gross": gross, "land": land, "ret": theirs, "spot": 100, "net": gross - theirs}      # all the way back
	if opts.has("rfum") and rng.randf() < float(opts["rfum"]):
		var fspot: int = clampi(theirs + ry / 2, 1, 99)      # the ball is out: the punting team recovers where it came loose
		return {"kind": "fumble", "gross": gross, "land": land, "ret": ry / 2, "spot": fspot, "net": gross - ry / 2}
	var hold_p: float = clampf(0.045 * (1.0 - 0.5 * rdg), 0.02, 0.08)      # a sloppy unit holds more
	if ry > 3 and rng.randf() < hold_p:
		var hret: int = ry / 2 - 10                                      # the return is called back: holding, ten yards from the spot
		return {"kind": "return", "pen": "holding", "gross": gross, "land": land, "ret": hret, "run": ry, "spot": clampi(theirs + hret, 1, 99), "net": gross - hret}      # run: the yards he actually ran, for the animation
	return {"kind": "return", "gross": gross, "land": land, "ret": ry, "spot": clampi(theirs + ry, 1, 99), "net": gross - ry}


# ------------------------------------------------------------------ kickoffs

## The standard deep kickoff from the 35 (the dynamic kickoff). The kicker aims to land it just short of the goal line (a touchback now starts at the 35,
## so a kick into the end zone hands the receivers a free 35): an average kicker's ball comes down about 1.5 yards short, and a long one runs through. Returns
## {kind: "touchback" | "return" | "short" | "out" | "td", flight, catch (yards from the receiving team's goal line, negative in the end zone),
##  ret, start (where their drive starts, yards from their own goal line)}.
static func kickoff(k: Player, ret: Player, rng: RandomNumberGenerator, opts: Dictionary = {}) -> Dictionary:
	var power: float = k.stat("kick_power")
	var acc: float = k.stat("kick_accuracy")
	var cov: float = float(opts.get("cov", 0.0))        # the kicking team's coverage
	var rdg: float = float(opts.get("ret", 0.0))        # the receiving team's blocking
	var call: String = String(opts.get("call", "deep"))
	var rr: float = return_skill(ret)
	if call == "onside" or call == "surprise":
		return _onside(k, cov, rdg, rng, call == "surprise")
	if call == "squib":
		# a low, short ball: no touchback, no big return, a start near the 30
		var sf: int = roundi(rng.randfn(46.0 + (power - AVERAGE) * 0.06, 5.0))
		var sc: int = 65 - sf
		var sr: int = maxi(roundi(rng.randfn(13.0 + (rr - AVERAGE) * 0.08 + 1.5 * rdg - 1.5 * cov, 5.0)), 0)
		return {"kind": "return", "flight": sf, "catch": sc, "ret": sr, "start": clampi(sc + sr, 1, 99), "call": "squib"}
	var flight: int = roundi(rng.randfn(63.5 + (power - AVERAGE) * 0.18 + (k.stat("kickoff") - AVERAGE) * 0.06 - (4.0 if call == "directional" else 0.0) + float(opts.get("fshift", 0.0)), 4.8))
	var oob_p: float = clampf(0.02 + (AVERAGE - acc) * 0.0012 + (0.015 if call == "directional" else 0.0), 0.005, 0.08)
	if rng.randf() < oob_p:
		return {"kind": "out", "flight": flight, "catch": 0, "ret": 0, "start": 40}
	if flight < 46:
		return {"kind": "short", "flight": flight, "catch": 0, "ret": 0, "start": 40}      # fell short of the landing zone: the ball is spotted at the 40
	var depth: int = flight - 65          # yards past the goal line (positive = in the end zone)
	var catch_spot: int = 65 - flight
	if depth > 0:
		if depth > 9:
			return {"kind": "touchback", "flight": flight, "catch": -depth, "ret": 0, "start": 35}      # out the back of the end zone
		# a touchback is placed at the 35 (the 2025 rule): a returner who catches it in the end zone almost always kneels it, and only a ball he
		# catches right at the back line is ever worth running out (a return of 21 from there starts at the 19)
		var p_ret: float = clampf(0.10 - float(depth) * 0.03 + (rr - AVERAGE) * 0.003, 0.0, 0.3)
		var zone: String = String(opts.get("zone", "smart"))
		if zone == "out":
			p_ret = 0.97
		elif zone == "tb":
			p_ret = 0.0
		if rng.randf() >= p_ret:
			return {"kind": "touchback", "flight": flight, "catch": -depth, "ret": 0, "start": 35}
		catch_spot = -depth
	var td_p: float = 0.0035 * pow(rr / AVERAGE, 2.0) * clampf(1.0 + 0.7 * (rdg - cov), 0.3, 2.2) * float(opts.get("rtd", 1.0))
	if call == "directional":
		td_p *= 0.5
	if rng.randf() < td_p:
		return {"kind": "td", "flight": flight, "catch": catch_spot, "ret": 100 - catch_spot, "start": 100}
	var mean_r: float = 23.5 + (rr - AVERAGE) * 0.22 + (AVERAGE - k.stat("kickoff")) * 0.03
	mean_r += 2.4 * rdg - 2.6 * cov       # the wall in front of him against the lanes the coverage keeps
	if call == "directional":
		mean_r -= 3.5
	mean_r += float(opts.get("rmean", 0.0))
	var ry: int = roundi(rng.randfn(mean_r, 7.5 * float(opts.get("rsd", 1.0))))
	if rng.randf() < 0.04 * clampf(1.0 + 0.8 * (rdg - cov), 0.3, 2.2) * float(opts.get("rlong", 1.0)):      # a coverage breakdown
		ry += rng.randi_range(14, 36)
	ry = maxi(ry, 0) if catch_spot >= 0 else maxi(ry, 2)
	var start: int = clampi(catch_spot + ry, 1, 99)
	var kpen: String = ""
	var run: int = ry          # the yards he actually ran (the animation shows the run, then the flag)
	if ry > 6 and not opts.has("rfum") and rng.randf() < clampf(0.04 * (1.0 - 0.5 * rdg), 0.015, 0.07):
		ry = ry / 2 - 10          # holding on the return: ten yards back from the spot
		start = clampi(catch_spot + ry, 1, 99)
		kpen = "holding"
	if opts.has("rfum") and rng.randf() < float(opts["rfum"]):
		return {"kind": "fumble", "flight": flight, "catch": catch_spot, "ret": ry / 2, "start": clampi(catch_spot + ry / 2, 1, 99)}      # the kicking team recovers
	return {"kind": "return", "pen": kpen, "flight": flight, "catch": catch_spot, "ret": ry, "run": run, "start": start}


## An onside kick: a short, bouncing ball, the hands team against the kicking team's coverage. Returns
## {kind: "onside_won" | "onside_lost", start}: `start` is where the team that has the ball begins, yards from ITS own goal line.
static func _onside(k: Player, cov: float, rdg: float, rng: RandomNumberGenerator, surprise: bool = false) -> Dictionary:
	var p: float = clampf(0.12 + (k.stat("kick_accuracy") - AVERAGE) * 0.003 + 0.04 * cov - 0.04 * rdg, 0.04, 0.3)
	if surprise:
		p = clampf(p + 0.30 - 0.1 * rdg, 0.2, 0.6)         # the hands team is not set for it
	if rng.randf() < p:
		return {"kind": "onside_won", "flight": 14, "catch": 0, "ret": 0, "start": rng.randi_range(46, 55)}
	return {"kind": "onside_lost", "flight": 14, "catch": 0, "ret": 0, "start": rng.randi_range(40, 50)}
