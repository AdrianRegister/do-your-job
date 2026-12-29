class_name PackageRules
extends RefCounted
## The defense's personnel decisions (playbook.json "package_model"):
##  - how much nickel and dime the DC plays: his own lean (a coach's style, Team.dc_nickel_lean) plus his roster (the nickel corner
##    against the linebacker he replaces: a team with a poor nickel stays in base with its third linebacker, unless that one is worse);
##  - who plays the dime spot (CB4): the third linebacker, when he rates higher there than the corner and can still cover;
##  - who blitzes when the call sends the linebacker the nickel replaced: the nickel himself, or (more often) the Mike, with the
##    nickel taking the Mike's job; a nickel who rushes well keeps more of them.
## The overalls are DepthRules' (NB for the nickel / dime spot, LB for a linebacker), from the starters (the depth chart, not who is
## resting this snap).

const LEAN_SD: float = 0.65        # a coach's nickel lean, logit units (generated from his name: see default_lean)


static func cfg(pb: Playbook) -> Dictionary:
	return pb.package_model if pb != null and not pb.package_model.is_empty() else _defaults()


static func _defaults() -> Dictionary:
	return {"edge_per_10": 1.0, "edge_cap": 12.0, "dime_edge_share": 0.5, "dime_lb_margin": 7.0, "dime_lb_cov_floor": 4.0,
			"nb_blitz_keep": 0.18, "nb_blitz_rush_ref": 78.0, "nb_blitz_rush_scale": 12.0, "long_dime": 0.2, "short_base": 2.0}


## A coach's nickel lean when he has none recorded: drawn once from his name (the same in every save and in the headless tools).
static func default_lean(coach_name: String) -> float:
	if coach_name == "":
		return 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("nickel_lean|" + coach_name)
	return roundf(clampf(rng.randfn(0.0, LEAN_SD), -2.5 * LEAN_SD, 2.5 * LEAN_SD) * 100.0) / 100.0


static func _ovr(p: Player, kind: String) -> float:
	return 60.0 if p == null else DepthRules.overall_at(p.stats, kind)


static func _starter(t: Team, slot: String) -> Player:
	var p: Player = t.starters.get(slot)
	return p if p != null else t.players.get(slot)


static func _coverage(p: Player) -> float:
	return 50.0 if p == null else (p.stat("man_coverage") + p.stat("zone_coverage")) / 2.0


## Does the third linebacker take the dime spot? He must rate higher there (NB overall) than the corner by dime_lb_margin, and his
## coverage must be within dime_lb_cov_floor of the corner's (the dime is a coverage package).
static func dime_lb(pb: Playbook, t: Team) -> bool:
	var c: Dictionary = cfg(pb)
	var lb: Player = _starter(t, "LB_R")
	var cb: Player = _starter(t, "CB4")
	if lb == null or cb == null or lb == cb:
		return false
	return _ovr(lb, "NB") >= _ovr(cb, "NB") + float(c.get("dime_lb_margin", 2.0)) \
			and _coverage(lb) >= _coverage(cb) - float(c.get("dime_lb_cov_floor", 8.0))


## The nickel edge: the nickel corner's NB overall minus the third linebacker's LB overall (who comes off for him).
static func nickel_edge(t: Team) -> float:
	return _ovr(_starter(t, "CB3"), "NB") - _ovr(_starter(t, "LB_R"), "LB")


## The dime edge: the dime man's NB overall (the corner, or the third linebacker when he takes the spot) minus the Will's LB overall.
static func dime_edge(pb: Playbook, t: Team) -> float:
	var man: Player = _starter(t, "LB_R") if dime_lb(pb, t) else _starter(t, "CB4")
	return _ovr(man, "NB") - _ovr(_starter(t, "LB_L"), "LB")


## The DC's multipliers on the nickel and dime weights of his package table: {nickel, dime}.
static func package_mults(pb: Playbook, t: Team) -> Dictionary:
	if t == null:
		return {"nickel": 1.0, "dime": 1.0}
	var c: Dictionary = cfg(pb)
	var k: float = float(c.get("edge_per_10", 0.4)) / 10.0
	var cap: float = float(c.get("edge_cap", 12.0))
	var e1: float = clampf(nickel_edge(t), -cap, cap)
	var e2: float = clampf(dime_edge(pb, t), -cap, cap)
	var lean: float = t.dc_nickel_lean
	return {"nickel": exp(lean + k * e1), "dime": exp(lean + k * (e1 + float(c.get("dime_edge_share", 0.5)) * e2))}


# ------------------------------------------------------------------------------------------------ the nickel blitz

const _PASS_KEYS: Array = ["extra_pairs", "blitzer_mod"]          # keyed by the defender
const _PASS_VALS: Array = ["cover_map", "screen_second"]          # valued by the defender


## Is this base slot rushing in the call (an extra blitzer, or a lineman's pass-rush pair that is not a drop)?
static func rushes(call: Dictionary, slot: String) -> bool:
	if (call.get("extra_pairs", {}) as Dictionary).has(slot):
		return true
	for o in call.get("pass_pairs", {}):
		var pr: Dictionary = call["pass_pairs"][o]
		if String(pr.get("def", "")) == slot and float(pr.get("mod", 0.0)) >= 0.0:
			return true
	return false


## In the nickel or dime, a call that sends a linebacker the package replaced (the Sam for the nickel, the Will too for the dime) is
## usually run with a linebacker still on the field (the Mike, else the Will) as the blitzer and the defensive back in his place: the
## pass half of the call swaps the two slots. The defensive back keeps the blitz with nb_blitz_keep, more when he rushes better than
## the league's nickels (nb_blitz_rush_ref) and less when worse. Returns the call to use (the same one when nothing changes); out gets
## {replaced slot: the slot he traded with}.
static func nickel_blitz(pb: Playbook, call: Dictionary, package: String, t: Team, rng: RandomNumberGenerator, out: Dictionary = {}) -> Dictionary:
	if t == null or package == "base":
		return call
	var dmap: Dictionary = pb.packages.get(package, {}).get("map", {})
	var c: Dictionary = cfg(pb)
	var nc: Dictionary = call
	for gone in ["LB_R", "LB_L"]:
		if not dmap.has(gone) or not rushes(nc, gone):
			continue
		var partner: String = ""
		for s in ["LB_M", "LB_L"]:
			if s != gone and not dmap.has(s) and not rushes(nc, s):
				partner = s
				break
		if partner == "":
			continue
		var db: Player = t.players.get(String(dmap[gone]))
		if db == null or t.players.get(partner) == null:
			continue
		var keep: float = clampf(float(c.get("nb_blitz_keep", 0.25)) * exp((db.stat("pass_rush") - float(c.get("nb_blitz_rush_ref", 78.0))) / float(c.get("nb_blitz_rush_scale", 12.0))), 0.03, 0.9)
		if rng.randf() < keep:
			continue
		out[gone] = partner
		nc = swap_pass_slots(nc, gone, partner)
	return nc


## A copy of the call with two base slots trading their pass jobs (rush pairs, blitzes, coverage, screen pursuit); the run fits stay.
static func swap_pass_slots(call: Dictionary, a: String, b: String) -> Dictionary:
	var nc: Dictionary = call.duplicate()
	for key in _PASS_KEYS:
		if not nc.has(key):
			continue
		var d: Dictionary = {}
		var src: Dictionary = nc[key]
		for k in src:
			d[_sw(String(k), a, b)] = src[k]
		nc[key] = d
	for key2 in _PASS_VALS:
		if not nc.has(key2):
			continue
		var d2: Dictionary = {}
		var src2: Dictionary = nc[key2]
		for k2 in src2:
			d2[k2] = _sw(String(src2[k2]), a, b)
		nc[key2] = d2
	if nc.has("pass_pairs"):
		var pp: Dictionary = {}
		for o in nc["pass_pairs"]:
			var pr: Dictionary = (nc["pass_pairs"][o] as Dictionary).duplicate()
			pr["def"] = _sw(String(pr.get("def", "")), a, b)
			pp[o] = pr
		nc["pass_pairs"] = pp
	return nc


static func _sw(s: String, a: String, b: String) -> String:
	return b if s == a else (a if s == b else s)
