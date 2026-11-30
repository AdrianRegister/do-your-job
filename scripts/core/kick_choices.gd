class_name KickChoices
extends RefCounted
## The kicker's and the punter's pre-snap menus (the human special-teamer's decisions). The coordinator calls the kick
## (StCoordinator); the human chooses HOW to execute it, with the same three archetypes as every other position:
##   technique (a style duel: power against placement, by the distance), trajectory (a risk dial: a high arc against the rush),
##   aim (a read and react: the wind, which the human only sees through a noisy read, so he can read it wrong).
## Wind is only in the game when a human kicks or punts (AI against AI games have none, so the league calibration is untouched).
## Every function is pure: GameState passes in the picks and the wind and gets the effects back.

const AIM_STEP: float = 9.0        # mph of crosswind one aim click counters
const CROSS_PEN: float = 0.55      # accuracy rating points lost per mph of uncorrected crosswind
const ALONG_FG: float = 0.35       # yards of field goal distance per mph of tail (+) or head (-) wind
const ALONG_PUNT: float = 0.45     # yards of gross punt per mph
const ALONG_KO: float = 0.55       # yards of kickoff flight per mph

const FG_TECH: Array = [
	{"key": "smooth", "label": "Smooth swing", "desc": "The standard kick. No gamble: no gain, no cost.", "long": 0.0, "mid": 0.0, "short": 0.0},
	{"key": "drive", "label": "Drive through it", "desc": "All leg: worth about two yards from long range, a little worse than normal from short and mid range (you swing harder than you need to).", "long": -2.2, "mid": -0.4, "short": 0.8},
	{"key": "place", "label": "Place it", "desc": "Aim small and ease off: a touch better inside the 47, but it costs about a yard and a half of range on the long ones.", "long": 1.6, "mid": -0.2, "short": -0.6},
]
const ARC: Array = [
	{"key": "normal", "label": "Normal arc", "desc": "The usual trajectory.", "block": 1.0, "dist": 0.0},
	{"key": "high", "label": "Get it up", "desc": "A higher kick is hard to block (a third of the usual risk) but loses about a yard of distance.", "block": 0.35, "dist": 1.0},
]
const AIM: Array = [
	{"key": "left", "label": "Aim left", "desc": "Start the ball left of your target: it counters a wind pushing it right.", "aim": -9.0},
	{"key": "center", "label": "Straight", "desc": "Aim at the middle: right when there is no crosswind.", "aim": 0.0},
	{"key": "right", "label": "Aim right", "desc": "Start the ball right of your target: it counters a wind pushing it left.", "aim": 9.0},
]
const PUNT_TECH: Array = [
	{"key": "balanced", "label": "Balanced", "desc": "A normal punt.", "stats": {}},
	{"key": "boom", "label": "Boom it", "desc": "Distance first: power +7, accuracy -6, hang time -4. More yards, more touchbacks and returns.", "stats": {"punt_power": 7.0, "punt_accuracy": -6.0, "hang_time": -4.0}},
	{"key": "hang", "label": "Hang it high", "desc": "Hang time first: hang +9, power -5. Fewer yards, but the coverage is there and the returner has to fair catch.", "stats": {"hang_time": 9.0, "punt_power": -5.0}},
	{"key": "pin", "label": "Pin them", "desc": "Placement first: accuracy +9, power -6. Short of the end zone and out of bounds, not into a touchback. The coordinator's directional call fits it.", "stats": {"punt_accuracy": 9.0, "punt_power": -6.0}},
]
const KO_TECH: Array = [
	{"key": "balanced", "label": "Balanced", "desc": "A normal kickoff.", "stats": {}, "cov": 0.0, "flight": 0.0},
	{"key": "boom", "label": "Boom it", "desc": "Leg first: power +6, accuracy -5. More touchbacks, a bit more risk of a kick out of bounds.", "stats": {"kick_power": 6.0, "kick_accuracy": -5.0, "kickoff": 5.0}, "cov": 0.0, "flight": 0.0},
	{"key": "hang", "label": "Hang time", "desc": "A high, shorter kick: the coverage gets down the field, the returner gets less.", "stats": {"kick_power": -3.0}, "cov": 0.35, "flight": -3.0},
]


# ------------------------------------------------------------------- groups

## The choice groups of a kick, in the shape the pre-snap UI draws: {id, head, handler, default, read, options:[{key,label,desc,bonus}]}.
## `kick` is the ctx.kick of the play ({kind, dist, call, wind, hint}).
static func groups(kind: String, kick: Dictionary) -> Array:
	var out: Array = []
	match kind:
		"field_goal", "xp":
			out.append(_group("tech", "Kick technique", FG_TECH, "smooth", ""))
			if kind == "field_goal":
				out.append(_group("arc", "Trajectory", ARC, "normal", ""))
		"punt":
			out.append(_group("tech", "Punt technique", PUNT_TECH, "balanced", ""))
		"kickoff":
			if String(kick.get("call", "deep")) != "onside" and String(kick.get("call", "deep")) != "surprise":
				out.append(_group("tech", "Kickoff technique", KO_TECH, "balanced", ""))
	var g: Dictionary = _group("aim", "Aim (read the wind)", AIM, "center", "wind")
	g["read_text"] = "[b]The flag:[/b] %s  [color=#9aa7b8](a read, not a measurement: a better kicker reads it right more often)[/color]" % String((kick.get("hint", {}) as Dictionary).get("text", "calm"))
	out.append(g)
	return out


static func _group(id: String, head: String, opts: Array, default_key: String, read: String) -> Dictionary:
	var options: Array = []
	for o in opts:
		options.append({"key": String(o["key"]), "label": String(o["label"]), "desc": String(o["desc"]), "bonus": 0.0})
	return {"id": id, "head": head, "handler": "kick", "default": default_key, "read": read, "options": options}


static func default_picks(kind: String) -> Dictionary:
	var d: Dictionary = {"aim": "center"}
	match kind:
		"field_goal", "xp":
			d["tech"] = "smooth"
			d["arc"] = "normal"
		"punt":
			d["tech"] = "balanced"
		"kickoff":
			d["tech"] = "balanced"
	return d


static func _find(opts: Array, key: String) -> Dictionary:
	for o in opts:
		if String(o["key"]) == key:
			return o
	return opts[0]


# --------------------------------------------------------------------- wind

## The wind of one kick: {along (mph, + = at the kicker's back), cross (mph, + = pushes the ball right)}. `base` is the game's wind speed.
static func make_wind(base: float, rng: RandomNumberGenerator) -> Dictionary:
	var s: float = base * rng.randf_range(0.6, 1.2)
	var ang: float = rng.randf() * TAU
	return {"along": s * cos(ang), "cross": s * sin(ang)}


## What the human sees: a noisy read of the wind. A better kicker (accuracy) reads it better. Returns {text, along, cross}.
static func read_wind(wind: Dictionary, acc: float, rng: RandomNumberGenerator) -> Dictionary:
	var sd: float = clampf((100.0 - acc) * 0.22, 2.0, 7.0)
	var along: float = float(wind["along"]) + rng.randfn(0.0, sd * 0.5)
	var cross: float = float(wind["cross"]) + rng.randfn(0.0, sd)
	var parts: Array = []
	if absf(along) >= 4.0:
		parts.append("%d mph %s" % [roundi(absf(along)), "at your back" if along > 0.0 else "in your face"])
	if absf(cross) >= 4.0:
		parts.append("%d mph pushing it %s" % [roundi(absf(cross)), "right" if cross > 0.0 else "left"])
	return {"text": "calm" if parts.is_empty() else ", ".join(parts), "along": along, "cross": cross}


## The accuracy rating points the crosswind costs after the aim.
static func cross_penalty(wind: Dictionary, aim_key: String) -> float:
	var aim: float = float(_find(AIM, aim_key)["aim"])
	return CROSS_PEN * absf(float(wind.get("cross", 0.0)) + aim)


## The aim an AI kicker takes: he reads the wind with a little error and corrects for it.
static func ai_aim(wind: Dictionary, rng: RandomNumberGenerator) -> String:
	var est: float = float(wind.get("cross", 0.0)) + rng.randfn(0.0, 3.0)
	if est > 4.5:
		return "left"
	if est < -4.5:
		return "right"
	return "center"


# ------------------------------------------------------------------- effects

## What the picks and the wind do to a kick. kind: "field_goal" | "xp" | "punt" | "kickoff". Returns
## {stats: {stat: delta}, dshift (yards of effective field goal distance), gshift (yards of punt gross), fshift (kickoff flight),
##  block (block chance multiplier), cov (coverage edge added)}.
static func effects(kind: String, picks: Dictionary, wind: Dictionary, dist: int = 0) -> Dictionary:
	var fx: Dictionary = {"stats": {}, "dshift": 0.0, "gshift": 0.0, "fshift": 0.0, "block": 1.0, "cov": 0.0}
	var along: float = float(wind.get("along", 0.0))
	var pen: float = cross_penalty(wind, String(picks.get("aim", "center")))
	match kind:
		"field_goal", "xp":
			var t: Dictionary = _find(FG_TECH, String(picks.get("tech", "smooth")))
			var band: String = "long" if dist >= 48 else ("mid" if dist >= 38 else "short")
			var arc: Dictionary = _find(ARC, String(picks.get("arc", "normal")))
			fx["dshift"] = float(t[band]) + float(arc["dist"]) - along * ALONG_FG
			fx["block"] = float(arc["block"])
			fx["stats"] = {"kick_accuracy": -pen}
		"punt":
			var st: Dictionary = (_find(PUNT_TECH, String(picks.get("tech", "balanced")))["stats"] as Dictionary).duplicate()
			st["punt_accuracy"] = float(st.get("punt_accuracy", 0.0)) - pen
			fx["stats"] = st
			fx["gshift"] = along * ALONG_PUNT
		"kickoff":
			var kt: Dictionary = _find(KO_TECH, String(picks.get("tech", "balanced")))
			var ks: Dictionary = (kt["stats"] as Dictionary).duplicate()
			ks["kick_accuracy"] = float(ks.get("kick_accuracy", 0.0)) - pen
			fx["stats"] = ks
			fx["cov"] = float(kt["cov"])
			fx["fshift"] = float(kt["flight"]) + along * ALONG_KO
	return fx


## A copy of the player with stat deltas applied (the kick is resolved with it; the real player is not changed).
static func adjusted(p: Player, deltas: Dictionary) -> Player:
	if deltas.is_empty():
		return p
	var q := Player.new()
	q.full_name = p.full_name
	q.pos = p.pos
	q.uid = p.uid
	q.team_id = p.team_id
	q.energy = p.energy
	q.stats = p.stats.duplicate()
	for k in deltas:
		q.stats[k] = clampf(float(q.stats.get(k, 70.0)) + float(deltas[k]), 1.0, 110.0)
	return q


# ------------------------------------------------------------------ the returner's menus
## The human returner (the team's KR or PR, a role player or backup at running back, receiver or defensive back) takes the other
## side of a kick. The coordinator calls the return; he chooses the approach (a risk dial), the lane (a read of where the coverage is
## soft, which can be wrong) and, on a kickoff in the end zone, whether to bring it out, or, on a punt, whether to fair catch.

const RET_APPROACH: Array = [
	{"key": "straight", "label": "North-south", "desc": "Catch it and go straight up the field: fewer big plays, almost no risk of a fumble.", "rmean": 0.0, "rsd": 0.85, "rlong": 0.8, "rtd": 0.8, "rfum": 0.006},
	{"key": "patient", "label": "Set up the wall", "desc": "Let the blocks form before you commit: a little more yardage, little risk.", "rmean": 0.8, "rsd": 0.9, "rlong": 1.0, "rtd": 1.0, "rfum": 0.005},
	{"key": "bounce", "label": "Bounce it outside", "desc": "Look for the big one: a lot more long returns and touchdowns, but a lost yard here and there and a real chance to put it on the ground.", "rmean": -0.6, "rsd": 1.35, "rlong": 1.7, "rtd": 1.6, "rfum": 0.028},
]
const RET_LANE: Array = [
	{"key": "left", "label": "Left lane", "desc": "Run to the left side of the field.", "lane": 0},
	{"key": "middle", "label": "Up the middle", "desc": "Run straight at the middle of the coverage.", "lane": 1},
	{"key": "right", "label": "Right lane", "desc": "Run to the right side of the field.", "lane": 2},
]
const RET_ZONE: Array = [
	{"key": "smart", "label": "Your judgment", "desc": "Bring it out of the end zone when it is short and the field is open, kneel it when it is deep (the usual).", "zone": "smart"},
	{"key": "out", "label": "Always bring it out", "desc": "Return everything: more returns, more big plays, and starts inside the 25 now and then.", "zone": "out"},
	{"key": "tb", "label": "Take the touchback", "desc": "Kneel every ball in the end zone: the ball is spotted at the 35.", "zone": "tb"},
]
const RET_CATCH: Array = [
	{"key": "as_called", "label": "As called", "desc": "Do what the coordinator called: return it, or a fair catch.", "rpick": "as_called"},
	{"key": "fair", "label": "Fair catch", "desc": "Signal for it: no return, no risk, and the ball is spotted where you caught it.", "rpick": "fair"},
	{"key": "return", "label": "Return it", "desc": "Field it and run, whatever the call said.", "rpick": "return"},
]


static func return_groups(kind: String, kick: Dictionary) -> Array:
	var out: Array = []
	if kind == "kickoff":
		out.append(_group("zone", "End zone", RET_ZONE, "smart", ""))
	elif kind == "punt":
		out.append(_group("catch", "The catch", RET_CATCH, "as_called", ""))
	out.append(_group("approach", "Approach", RET_APPROACH, "straight", ""))
	var g: Dictionary = _group("lane", "Lane (read the coverage)", RET_LANE, "middle", "coverage")
	g["read_text"] = "[b]The look:[/b] %s  [color=#9aa7b8](a read, not the truth: a returner with better vision reads it right more often)[/color]" % String((kick.get("lane_hint", {}) as Dictionary).get("text", "no read"))
	out.append(g)
	return out


static func return_defaults() -> Dictionary:
	return {"zone": "smart", "catch": "as_called", "approach": "straight", "lane": "middle"}


## Which lane of the coverage is soft (0 left, 1 middle, 2 right) and what the returner sees of it.
static func make_lane(rng: RandomNumberGenerator) -> int:
	var r: float = rng.randf()
	return 0 if r < 0.3 else (1 if r < 0.7 else 2)


static func lane_hint(truth: int, vision: float, rng: RandomNumberGenerator) -> Dictionary:
	var right: bool = rng.randf() < clampf(0.45 + (vision - 60.0) * 0.012, 0.4, 0.9)
	var shown: int = truth
	if not right:
		shown = (truth + 1 + rng.randi_range(0, 1)) % 3
	var names: Array = ["the left side looks soft: the coverage is bunched to the right", "the coverage is balanced: the lane is up the middle", "the right side looks soft: the coverage is bunched to the left"]
	return {"text": String(names[shown]), "shown": shown}


## The effects of a returner's picks on a return: {rmean, rsd, rlong, rtd, rfum, zone, rpick}.
static func return_effects(picks: Dictionary, lane_truth: int) -> Dictionary:
	var ap: Dictionary = _find(RET_APPROACH, String(picks.get("approach", "straight")))
	var lane: Dictionary = _find(RET_LANE, String(picks.get("lane", "middle")))
	var hit: bool = int(lane["lane"]) == lane_truth
	var rmean: float = float(ap["rmean"]) + (2.5 if hit else -1.5)
	var rlong: float = float(ap["rlong"]) * (1.4 if hit else 0.8)
	return {"rmean": rmean, "rsd": float(ap["rsd"]), "rlong": rlong, "rtd": float(ap["rtd"]) * (1.3 if hit else 0.8), "rfum": float(ap["rfum"]),
			"zone": String(_find(RET_ZONE, String(picks.get("zone", "smart")))["zone"]), "rpick": String(_find(RET_CATCH, String(picks.get("catch", "as_called")))["rpick"]), "lane_hit": hit}


# --------------------------------------------------------------- the long snapper's menus
## The long snapper (a playable position of his own) snaps on every field goal, extra point and punt of his team. The kicker and
## the punter still choose their kicks; he chooses the snap (a risk dial: speed against accuracy) and, on a punt, whether to block first
## or release downfield.

const SNAP: Array = [
	{"key": "normal", "label": "Normal snap", "desc": "The usual snap and the usual block.", "stats": {}, "block": 1.0},
	{"key": "fast", "label": "Quick snap", "desc": "Get it back fast: a quarter fewer blocks, but the hold is rushed (accuracy -7, speed +8).", "stats": {"snap_speed": 8.0, "snap_accuracy": -7.0}, "block": 0.75},
	{"key": "placed", "label": "Place the snap", "desc": "A perfect spiral to the hold: a cleaner kick, but a fifth more blocks (accuracy +8, speed -6).", "stats": {"snap_accuracy": 8.0, "snap_speed": -6.0}, "block": 1.2},
]
const SNAP_RELEASE: Array = [
	{"key": "block", "label": "Block first", "desc": "Hold up the man across from you: the protection is as it always is.", "cov": 0.0, "block": 1.0},
	{"key": "release", "label": "Release downfield", "desc": "Get out and run with the gunners: the coverage is better, the protection a third weaker.", "cov": 0.3, "block": 1.3},
]


static func snap_groups(kind: String) -> Array:
	var out: Array = [_group("snap", "The snap", SNAP, "normal", "")]
	if kind == "punt":
		out.append(_group("release", "After the snap", SNAP_RELEASE, "block", ""))
	return out


static func snap_defaults() -> Dictionary:
	return {"snap": "normal", "release": "block"}


## {stats (the snapper's), block (multiplier), cov (coverage edge added)}.
static func snap_effects(picks: Dictionary, kind: String) -> Dictionary:
	var sn: Dictionary = _find(SNAP, String(picks.get("snap", "normal")))
	var fx: Dictionary = {"stats": sn["stats"], "block": float(sn["block"]), "cov": 0.0}
	if kind == "punt":
		var rl: Dictionary = _find(SNAP_RELEASE, String(picks.get("release", "block")))
		fx["block"] = float(fx["block"]) * float(rl["block"])
		fx["cov"] = float(rl["cov"])
	return fx


# ------------------------------------------------------------------ the gunner's menus
## A gunner (a role player or backup at receiver or defensive back who is on the punt team) beats the jam at the line and runs
## down the field to down the ball. His release is a style duel against the man who jams him (read: the jammer's style, which can
## be misread); winning the rep helps the coverage, losing it gives the returner room.

const GUN_RELEASE: Array = [
	{"key": "speed", "label": "Speed release", "desc": "Go outside and run past him: beats a strong, slow jammer, loses to a quick-handed one.", "style": 0},
	{"key": "power", "label": "Power release", "desc": "Drive through his chest: beats a finesse jammer, loses to a fast one who gets his hands on you early.", "style": 1},
	{"key": "swim", "label": "Swim past him", "desc": "Quick hands and a swim move: beats a fast jammer who overruns it, loses to a strong one who stays square.", "style": 2},
]
const JAM_STYLES: Array = ["power", "finesse", "speed"]       # what the jammer relies on; speed beats power, power beats finesse, finesse beats speed
const JAM_NAMES: Array = ["a strong, slow jammer", "a finesse jammer", "a fast jammer"]


static func gunner_groups(kick: Dictionary) -> Array:
	var out: Array = [_group("release", "Release", GUN_RELEASE, "speed", "")]
	var g: Dictionary = _group("jam", "Read the jammer", [{"key": "x", "label": "(a read, no choice)", "desc": "What you can see of the man across from you.", "bonus": 0.0}], "x", "jam")
	g["read_text"] = "[b]The jammer:[/b] %s  [color=#9aa7b8](a read: a gunner who knows the game reads it right more often)[/color]" % String((kick.get("jam_hint", {}) as Dictionary).get("text", "no read"))
	g["no_buttons"] = true
	out.append(g)
	return out


static func player_gunner_rating(p: Player) -> float:
	var second: float = p.stat("blocking") if p.pos == "WR" else 0.5 * p.stat("man_coverage") + 0.5 * p.stat("tackling")
	return 0.6 * p.stat("speed") + 0.4 * second


static func gunner_defaults() -> Dictionary:
	return {"release": "speed"}


static func make_jam(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0, 2)        # index into JAM_STYLES


static func jam_hint(truth: int, awareness: float, rng: RandomNumberGenerator) -> Dictionary:
	var right: bool = rng.randf() < clampf(0.45 + (awareness - 55.0) * 0.012, 0.4, 0.9)
	var shown: int = truth if right else (truth + 1 + rng.randi_range(0, 1)) % 3
	return {"text": String(JAM_NAMES[shown]), "shown": shown}


## The chance the gunner beats the jam: his rating against the jammer's (a better-drilled unit jams better), with the style duel.
static func gunner_win_chance(gunner_rating: float, jam_edge: float, picks: Dictionary, jam_truth: int) -> float:
	var mine: int = int(_find(GUN_RELEASE, String(picks.get("release", "speed")))["style"])
	# the duel is a cycle: a release beats the jammer of its own index and loses to the next (speed beats power, loses to finesse;
	# power beats finesse, loses to speed; swim beats speed, loses to power)
	var duel: float = 6.0 if jam_truth == mine else (-5.0 if jam_truth == (mine + 1) % 3 else 0.0)
	var diff: float = gunner_rating - (70.0 + 14.0 * jam_edge) + duel
	return clampf(1.0 / (1.0 + exp(-diff / 12.0)), 0.1, 0.9)
