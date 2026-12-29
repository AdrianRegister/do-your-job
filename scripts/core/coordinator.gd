class_name Coordinator
extends RefCounted
## The OC and DC. They choose the calls; the human only executes.
##
## Each coordinator has two stats (see teams.json):
##  - play_calling: how well they pick a call that COUNTERS what the opponent is likely to run
##    (they see the opponent's situational tendencies, not the actual call).
##  - adaptability: chance to read the opposing look right before the snap and switch to the best
##    counter (the DC adjusts to the formation, the OC audibles against the defensive shell).
## A poor coordinator even walks into bad matchups. See Playbook.scheme_adv for the matchup table.

const MAX_READ_CHANCE: float = 0.22


static func distance_class(to_go: int) -> String:
	if to_go <= 3:
		return "short"
	if to_go <= 7:
		return "medium"
	return "long"


## Does this situation rule apply? sit = {down, to_go, ball_on, quarter, clock, diff} (diff = offense score minus defense).
static func rule_applies(when: Dictionary, sit: Dictionary) -> bool:
	if sit.is_empty():
		return false
	var down: int = int(sit.get("down", 1))
	var to_go: int = int(sit.get("to_go", 10))
	var ball: int = int(sit.get("ball_on", 25))
	var diff: int = int(sit.get("diff", 0))
	var q: int = int(sit.get("quarter", 1))
	var clk: int = int(sit.get("clock", 900))
	if when.has("down") and down != int(when["down"]):
		return false
	if when.has("min_down") and down < int(when["min_down"]):
		return false
	if when.has("max_down") and down > int(when["max_down"]):
		return false
	if when.has("min_to_go") and to_go < int(when["min_to_go"]):
		return false
	if when.has("max_to_go") and to_go > int(when["max_to_go"]):
		return false
	if when.has("min_ball") and ball < int(when["min_ball"]):
		return false
	if when.has("max_ball") and ball > int(when["max_ball"]):
		return false
	if when.has("q4") and (q >= 4) != bool(when["q4"]):
		return false
	if when.has("min_trailing") and -diff < int(when["min_trailing"]):
		return false
	if when.has("min_leading") and diff < int(when["min_leading"]):
		return false
	if when.has("two_min") and ((q == 2 or q >= 4) and clk <= 120) != bool(when["two_min"]):
		return false
	return true


## Product of every matching situation rule's multipliers for a set of tags. side: "off" (play tags), "form" (formation
## tags) or "def" (call tags).
static func sit_mult(pb: Playbook, sit: Dictionary, tags: Array, side: String) -> float:
	if sit.is_empty():
		return 1.0
	var m: float = 1.0
	for r in _applicable(pb, sit)["rules"]:
		var mults: Dictionary = r.get(side, {})
		for t in tags:
			if mults.has(String(t)):
				m *= float(mults[String(t)])
	return m


## The situation rules that apply to this snap, worked out once per snap (kept in the situation dictionary, which is a fresh
## dictionary every snap): {rules: the applicable rules in order, sig: which ones (the key of the tendency caches)}.
static func _applicable(pb: Playbook, sit: Dictionary) -> Dictionary:
	var ar: Variant = sit.get("_ar")
	if ar != null:
		return ar
	var rules: Array = []
	var sig: String = ""
	var i: int = 0
	for r in pb.situations.get("rules", []):
		if rule_applies(r.get("when", {}), sit):
			rules.append(r)
			sig += "%d," % i
		i += 1
	var out: Dictionary = {"rules": rules, "sig": sig}
	sit["_ar"] = out
	return out


static var _cache_lock: Mutex = Mutex.new()      # (games are simulated on several threads: the shared caches below are guarded)
static var _tend_cache: Dictionary = {}          # playbook id|side|distance class|rule signature -> {tend, ids, adv}
static var _scheme_cache: Dictionary = {}        # playbook id -> {o: offense ids, d: defense ids, m: matrix[o][d] of the scheme advantage}


## The scheme-advantage matrix of the playbook (offense play x defense call), built once.
static func _scheme_matrix(pb: Playbook) -> Dictionary:
	_cache_lock.lock()
	var key: int = pb.get_instance_id()
	var got: Variant = _scheme_cache.get(key)
	if got == null:
		var o_ids: Array = pb.offense.keys()
		var d_ids: Array = pb.defense.keys()
		var m: Array = []
		for o in o_ids:
			var row: Array = []
			for d in d_ids:
				row.append(pb.scheme_adv(String(o), String(d)))
			m.append(row)
		got = {"o": o_ids, "d": d_ids, "m": m}
		_scheme_cache[key] = got
	_cache_lock.unlock()
	return got


## The situational tendencies of one side (see tendencies) with what call_pair needs from them: the expected scheme advantage of
## every play / call of the OTHER side against them. Identical for identical situations (distance class and applicable rules), so
## it is computed once and reused.
static func _tendency_entry(pb: Playbook, to_go: int, sit: Dictionary, side: String) -> Dictionary:
	var calls: Dictionary = pb.offense if side == "off" else pb.defense
	var sig: String = "" if sit.is_empty() else String(_applicable(pb, sit)["sig"])
	var key: String = "%d|%s|%s|%s" % [pb.get_instance_id(), side, distance_class(to_go), sig]
	_cache_lock.lock()
	var got: Variant = _tend_cache.get(key)
	_cache_lock.unlock()
	if got != null:
		return got
	var tend: Dictionary = tendencies(calls, to_go, pb, sit, side)
	var sm: Dictionary = _scheme_matrix(pb)
	var adv: Array = []
	if side == "def":
		# per offense play: the expected advantage over the defense's calls (summed in the calls' order)
		for oi in (sm["o"] as Array).size():
			var e: float = 0.0
			var di: int = 0
			for d in tend:
				e += float(tend[d]) * float((sm["m"][oi] as Array)[di])
				di += 1
			adv.append(e)
	else:
		for di2 in (sm["d"] as Array).size():
			var e2: float = 0.0
			var oi2: int = 0
			for o in tend:
				e2 += float(tend[o]) * float((sm["m"][oi2] as Array)[di2])
				oi2 += 1
			adv.append(e2)
	var entry: Dictionary = {"tend": tend, "adv": adv}
	_cache_lock.lock()
	_tend_cache[key] = entry
	_cache_lock.unlock()
	return entry


## Situational tendency weights (normalised) for a set of calls. With a situation (down, distance, field, score,
## clock) the situation rules tilt the weights toward the tags they favour.
static func tendencies(calls: Dictionary, to_go: int, pb: Playbook = null, sit: Dictionary = {}, side: String = "off") -> Dictionary:
	var cls: String = distance_class(to_go)
	var out: Dictionary = {}
	var total: float = 0.0
	for id in calls:
		var w: float = float(calls[id].get("sit", {}).get(cls, 1.0))
		if pb != null and not sit.is_empty():
			w *= sit_mult(pb, sit, calls[id].get("tags", []), side)
		out[id] = w
		total += w
	for id in out:
		out[id] = float(out[id]) / total
	return out


## How much more (or less) often the OC calls a quarterback run (a play tagged qb_run) for this quarterback: rules.qb_run_calls,
## a curve over his mobility (a dual threat gets them often, a pocket passer almost never; the sneak keeps a floor). 1 for other plays.
static func qb_run_mult(pb: Playbook, play: Dictionary, qb: Player) -> float:
	var tags: Array = play.get("tags", [])
	var cfg: Dictionary = pb.rules.get("qb_run_calls", {})
	if not tags.has("qb_run") or cfg.is_empty() or qb == null:
		return 1.0
	var curve: Array = cfg["curve"]
	var mob: float = qb.stat("mobility")
	var m: float = float(curve[curve.size() - 1][1])
	if mob <= float(curve[0][0]):
		m = float(curve[0][1])
	else:
		for i in range(1, curve.size()):
			if mob <= float(curve[i][0]):
				var x0: float = float(curve[i - 1][0])
				var x1: float = float(curve[i][0])
				m = lerpf(float(curve[i - 1][1]), float(curve[i][1]), (mob - x0) / (x1 - x0))
				break
	var floors: Dictionary = cfg.get("floor", {})
	for t in tags:
		if floors.has(String(t)):
			m = maxf(m, float(floors[String(t)]))
	return m


## How strongly a coordinator leans toward counters: ~0.09 for an elite one, 0 at 55, negative below.
static func counter_strength(play_calling: float) -> float:
	return (play_calling - 55.0) / 45.0 * 0.07


static func read_chance(adaptability: float) -> float:
	return clampf((adaptability - 50.0) / 100.0, 0.0, MAX_READ_CHANCE)


static func _weighted_pick(ids: Array, weights: Array, rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for w in weights:
		total += float(w)
	var r: float = rng.randf() * total
	for i in ids.size():
		r -= float(weights[i])
		if r <= 0.0:
			return String(ids[i])
	return String(ids[ids.size() - 1])


## The OC picks a personnel grouping the play can be run from; heavier sets in short yardage, lighter
## sets in long yardage.
static func pick_personnel(pb: Playbook, play: Dictionary, to_go: int, rng: RandomNumberGenerator, sit: Dictionary = {}) -> String:
	var allowed: Array = []
	var weights: Array = []
	for p0 in play.get("personnel", ["11"]):
		if play.has("formations") and formation_table(pb, play, String(p0), {}).is_empty():
			continue   # no formation fits this grouping
		allowed.append(p0)
	if allowed.is_empty():
		allowed = play.get("personnel", ["11"])
	for p in allowed:
		var w: float = float(pb.personnel.get(p, {}).get("weight", 1.0))
		if not sit.is_empty():
			# situation: how much the formations of this grouping are favoured right now
			var base_t: Dictionary = formation_table(pb, play, String(p), {})
			var sit_t: Dictionary = formation_table(pb, play, String(p), sit)
			var sb: float = 0.0
			var ss: float = 0.0
			for fk in base_t:
				sb += float(base_t[fk])
				ss += float(sit_t.get(fk, 0.0))
			if sb > 0.0:
				w *= clampf(ss / sb, 0.25, 3.0)
		var heavy: bool = p != "11"
		if to_go <= 2 and heavy:
			w *= 2.5
		elif to_go >= 8 and heavy:
			w *= 0.3
		weights.append(w)
	return _weighted_pick(allowed, weights, rng)


## The OC picks an alignment the play can be run from with this personnel.
static func formation_table(pb: Playbook, play: Dictionary, personnel: String, sit: Dictionary) -> Dictionary:
	var allowed: Array = play.get("formations", [])
	var out: Dictionary = {}
	for fid in pb.formations:
		if String(fid).begins_with("_"):
			continue
		var f: Dictionary = pb.formations[fid]
		if not (f.get("types", []) as Array).has(String(play.get("type", "pass"))):
			continue
		if not (f.get("personnel", []) as Array).has(personnel):
			continue
		if not allowed.is_empty() and not allowed.has(String(fid)):
			continue
		out[String(fid)] = float(f.get("weight", 1.0)) * sit_mult(pb, sit, f.get("tags", []), "form")
	return out


static func pick_formation(pb: Playbook, play: Dictionary, personnel: String, sit: Dictionary, rng: RandomNumberGenerator) -> String:
	var tbl: Dictionary = formation_table(pb, play, personnel, sit)
	if tbl.is_empty():
		return "ace"
	return _weighted_pick(tbl.keys(), tbl.values(), rng)


## The DC reads the formation and answers with a package.
## His own lean and his roster scale the nickel and dime weights (PackageRules.package_mults).
static func pick_package(pb: Playbook, personnel: String, to_go: int, rng: RandomNumberGenerator, formation: String = "", def_team: Team = null) -> String:
	var tbl: Dictionary = (pb.personnel.get(personnel, {}).get("defense", {"base": 1.0}) as Dictionary).duplicate()
	var fd: Dictionary = pb.formations.get(formation, {}).get("defense", {})
	if not fd.is_empty():
		tbl = fd.duplicate()
	var pm: Dictionary = PackageRules.cfg(pb)
	if to_go >= 8:
		tbl["dime"] = float(tbl.get("dime", 0.0)) + (float(pm.get("long_dime", 0.2)) if personnel == "11" else 0.0)
	if to_go <= 2:
		tbl["base"] = float(tbl.get("base", 0.0)) * float(pm.get("short_base", 2.0))
	if def_team != null:
		var mults: Dictionary = PackageRules.package_mults(pb, def_team)
		for pk in ["nickel", "dime"]:
			if tbl.has(pk):
				tbl[pk] = float(tbl[pk]) * float(mults[pk])
	var ids: Array = tbl.keys()
	var ws: Array = []
	for k in ids:
		ws.append(float(tbl[k]))
	return _weighted_pick(ids, ws, rng)


## The OC may send a receiver in motion: more often on quick, hot and perimeter plays and from spread looks, never on a
## screen. The resolver checks the man can actually go (a wide receiver for a jet, the back for an orbit, ...).
static func pick_motion(pb: Playbook, play: Dictionary, formation: String, rng: RandomNumberGenerator) -> String:
	var mm: Dictionary = pb.motion_model
	if mm.is_empty() or pb.motions.is_empty():
		return ""
	var p: float = float(mm.get("base", 0.15))
	for t in play.get("tags", []):
		p *= float(mm.get("play_tags", {}).get(String(t), 1.0))
	for t2 in pb.formations.get(formation, {}).get("tags", []):
		p *= float(mm.get("form_tags", {}).get(String(t2), 1.0))
	if rng.randf() >= clampf(p, 0.0, 0.6):
		return ""
	var ids: Array = []
	var ws: Array = []
	for mid in pb.motions:
		if String(mid).begins_with("_"):
			continue
		ids.append(String(mid))
		ws.append(float(pb.motions[mid].get("weight", 1.0)))
	return _weighted_pick(ids, ws, rng) if not ids.is_empty() else ""


## The DC lines his front up: forced by the call (a bear call), else chosen from the package, the offense's
## formation and the situation (goal line and short yardage bring the heavy fronts).
static func pick_front(pb: Playbook, call: Dictionary, package: String, formation: String, sit: Dictionary, rng: RandomNumberGenerator) -> String:
	var forced: String = String(call.get("front", ""))
	if forced != "" and pb.fronts.has(forced):
		return forced
	var pref: Dictionary = pb.formations.get(formation, {}).get("front_pref", {})
	var ids: Array = []
	var ws: Array = []
	for fid in pb.fronts:
		if String(fid).begins_with("_"):
			continue
		var f: Dictionary = pb.fronts[fid]
		if bool(f.get("disabled", false)):
			continue   # switched off in the data (the 3-4 look, for now)
		if not (f.get("packages", ["base"]) as Array).has(package):
			continue
		var w: float = float(f.get("weight", 1.0)) * float(pref.get(String(fid), 1.0))
		if not sit.is_empty():
			w *= sit_mult(pb, sit, f.get("tags", []), "def")
		ids.append(String(fid))
		ws.append(w)
	if ids.is_empty():
		return "over"
	return _weighted_pick(ids, ws, rng)


## How strongly a coordinator's read / audible favours the very best answer (1.0 = a play a point worse is 37% as likely).
const COUNTER_SHARPNESS: float = 1.1
const W_ROUTE := {"route_man": 0.4, "route_zone": 0.3, "hands": 0.15, "speed": 0.15}
const W_COVER_DEF := {"man_coverage": 0.35, "zone_coverage": 0.35, "speed": 0.2, "awareness": 0.1}


## Coordinators scheme up favourable matchups from time to time. The OC works his best receiver onto
## the weakest cover man (a tight end on a linebacker, a wide receiver on a safety); the DC puts his
## best cover man on the other team's best receiver. Returns {} or {"call": modified call, "info": {...}}.
static func scheme_mismatch(pb: Playbook, off_team: Team, def_team: Team, play: Dictionary, call: Dictionary,
		personnel: String, package: String, rng: RandomNumberGenerator) -> Dictionary:
	if String(play.get("type", "")) != "pass" or bool(play.get("screen", false)):
		return {}
	var omap: Dictionary = pb.personnel.get(personnel, {}).get("map", {})
	var dmap: Dictionary = pb.packages.get(package, {}).get("map", {})
	var cm: Dictionary = (call.get("cover_map", {}) as Dictionary).duplicate()
	var recv: Array = []
	for r in play.get("reads", []):
		var b: String = String(r["slot"])
		if cm.has(b) and String(omap.get(b, b)) != "FB":
			recv.append(b)
	if recv.size() < 2:
		return {}
	var p_oc: float = clampf(0.06 + (off_team.oc_adapt - 55.0) / 100.0 * 0.45, 0.03, 0.28)
	var p_dc: float = clampf(0.04 + (def_team.dc_adapt - 55.0) / 100.0 * 0.40, 0.02, 0.22)
	var by: String = ""
	if rng.randf() < p_oc:
		by = "OC"
	elif rng.randf() < p_dc:
		by = "DC"
	if by == "":
		return {}
	var best_r: String = ""
	var best_rv: float = -1.0
	for b in recv:
		var pl: Player = off_team.player_at(String(omap.get(b, b)))
		var v: float = pl.weighted(W_ROUTE)
		if v > best_rv:
			best_rv = v
			best_r = String(b)
	var target_def: String = ""
	var tv: float = 1e9 if by == "OC" else -1.0
	for b in cm:
		var d: String = String(cm[b])
		var dp: Player = def_team.player_at(String(dmap.get(d, d)))
		var dv: float = dp.weighted(W_COVER_DEF)
		if (by == "OC" and dv < tv) or (by == "DC" and dv > tv):
			tv = dv
			target_def = d
	if target_def == "" or String(cm[best_r]) == target_def:
		return {}
	# swap: the target defender takes the receiver; whoever he was covering gets the old defender
	var other_r: String = ""
	for b in cm:
		if String(cm[b]) == target_def:
			other_r = String(b)
	var old_def: String = String(cm[best_r])
	cm[best_r] = target_def
	if other_r != "":
		cm[other_r] = old_def
	var new_call: Dictionary = call.duplicate()
	new_call["cover_map"] = cm
	var rp: Player = off_team.player_at(String(omap.get(best_r, best_r)))
	var dpl: Player = def_team.player_at(String(dmap.get(target_def, target_def)))
	var who: String = off_team.oc_name if by == "OC" else def_team.dc_name
	return {"call": new_call, "info": {"by": by, "recv": String(omap.get(best_r, best_r)),
			"def": String(dmap.get(target_def, target_def)),
			"text": "%s schemed a mismatch: %s on %s." % [who, rp.full_name, dpl.full_name]}}


## Returns {"play": dict, "call": dict, "scheme_adv": float, "dc_read": bool, "audible": bool, "personnel": String, "package": String}
static func call_pair(pb: Playbook, off_team: Team, def_team: Team, to_go: int, rng: RandomNumberGenerator, sit: Dictionary = {}) -> Dictionary:
	var off_e: Dictionary = _tendency_entry(pb, to_go, sit, "off")
	var def_e: Dictionary = _tendency_entry(pb, to_go, sit, "def")
	var off_tend: Dictionary = off_e["tend"]
	var def_tend: Dictionary = def_e["tend"]

	# 1) OC picks, leaning toward plays that beat the DC's likely calls
	var k_o: float = counter_strength(off_team.oc_calling)
	var o_ids: Array = pb.offense.keys()
	var o_w: Array = []
	var oi: int = 0
	var qb: Player = off_team.player_at("QB")
	for o in o_ids:
		o_w.append(float(off_tend[o]) * exp(k_o * float((def_e["adv"] as Array)[oi])) * qb_run_mult(pb, pb.offense[o], qb))
		oi += 1
	var o_id: String = _weighted_pick(o_ids, o_w, rng)

	# 2) DC picks, leaning toward calls that stop the OC's likely plays
	var k_d: float = counter_strength(def_team.dc_calling)
	var d_ids: Array = pb.defense.keys()
	var d_w: Array = []
	# the DC sees the alignment the OC is about to use and leans toward the calls that suit it
	var look_pers: String = pick_personnel(pb, pb.offense[o_id], to_go, rng, sit)
	var look_form: String = pick_formation(pb, pb.offense[o_id], look_pers, sit, rng)
	var pref: Dictionary = pb.formations.get(look_form, {}).get("def_pref", {})
	var di: int = 0
	for d in d_ids:
		d_w.append(float(def_tend[d]) * exp(-k_d * float((off_e["adv"] as Array)[di])) * float(pref.get(String(d), 1.0)))
		di += 1
	var d_id: String = _weighted_pick(d_ids, d_w, rng)

	# 3) The DC reads the formation and may switch to the best counter to the ACTUAL play
	var dc_read: bool = false
	if rng.randf() < read_chance(def_team.dc_adapt):
		var cur_adv: float = pb.scheme_adv(o_id, d_id)
		var min_adv: float = cur_adv
		for d in d_ids:
			min_adv = minf(min_adv, pb.scheme_adv(o_id, String(d)))
		# the counters are weighted toward the best ones (not always the single best: several calls can answer a play)
		var cand_d: Array = []
		var cand_dw: Array = []
		for d in d_ids:
			var a: float = pb.scheme_adv(o_id, String(d))
			if a < cur_adv - 0.5:
				cand_d.append(String(d))
				cand_dw.append(exp(-COUNTER_SHARPNESS * (a - min_adv)))
		var best_d: String = d_id if cand_d.is_empty() else _weighted_pick(cand_d, cand_dw, rng)
		if best_d != d_id:
			d_id = best_d
			dc_read = true

	# 4) The OC sees the final defensive shell and may audible to the best play against it
	var audible: bool = false
	if rng.randf() < read_chance(off_team.oc_adapt):
		var cur_o_adv: float = pb.scheme_adv(o_id, d_id)
		var max_o_adv: float = cur_o_adv
		for o in o_ids:
			max_o_adv = maxf(max_o_adv, pb.scheme_adv(String(o), d_id))
		var cand_o: Array = []
		var cand_ow: Array = []
		for o in o_ids:
			var a2: float = pb.scheme_adv(String(o), d_id)
			if a2 > cur_o_adv + 0.5:
				cand_o.append(String(o))
				cand_ow.append(exp(COUNTER_SHARPNESS * (a2 - max_o_adv)) * sit_mult(pb, sit, pb.offense[String(o)].get("tags", []), "off")
						* qb_run_mult(pb, pb.offense[String(o)], qb))   # he still respects down and distance, and his quarterback's legs
		var best_o: String = o_id if cand_o.is_empty() else _weighted_pick(cand_o, cand_ow, rng)
		if best_o != o_id:
			o_id = best_o
			audible = true

	var personnel: String = look_pers
	var formation: String = look_form
	if audible:
		personnel = pick_personnel(pb, pb.offense[o_id], to_go, rng, sit)
		formation = pick_formation(pb, pb.offense[o_id], personnel, sit, rng)
	var package: String = pick_package(pb, personnel, to_go, rng, formation, def_team)
	var call: Dictionary = pb.defense[d_id]
	var mm: Dictionary = scheme_mismatch(pb, off_team, def_team, pb.offense[o_id], call, personnel, package, rng)
	var info: Dictionary = {}
	if not mm.is_empty():
		call = mm["call"]
		info = mm["info"]
	var front: String = pick_front(pb, call, package, formation, sit, rng)
	# a shift: the offense lines up one way, then shifts to another look of the same personnel. The DC picked his package
	# and front for the first look; he re-checks with a chance from his adaptability, else he is caught in the wrong package.
	var shifted_from: String = ""
	var shift_caught: bool = false
	var sh: Dictionary = pb.shifts
	if not sh.is_empty() and rng.randf() < float(sh.get("base", 0.07)) + maxf(off_team.oc_adapt - 55.0, 0.0) * float(sh.get("per_oc_adapt", 0.0016)):
		var tbl: Dictionary = formation_table(pb, pb.offense[o_id], personnel, sit)
		tbl.erase(formation)
		if not tbl.is_empty():
			shifted_from = formation
			formation = _weighted_pick(tbl.keys(), tbl.values(), rng)
			var wanted: String = pick_package(pb, personnel, to_go, rng, formation, def_team)
			if rng.randf() < clampf(read_chance(def_team.dc_adapt) * float(sh.get("dc_recheck_scale", 1.0)) * 2.0, 0.0, 0.9) or wanted == package:
				package = wanted
				front = pick_front(pb, call, package, formation, sit, rng)
			else:
				shift_caught = true   # he stays in the package he picked for the first look
	call = PackageRules.nickel_blitz(pb, call, package, def_team, rng)      # in the nickel and dime the Mike usually takes the Sam's blitz
	return {
		"play": pb.offense[o_id], "call": call,
		"scheme_adv": pb.scheme_adv(o_id, d_id), "dc_read": dc_read, "audible": audible,
		"personnel": personnel, "package": package, "formation": formation, "front": front, "mismatch": info,
		"motion": pick_motion(pb, pb.offense[o_id], formation, rng), "shifted_from": shifted_from, "shift_caught": shift_caught,
	}
