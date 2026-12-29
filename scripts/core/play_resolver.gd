class_name PlayResolver
extends RefCounted
## Turns (offense call, defense call, two rosters) into matchups, then into a result.
## build_context() is deterministic (safe to preview); resolve() rolls the dice.
##
## To add a new play concept: add JSON. To add a new position's involvement:
## create the matchups for it in _build_* (they carry slot ids) - roles pick them up.

const OL_SLOTS: Array = ["LT", "LG", "C", "RG", "RT"]
const HOLD_CHANCE: float = 0.04

var playbook: Playbook
var rng: RandomNumberGenerator


var _broken_excl: Dictionary = {}      # defenders who just missed a tackle this play: they are out of the play for the next tackler


func _init(pb: Playbook, r: RandomNumberGenerator) -> void:
	playbook = pb
	rng = r


# ---------------------------------------------------------------- building

func build_context(off_team: Team, def_team: Team, off_call: Dictionary, def_call: Dictionary, momentum: float = 0.0,
		personnel: String = "11", package: String = "base", def_momentum: float = 0.0, formation: String = "", front: String = "",
		motion: String = "", shifted_from: String = "", shift_caught: bool = false) -> PlayContext:
	var ctx := PlayContext.new()
	ctx.personnel = personnel
	ctx.package = package
	ctx.formation = formation if formation != "" else "ace"
	var pdata: Dictionary = playbook.personnel.get(personnel, {})
	var kdata: Dictionary = playbook.packages.get(package, {})
	ctx.off_map = (pdata.get("map", {}) as Dictionary).duplicate()
	ctx.def_map = (kdata.get("map", {}) as Dictionary).duplicate()
	for k in pdata.get("align", {}):
		ctx.off_align[String(k)] = Vector2(float(pdata["align"][k][0]), float(pdata["align"][k][1]))
	for k in kdata.get("align", {}):
		ctx.def_align[String(k)] = Vector2(float(kdata["align"][k][0]), float(kdata["align"][k][1]))
	ctx.off_team = off_team
	ctx.def_team = def_team
	ctx.off_call = off_call
	ctx.def_call = def_call
	_apply_front(ctx, front)
	_apply_formation(ctx)
	ctx.shifted_from = shifted_from
	ctx.shift_caught = shift_caught and shifted_from != ""
	_apply_motion(ctx, motion)
	ctx.scheme_adv = playbook.scheme_adv(String(off_call["id"]), String(def_call["id"])) + playbook.front_adv(String(off_call["id"]), ctx.front)
	ctx.scheme_adv += float(ctx.motion.get("tell_adv", 0.0))
	if ctx.shift_caught:
		ctx.scheme_adv += float(playbook.shifts.get("shift_adv", 0.8))   # the DC is in the wrong package for the new look
	ctx.oc_adj = off_team.coord_adj("offense")
	ctx.dc_adj = def_team.coord_adj("defense")
	ctx.momentum_adj = momentum
	ctx.def_momentum_adj = def_momentum
	_setup_zones(ctx)
	if String(ctx.off_call["type"]) == "run":
		_apply_option(ctx)
		_build_run(ctx)
		_add_free_dl(ctx, true)
	else:
		_build_pass(ctx)
		_add_free_dl(ctx, false)
	_apply_motion_fx(ctx)
	_limit_cross_field(ctx)
	return ctx


## A defender never starts a coverage or help assignment more than about 17 yards across the field from his receiver: he
## lines up shaded toward him (the same as a safety who rotates to the strong side).
func _limit_cross_field(ctx: PlayContext) -> void:
	for m in ctx.matchups:
		if not (m.role == "route" or m.role == "route_rep" or m.role == "help"):
			continue
		var dreal: String = String(m.def_slot)
		if dreal.begins_with("DE") or dreal.begins_with("DT"):
			continue
		var obase: String = ctx.base_o(String(m.off_slot))
		var rspot: Vector2 = ctx.off_align.get(String(m.off_slot), _BASE_SPOT.get(obase, Vector2(-0.8, 0.0)))
		var cur: Vector2 = ctx.def_align.get(dreal, _BASE_DEF_SPOT.get(ctx.base_d(dreal), Vector2(5.0, 0.0)))
		if absf(rspot.y - cur.y) > 17.0:
			ctx.def_align[dreal] = Vector2(cur.x, rspot.y + signf(cur.y - rspot.y) * 17.0)


## A zone read: the quarterback keeps it or hands off. The choice is made when the snap is built (the read man crashes
## or stays home), so the carrier is part of the play everyone sees. The keep swaps the play's carry spec for a copy.
func _apply_option(ctx: PlayContext) -> void:
	var opt: Dictionary = ctx.off_call.get("option", {})
	ctx.option_keep = false
	if opt.is_empty():
		return
	var qb: Player = ctx.off_team.player_at("QB")
	var p: float = clampf(float(opt.get("p_base", 0.3)) + (qb.stat("mobility") - 60.0) * float(opt.get("p_mobility", 0.007)), 0.08, 0.6)
	var read: Player = ctx.def_team.player_at(ctx.real_d(String(opt.get("read", "DE_R"))))
	p += (read.stat("run_defense") - 60.0) * 0.003   # a disciplined end makes him hand it off less, a crashing one gives it away
	if rng.randf() < clampf(p, 0.08, 0.6):
		var np: Dictionary = ctx.off_call.duplicate()
		np["carry"] = opt["keep"]
		ctx.off_call = np
		ctx.option_keep = true


## Lines the defensive front up: the front's alignments (defenders the package replaced keep their package spot), its
## run fits (who takes which blocker) and its run effect are merged into a private copy of the call.
func _apply_front(ctx: PlayContext, front: String) -> void:
	var fid: String = front if front != "" else String(ctx.def_call.get("front", "over"))
	if not playbook.fronts.has(fid):
		fid = "over"
	ctx.front = fid
	var fd: Dictionary = playbook.fronts[fid]
	var dc: Dictionary = ctx.def_call.duplicate()
	var rf: Dictionary = (dc.get("run_front", {}) as Dictionary).duplicate()
	var over: Dictionary = fd.get("run_front", {})
	for k in over:
		rf[k] = over[k]
	dc["run_front"] = rf
	dc["run_mod"] = float(dc.get("run_mod", 0.0)) + float(fd.get("run_mod", 0.0))
	ctx.def_call = dc
	var al: Dictionary = fd.get("align", {})
	for b in al:
		if ctx.def_map.has(String(b)):
			continue
		ctx.def_align[ctx.real_d(String(b))] = Vector2(float(al[b][0]), float(al[b][1]))
	# a disguised call lines up as another call would (creeper: crowded at the line; rotation: two-high)
	var cal: Dictionary = ctx.def_call.get("align", {})
	for b2 in cal:
		if ctx.def_map.has(String(b2)):
			continue
		ctx.def_align[ctx.real_d(String(b2))] = Vector2(float(cal[b2][0]), float(cal[b2][1]))


## Pre-snap motion: a receiver moves before the snap. In man coverage the man covering him follows (the offense learns
## it is man), in zone nobody does and a safety rotates (it learns it is zone). The man's reps and the box change with it.
func _apply_motion(ctx: PlayContext, motion_id: String) -> void:
	ctx.motion = {}
	if motion_id == "" or not playbook.motions.has(motion_id):
		return
	var md: Dictionary = playbook.motions[motion_id]
	var base_slot: String = String(md["slot"])
	var real: String = ctx.real_o(base_slot)
	var play: Dictionary = ctx.off_call
	if real == "FB" or real == "QB" or bool(play.get("screen", false)):
		return
	var carry_slot: String = String(play.get("carry", {}).get("slot", "RB" if String(play.get("type", "pass")) == "run" else ""))
	if carry_slot == base_slot or ctx.option_keep:
		return   # the ball carrier's own movement is part of the play
	var from: Vector2 = ctx.off_align.get(real, _BASE_SPOT.get(base_slot, Vector2(-0.8, 0.0)))
	var ok: bool = false
	match String(md.get("needs", "detached")):
		"detached":
			ok = absf(from.y) >= 8.0
		"backfield":
			ok = from.x <= -2.0 and absf(from.y) < 6.0
		"tight":
			ok = from.x >= -1.5 and absf(from.y) < 8.0
	if not ok:
		return
	var sgn: float = 1.0 if from.y >= 0.0 else -1.0
	var ay: float = float(md["to"][1])
	var ty: float = sgn * ay
	if bool(md.get("cross", false)):
		ty = -sgn * ay
	elif String(md.get("side", "")) == "heavy":
		var lean: float = 0.0
		for r in ctx.off_align:
			var sp: Vector2 = ctx.off_align[r]
			if absf(sp.y) >= 8.0 and r != real and not ["LT", "LG", "C", "RG", "RT"].has(String(r)):
				lean += signf(sp.y)
		ty = (1.0 if lean >= 0.0 else -1.0) * ay
	var to: Vector2 = Vector2(float(md["to"][0]), ty)
	if from.distance_to(to) < 4.0:
		return
	var man: bool = String(ctx.def_call.get("coverage", "zone")) == "man"
	var mo: Dictionary = {"id": motion_id, "label": String(md.get("label", motion_id)), "slot": real, "base": base_slot,
			"from": from, "to": to, "tell": "man" if man else "zone"}
	var mm: Dictionary = playbook.motion_model
	mo["tell_adv"] = float(mm.get("tell_adv", 0.3))
	ctx.off_align[real] = to
	var cmap: Dictionary = ctx.def_call.get("cover_map", {})
	var dbase: String = String(cmap.get(base_slot, ""))
	var in_box: bool = false
	if String(play.get("type", "pass")) == "run":
		for k in ["run_front", "second"]:
			if (ctx.def_call.get(k, {}) as Dictionary).values().has(dbase):
				in_box = true
		if dbase == String(ctx.def_call.get("run_free", "")) or dbase == String(ctx.def_call.get("run_support", "")):
			in_box = true
	if man and dbase != "" and not in_box and not dbase.begins_with("DE") and not dbase.begins_with("DT"):
		var rd: String = ctx.real_d(dbase)
		var cur: Vector2 = ctx.def_align.get(rd, _BASE_DEF_SPOT.get(dbase, Vector2(5.0, 0.0)))
		var np: Vector2 = _cover_spot(rd, to, true)
		ctx.def_align[rd] = np
		mo["follow"] = {"def": rd, "from": cur, "to": np, "base": dbase}
	elif not man and absf(to.y - from.y) >= 6.0:
		# zone: nobody follows; a safety slides toward the motion
		var rs: String = ctx.real_d("S_S")
		var cs: Vector2 = ctx.def_align.get(rs, _BASE_DEF_SPOT["S_S"])
		var ns: Vector2 = Vector2(cs.x, clampf(cs.y + signf(to.y - from.y) * 3.0, -16.0, 16.0))
		ctx.def_align[rs] = ns
		mo["rotate"] = {"def": rs, "from": cs, "to": ns}
	if not man and dbase != "" and not in_box and not dbase.begins_with("D"):
		# zone: the man who has him in his area slides out with him part of the way (the zone widens), he does not stay put
		var rz: String = ctx.real_d(dbase)
		var cz: Vector2 = ctx.def_align.get(rz, _BASE_DEF_SPOT.get(dbase, Vector2(5.0, 0.0)))
		if absf(to.y - cz.y) >= 5.0 and not dbase.begins_with("DE") and not dbase.begins_with("DT"):
			var nz: Vector2 = Vector2(cz.x, cz.y + 0.5 * (to.y - cz.y))
			ctx.def_align[rz] = nz
			mo["slide"] = {"def": rz, "from": cz, "to": nz}
	ctx.motion = mo


## Where a defender lines up on a receiver he covers (depth by man / zone and by how wide the receiver is).
func _cover_spot(real_d: String, spot: Vector2, man: bool) -> Vector2:
	var sgn: float = 1.0 if spot.y >= 0.0 else -1.0
	var wide: bool = absf(spot.y) >= 18.0
	var depth: float = (5.0 if man else 6.8) if wide else (4.6 if man else 5.4)
	if real_d.begins_with("S_"):
		depth = maxf(depth, 7.0 if man else 9.0)
	var inside: float = 0.0 if (wide or absf(spot.y) < 8.0) else 1.3
	return Vector2(depth, spot.y - sgn * inside)


## What motion does to the snap: a free release against man, a light box when a box defender follows him out.
func _apply_motion_fx(ctx: PlayContext) -> void:
	if ctx.motion.is_empty():
		return
	var mm: Dictionary = playbook.motion_model
	var bonus: float = float(mm.get("route_man", 1.2)) if String(ctx.motion["tell"]) == "man" else float(mm.get("route_zone", 0.3))
	for m in ctx.matchups:
		if (m.role == "route" or m.role == "route_rep") and m.off_slot == String(ctx.motion["slot"]):
			m.off_bonus += bonus
	if String(ctx.off_call.get("type", "pass")) == "run" and ctx.motion.has("follow"):
		var fb: String = String(ctx.motion["follow"].get("base", ""))
		if fb.begins_with("LB"):
			ctx.fx["run"] = float(ctx.fx.get("run", 0.0)) + float(mm.get("run_light_box", 0.3))


## Lines the offense up in the chosen formation (spots are keyed by base slot; whoever the personnel put in that slot
## stands there), sets the quarterback depth effects, and lets the defenders line up on the receivers they cover.
func _apply_formation(ctx: PlayContext) -> void:
	var fdata: Dictionary = playbook.formations.get(ctx.formation, {})
	ctx.qb_class = String(fdata.get("qb", "gun"))
	var al: Dictionary = (fdata.get("align", {}) as Dictionary).duplicate()
	var alp: Dictionary = (fdata.get("align_p", {}) as Dictionary).get(ctx.personnel, {})
	for k in alp:
		al[k] = alp[k]
	for base in al:
		ctx.off_align[ctx.real_o(String(base))] = Vector2(float(al[base][0]), float(al[base][1]))
	var qd: Dictionary = playbook.qb_depth.get(ctx.qb_class, {})
	var fxd: Dictionary = fdata.get("fx", {})
	for k in ["run", "pass_pro", "route", "sack", "pa_route"]:
		ctx.fx[k] = float(qd.get(k, 0.0)) + float(fxd.get(k, 0.0))
	var man: bool = String(ctx.def_call.get("coverage", "zone")) == "man"
	var cmap: Dictionary = ctx.def_call.get("cover_map", {})
	# on a run the defenders with a run fit (blocked by a lineman / tight end, or in the alley) stay in the box
	var box: Array = []
	if String(ctx.off_call.get("type", "pass")) == "run":
		for k in ["run_front", "second", "screen_second"]:
			for v in (ctx.def_call.get(k, {}) as Dictionary).values():
				box.append(String(v))
		box.append(String(ctx.def_call.get("run_free", "")))
		box.append(String(ctx.def_call.get("run_support", "")))
	# a defender never covers a man from across the field: whoever the call (or a scheme swap) put on a receiver
	# lines up on him, in every formation (a corner on the back, a linebacker on a slot receiver)
	for base_o in cmap:
		var base_d: String = String(cmap[base_o])
		if box.has(base_d):
			continue
		var real_d0: String = ctx.real_d(base_d)
		if real_d0.begins_with("DE") or real_d0.begins_with("DT"):
			continue
		if not man and ctx.def_call.has("zones") and base_d.begins_with("S_"):
			continue          # a zone safety plays his own deep area: he keeps his side instead of lining up on a receiver
		var real_o0: String = ctx.real_o(String(base_o))
		var spot0: Vector2 = ctx.off_align.get(real_o0, _BASE_SPOT.get(String(base_o), Vector2(-0.8, 0.0)))
		if _zone_across(ctx, base_d, spot0):
			continue
		var cur: Vector2 = ctx.def_align.get(real_d0, _BASE_DEF_SPOT.get(base_d, Vector2(5.0, 0.0)))
		# (also in depth: a safety on a man in the backfield lines up on him, not thirteen yards back)
		if absf(cur.y - spot0.y) <= 9.0 and not (man and cur.distance_to(Vector2(maxf(spot0.x, 0.0), spot0.y)) > 10.0):
			continue
		var sgn0: float = 1.0 if spot0.y >= 0.0 else -1.0
		var wide0: bool = absf(spot0.y) >= 18.0
		var depth0: float = (5.0 if man else 6.8) if wide0 else (4.6 if man else 5.4)
		if real_d0.begins_with("S_"):
			depth0 = maxf(depth0, 7.0 if man else 9.0)
		var inside0: float = 0.0 if (wide0 or absf(spot0.y) < 8.0) else 1.3
		ctx.def_align[real_d0] = Vector2(depth0, spot0.y - sgn0 * inside0)
	if ctx.formation == "ace":
		return
	# defenders line up on the receivers they cover (the legacy ace look keeps the original spots)
	for base_o in cmap:
		var real_o: String = ctx.real_o(String(base_o))
		var spot: Vector2 = ctx.off_align.get(real_o, Vector2(-0.8, 0.0))
		if not ctx.off_align.has(real_o):
			spot = _BASE_SPOT.get(String(base_o), Vector2(-0.8, 0.0))
		if absf(spot.y) < 8.0:
			continue   # a tight end on the line or a back in the backfield: the defender keeps his base spot
		if box.has(String(cmap[base_o])):
			continue
		var real_d: String = ctx.real_d(String(cmap[base_o]))
		if real_d.begins_with("DE") or real_d.begins_with("DT"):
			continue
		if not man and ctx.def_call.has("zones") and String(cmap[base_o]).begins_with("S_"):
			continue
		if _zone_across(ctx, String(cmap[base_o]), spot):
			continue
		var wide: bool = absf(spot.y) >= 18.0
		var sgn: float = 1.0 if spot.y >= 0.0 else -1.0
		var depth: float = (5.0 if man else 6.8) if wide else (4.6 if man else 5.6)
		if real_d.begins_with("S_"):
			depth = maxf(depth, 7.0 if man else 9.0)   # a safety rotating out still plays off the receiver
		var inside: float = 0.0 if wide else 1.3
		ctx.def_align[real_d] = Vector2(depth, spot.y - sgn * inside)
	# the free safety shades to the side with more receivers
	var lean: float = 0.0
	for r in ctx.off_align:
		var sp: Vector2 = ctx.off_align[r]
		if absf(sp.y) >= 8.0 and not ["LT", "LG", "C", "RG", "RT"].has(String(r)):
			lean += signf(sp.y)
	if absf(lean) >= 1.0 and not cmap.values().has("S_F"):
		ctx.def_align[ctx.real_d("S_F")] = Vector2(13.0, 3.5 * signf(lean))


## A zone call: is this (non-rushing) defender's own zone landmark more than 12 yards across the field from the receiver the
## call's cover map puts him on? Then he does not line up on that man (the zones pass him to someone else): he keeps his own
## spot on his zone's side, instead of starting over a receiver on the far side and running across the field to his landmark.
func _zone_across(ctx: PlayContext, base_d: String, spot: Vector2) -> bool:
	if String(ctx.def_call.get("coverage", "")) != "zone" or not ctx.def_call.has("zones") or not bool(playbook.zone_model.get("zones_on", true)):
		return false
	var shell: Dictionary = playbook.zone_shells.get(String(ctx.def_call["zones"]), {})
	if not shell.has(base_d) or _rusher_bases(ctx.def_call).has(base_d):
		return false
	return absf(spot.y - float(shell[base_d][1])) > 12.0


const _BASE_DEF_SPOT := {"DE_L": Vector2(1.5, -5.5), "DT_L": Vector2(1.2, -1.8), "DT_R": Vector2(1.2, 1.8), "DE_R": Vector2(1.5, 5.5),
		"LB_L": Vector2(4.5, -6.0), "LB_M": Vector2(4.5, 0.0), "LB_R": Vector2(4.5, 6.0), "CB_L": Vector2(6.5, -21.5), "CB_R": Vector2(6.5, 21.5),
		"S_F": Vector2(13.0, 0.0), "S_S": Vector2(8.0, 12.0)}


## Can this back / tight end get to a blitzer who comes in at lateral spot `blitz_y` (a blocker only slides about 9 yards)?
func _near_blitz(ctx: PlayContext, blocker: String, blitz_y: float) -> bool:
	var real: String = ctx.real_o(blocker)
	var y: float = float((ctx.off_align.get(real, _BASE_SPOT.get(blocker, Vector2.ZERO)) as Vector2).y)
	return absf(y - blitz_y) <= 9.5


const _BASE_SPOT := {"WR1": Vector2(-0.5, -21.0), "WR2": Vector2(-0.5, 21.0), "WR3": Vector2(-0.8, 12.0), "TE": Vector2(0.0, 6.75), "RB": Vector2(-7.0, 0.0)}


## A defensive back has no block_shed or strength (they would read as a constant 50): when he is put in a contest that weights
## them (a block to shed, a blitz), each is moved onto the stats he does have (rules.db_remap). A back with a pass_rush rating of
## his own (the career corners and safeties) rushes with it; one without (the Quick Game teams, an old save) uses the remap.
func _db_weights(w: Dictionary, p: Player = null) -> Dictionary:
	var remap: Dictionary = playbook.rules.get("db_remap", {})
	var out: Dictionary = {}
	for k in w:
		if remap.has(k) and not (p != null and p.stats.has(k)):
			var parts: Dictionary = remap[k]
			for t in parts:
				out[t] = float(out.get(t, 0.0)) + float(w[k]) * float(parts[t])
		else:
			out[k] = float(out.get(k, 0.0)) + float(w[k])
	return out


func _make(ctx: PlayContext, kind: String, off_slot: String, def_slot: String, role: String,
		text: String = "", off_bonus: float = 0.0, def_bonus: float = 0.0) -> Matchup:
	off_slot = ctx.real_o(off_slot)
	def_slot = ctx.real_d(def_slot)
	var kd: Dictionary = playbook.matchup_kinds[kind]
	var m := Matchup.new()
	m.kind = kind
	m.label = String(kd.get("label", kind))
	m.role = role
	m.off_slot = off_slot
	m.def_slot = def_slot
	m.off_player = ctx.off_team.player_at(off_slot)
	m.def_player = ctx.def_team.player_at(def_slot)
	m.off_weights = kd["off"]
	m.def_weights = _db_weights(kd["def"], m.def_player) if (def_slot.begins_with("S_") or def_slot.begins_with("CB")) else kd["def"]
	m.edge = float(kd.get("edge", 0.0))
	m.max_p = float(kd.get("max_p", Matchup.MAX_P))
	m.dom_share = float(kd.get("dominant_share", 0.35))
	m.def_dom_share = float(kd.get("def_dominant_share", m.dom_share))
	# play-specific bonus + the scheme matchup of the two calls + each coordinator's game plan
	m.off_bonus = off_bonus + ctx.scheme_adv + ctx.oc_adj + ctx.momentum_adj
	m.def_bonus = def_bonus + ctx.dc_adj + ctx.def_momentum_adj
	m.text = text
	if m.off_player == null or m.def_player == null:
		push_error("Missing player for matchup %s: %s vs %s" % [kind, off_slot, def_slot])
		return null
	return m


func _add(ctx: PlayContext, m: Matchup) -> void:
	if m != null:
		ctx.matchups.append(m)


func _pair_def(defc: Dictionary, slot: String, target: String, is_pass: bool) -> String:
	if target == "second":
		return String(defc.get("second", {}).get(slot, ""))
	if target == "screen":
		return String(defc.get("screen_second", {}).get(slot, ""))
	if is_pass:
		var pr: Dictionary = defc.get("pass_pairs", {}).get(slot, {})
		return String(pr.get("def", ""))
	return String(defc.get("run_front", {}).get(slot, ""))


func _build_run(ctx: PlayContext) -> void:
	var play: Dictionary = ctx.off_call
	var defc: Dictionary = ctx.def_call
	var blocking: Dictionary = play["blocking"]
	for slot in blocking:
		var b: Dictionary = blocking[slot]
		var target: String = String(b.get("target", "front"))
		if String(slot) == "TE" and ctx.is_detached(ctx.real_o("TE")):
			# a tight end split out wide cannot block the front: he blocks the man over him like a receiver
			if defc.get("cover_map", {}).has("TE"):
				_add(ctx, _make(ctx, "te2_block", "TE", _run_block_def(ctx, "TE", String(defc["cover_map"]["TE"])), "wr_block", "Block the defender over you downfield."))
			continue
		var def_slot: String = _pair_def(defc, String(slot), target, false)
		if b.has("def"):
			def_slot = String(b["def"])   # a specific man (the tackle he traps, the end he kicks out)
		if def_slot == "":
			continue
		var m: Matchup = _make(ctx, String(b["kind"]), String(slot), def_slot, "block",
				String(b["text"]), float(b.get("bonus", 0.0)))
		if m != null:
			m.weight = 0.8 if String(slot) == "TE" else 1.0
			if bool(b.get("pull", false)):
				m.meta = {"pull": true}
		_add(ctx, m)
	var cdata: Dictionary = play.get("carry", {})
	var cslot: String = String(cdata.get("slot", "RB"))
	var ctext: String = String(cdata.get("text", ""))      # a play can word the carrier's job itself (a designed quarterback run)
	if ctext == "":
		ctext = ("Take the handoff, read the blocks and hit the hole." if cslot == "RB" else
				("Keep it: the end crashed on the back, so run it yourself." if cslot == "QB" else "Take the jet handoff at full speed and get to the edge."))
	_add(ctx, _make(ctx, String(cdata.get("kind", "rb_run")), cslot, String(cdata.get("free", defc["run_free"])), "carry", ctext))
	# Receivers block downfield on every run. These reps are rolled and recorded so a WR role has
	# a rep every snap, but they do not change the run result (yet): see docs/position_plan.md.
	var run_cover: Dictionary = defc.get("cover_map", {})
	var crack: float = float(play.get("wr_block_bonus", 0.0))   # receivers crack back harder on a toss
	if cslot != "RB":
		# the back leads the way for the jet carrier
		_add(ctx, _make(ctx, "rb_lead_block", "RB", String(defc["run_free"]), "wr_block",
				String(cdata.get("rb_text", "Lead the sweep: take out the first defender at the edge."))))
	for wslot in ["WR1", "WR2", "WR3"]:
		if wslot == String(play.get("carry", {}).get("slot", "")):
			continue   # he has the ball on this play
		var real_w: String = ctx.real_o(wslot)
		if real_w == "FB":
			_add(ctx, _make(ctx, "fb_lead_block", wslot, String(defc["run_free"]), "wr_block",
					"Lead through the hole and take out the linebacker."))
		elif real_w.begins_with("TE"):
			if run_cover.has(wslot):
				_add(ctx, _make(ctx, "te2_block", wslot, _run_block_def(ctx, wslot, String(run_cover[wslot])), "wr_block",
						"Seal the edge: block the defender over you.", crack))
		elif run_cover.has(wslot):
			_add(ctx, _make(ctx, "wr_block", wslot, _run_block_def(ctx, wslot, String(run_cover[wslot])), "wr_block",
					"Crack back on the defender over you." if crack > 0.0 else "Block the defender over you downfield.", crack))


## Who a receiver blocks on a run: the man the call has on him, except the free safety. The deep safety is never
## blocked by a receiver (he is free to run to the ball; a lineman or tight end picks him up if anyone does), so a
## receiver the call put him on blocks the corner on his side instead.
func _run_block_def(ctx: PlayContext, wslot: String, def_base: String) -> String:
	if def_base != "S_F":
		return def_base
	var y: float = float((ctx.off_align.get(ctx.real_o(wslot), _BASE_SPOT.get(wslot, Vector2(0.0, 12.0))) as Vector2).y)
	return "CB_L" if y < 0.0 else "CB_R"


## A defensive lineman whose blocker climbed, released or never came (screens) still has a rep:
## he chases the ball. Rolled and recorded, but it does not change the result.
func _add_free_dl(ctx: PlayContext, run: bool) -> void:
	var fs_pick: String = ""      # the receiver the free safety took deep: the strong safety goes over the next one
	for s in ["S_F", "S_S"]:
		var smine: Array = ctx.matchups_for_defense_slot(ctx.real_d(s))
		if run:
			# alley / last line of defense: a chase rep (the support tackle contest, if any, comes at resolution)
			if smine.is_empty():
				var cs: String = String(ctx.off_call.get("carry", {}).get("slot", "RB"))
				_add(ctx, _make(ctx, "dl_pursuit", cs, s, "pursuit", "Fill the alley and be the last line of defense."))
			continue
		if not smine.is_empty():
			continue
		# a man defender tied to the back whose back stayed in to block is not a deep helper: he spies the quarterback
		var tied_back: bool = false
		for ck in ctx.def_call.get("cover_map", {}):
			if String(ctx.def_call["cover_map"][ck]) == s and (ctx.real_o(String(ck)) == "RB" or ctx.real_o(String(ck)) == "FB"):
				tied_back = true
		if tied_back and String(ctx.def_call.get("coverage", "")) == "man":
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Your back stayed in to block: spy the quarterback and take away the throw."))
			continue
		# deep help: over the top of the deepest read (the free safety) or the next one down (the strong safety)
		var cands: Array = []
		for rd in ctx.off_call.get("reads", []):
			var base_r: String = String(rd["slot"])
			if ctx.real_o(base_r) == "FB" or not ctx.def_call.get("cover_map", {}).has(base_r):
				continue
			cands.append({"slot": base_r, "depth": float(rd.get("depth", 5))})
		# the deep safety is the last line of defense: he goes over the DEEPEST threat he can get to (a deep third or half is
		# about 24 yards of width), not the nearest receiver underneath
		var s_y: float = float((ctx.def_align.get(ctx.real_d(s), _BASE_DEF_SPOT.get(s, Vector2.ZERO)) as Vector2).y)
		for cd in cands:
			var cy2: float = float((ctx.off_align.get(ctx.real_o(String(cd["slot"])), _BASE_SPOT.get(String(cd["slot"]), Vector2.ZERO)) as Vector2).y)
			cd["reach"] = absf(cy2 - s_y)
		cands.sort_custom(func(a, b):
			var ra: bool = float(a["reach"]) <= 24.0
			var rb: bool = float(b["reach"]) <= 24.0
			if ra != rb:
				return ra
			if absf(float(a["depth"]) - float(b["depth"])) < 0.5:
				return float(a["reach"]) < float(b["reach"])
			return float(a["depth"]) > float(b["depth"]))
		if cands.is_empty():
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Read the quarterback and take away the throw."))
			continue
		var pick: Dictionary = cands[0]
		if s == "S_S" and fs_pick != "":
			for c0 in cands:
				if String(c0["slot"]) != fs_pick:
					pick = c0
					break
		if ctx.double_on != "" and ctx.double_by.has(s):
			for c in cands:
				if String(c["slot"]) == ctx.double_on:
					pick = c
		if s == "S_F":
			fs_pick = String(pick["slot"])
		# a safety never has help on a receiver more than about 16 yards across the field from where he lines up: he shades toward him
		var hreal: String = ctx.real_d(s)
		var hspot: Vector2 = ctx.off_align.get(ctx.real_o(String(pick["slot"])), _BASE_SPOT.get(String(pick["slot"]), Vector2(-0.8, 0.0)))
		var hcur: Vector2 = ctx.def_align.get(hreal, _BASE_DEF_SPOT.get(s, Vector2(10.0, 0.0)))
		if absf(hspot.y - hcur.y) > 16.0:
			ctx.def_align[hreal] = Vector2(hcur.x, hspot.y - signf(hspot.y) * 16.0)
		_add(ctx, _make(ctx, "s_deep_help", String(pick["slot"]), s, "help", "Deep help: stay over the top of your receiver."))
	# a corner the call took off his receiver (a corner blitz, a rotation) still has a rep
	for s in ["CB_L", "CB_R"]:
		if not ctx.matchups_for_defense_slot(ctx.real_d(s)).is_empty():
			continue
		if run:
			_add(ctx, _make(ctx, "dl_pursuit", String(ctx.off_call.get("carry", {}).get("slot", "RB")), s, "pursuit", "Nobody is on you: run the ball carrier down."))
		else:
			# in a zone call whose zone nobody entered, the corner still has his own receiver to stay with
			var keyed: String = ""
			if not ctx.zone_set.is_empty():
				for rb in ctx.def_call.get("cover_map", {}):
					if String(ctx.def_call["cover_map"][rb]) == s and ctx.real_o(String(rb)) != "FB":
						keyed = String(rb)
			if keyed != "":
				var kr: Matchup = _make(ctx, "route_zone", keyed, s, "route_rep", "Nobody enters your zone: stay with your receiver and break on the ball.")
				if kr != null:
					kr.meta = {"slot": keyed, "depth": 10, "class": "medium", "yac": 3, "read": false, "route": "curl", "keyed": true}
					_add(ctx, kr)
					continue
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Read the quarterback and stay home: take away the throw."))
	for s in ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R"]:
		var is_lb: bool = s.begins_with("LB")
		var mine: Array = ctx.matchups_for_defense_slot(ctx.real_d(s))
		if is_lb and not run and ctx.zone_set.is_empty() and not ctx.double_by.has(s):
			# a linebacker whose only rep is the built-in zone drop (a rush rep that always favours the
			# offense) gets a real hook-zone coverage rep on the back
			var only_drop: bool = not mine.is_empty()
			for mm in mine:
				var pr: Dictionary = ctx.def_call.get("pass_pairs", {}).get(ctx.base_o(mm.off_slot), {})
				if mm.role != "rush" or float(pr.get("mod", 0.0)) >= 0.0:
					only_drop = false
			if only_drop:
				var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
				var hook: Matchup = _make(ctx, "route_zone" if zone else "route_man", "RB", s, "route_rep", "Hook zone: carry the back through your area.")
				if hook != null:
					hook.meta = {"slot": "RB", "depth": 5, "class": "short", "yac": 2, "read": false, "route": "flat", "hook": true}
				_add(ctx, hook)
				continue
		if not mine.is_empty():
			continue
		if run:
			var cslot: String = String(ctx.off_call.get("carry", {}).get("slot", "RB"))
			_add(ctx, _make(ctx, "dl_pursuit", cslot, s, "pursuit", "Nobody blocks you: run the ball carrier down."))
		elif is_lb and ctx.double_on != "" and ctx.double_by.has(s):
			var dr2: Matchup = _make(ctx, "route_man", ctx.double_on, s, "route_rep", "Double team: sit underneath their best receiver.")
			if dr2 != null:
				dr2.meta = {"slot": ctx.double_on, "depth": 8, "class": "medium", "yac": 3, "read": false, "route": "curl", "keyed": true}
				_add(ctx, dr2)
		elif is_lb:
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Read the quarterback and spy the back: stay home in your zone."))
		else:
			_add(ctx, _make(ctx, "dl_free_rush", "QB", s, "pursuit", "Nobody blocks you: get to the quarterback."))


# ------------------------------------------------------ zone landmarks

## Who rushes on this call (BASE slots): the linemen and backers paired with a blocker (not the built-in zone drop) plus the blitzers.
func _rusher_bases(defc: Dictionary) -> Array:
	var out: Array = []
	var pairs: Dictionary = defc.get("pass_pairs", {})
	for s in pairs:
		var pr: Dictionary = pairs[s]
		if float(pr.get("mod", 0.0)) >= 0.0:
			out.append(String(pr["def"]))
	for b in defc.get("extra_pairs", {}):
		out.append(String(b))
	return out


## Builds this snap's zones: the call's shell with the rushers' zones handed to the nearest spare defender.
func _setup_zones(ctx: PlayContext) -> void:
	ctx.zone_set = {}
	ctx.zone_map = {}
	ctx.free_set = {}
	ctx.double_on = ""
	ctx.double_by = []
	var defc: Dictionary = ctx.def_call
	_setup_man(ctx)
	if String(defc.get("coverage", "")) != "zone" or not defc.has("zones") or not bool(playbook.zone_model.get("zones_on", true)):
		return
	var shell: Dictionary = playbook.zone_shells.get(String(defc["zones"]), {})
	if shell.is_empty():
		return
	var rush: Array = _rusher_bases(defc)
	var zs: Dictionary = {}
	var orphans: Array = []
	for s in shell:
		if String(s).begins_with("_"):
			continue
		var a: Array = shell[s]
		var v := Vector4(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
		if rush.has(String(s)):
			orphans.append(v)
		else:
			zs[String(s)] = v
	for v in orphans:
		var best: String = ""
		var bd: float = 1e9
		for s in ["S_F", "S_S", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R"]:
			if rush.has(s) or zs.has(s):
				continue
			if s == "S_F" and not shell.has("S_F"):
				continue      # a shell without a zone for the free safety leaves him deep (the last line of defense): a blitzer's flat goes to someone underneath
			var al: Vector2 = ctx.def_align.get(ctx.real_d(s), _BASE_DEF_SPOT.get(s, Vector2(5.0, 0.0)))
			var d: float = Vector2(v.x, v.y).distance_to(al)
			if d < bd:
				bd = d
				best = s
		if best != "":
			zs[best] = v
	# the strong safety's flat / hook zone is on the side he lines up on (the formation can put him on either)
	if zs.has("S_S") and ["cover3", "cover3_buzz"].has(String(defc["zones"])):
		var sv: Vector4 = zs["S_S"]
		var sy: float = float((ctx.def_align.get(ctx.real_d("S_S"), _BASE_DEF_SPOT["S_S"]) as Vector2).y)
		if absf(sv.y) >= 5.0 and absf(sy) >= 5.0 and signf(sy) != signf(sv.y):
			zs["S_S"] = Vector4(sv.x, -sv.y, sv.z, sv.w)
	ctx.zone_set = zs


## The OC doubles the pass rusher who is winning his rep by the most: his neighbour helps him. A neighbour whose own man is dropping
## into coverage helps for free; any other leaves his man, who is left a worse rep (a rusher coming free where the line doubled).
func _apply_double_team(ctx: PlayContext) -> void:
	ctx.dbl = {}
	var dt: Dictionary = playbook.rules.get("double_team", {})
	if dt.is_empty() or not bool(dt.get("on", true)) or bool(ctx.off_call.get("screen", false)) or ctx.off_call.has("blocking"):
		return
	var pairs: Dictionary = ctx.def_call.get("pass_pairs", {})
	var star: Matchup = null
	var star_edge: float = -1e9
	for m in ctx.matchups:
		if m.role != "rush" or m.kind != "pass_block" or not OL_SLOTS.has(String(m.off_slot)):
			continue
		if float((pairs.get(String(m.off_slot), {}) as Dictionary).get("mod", 0.0)) < 0.0:
			continue   # a linebacker dropping into coverage is not a rusher
		var e: float = 1.0 - m.win_prob()   # the rusher's chance to win this rep
		if e > star_edge:
			star_edge = e
			star = m
	if star == null or star_edge < float(dt.get("min_threat", 0.16)):
		return
	var p: float = float(dt.get("p", 0.0)) * clampf(0.6 + (ctx.off_team.oc_adapt - 55.0) / 100.0, 0.3, 1.4) * clampf(star_edge / 0.25, 0.5, 1.6)
	if rng.randf() >= p:
		return
	var adj: Array = (dt.get("adj", {}) as Dictionary).get(String(star.off_slot), [])
	var free_h: Matchup = null
	var free_slot: String = ""
	var leak_h: Matchup = null
	var leak_threat: float = 1e9
	for hs in adj:
		var hm: Matchup = null
		for m in ctx.matchups:
			if m.role == "rush" and m.kind == "pass_block" and String(m.off_slot) == String(hs):
				hm = m
		if hm == null:
			continue
		if float((pairs.get(String(hs), {}) as Dictionary).get("mod", 0.0)) < 0.0:
			free_h = hm
			free_slot = String(hs)
			break
		var threat: float = 1.0 - hm.win_prob()
		if threat < leak_threat:
			leak_threat = threat
			leak_h = hm
	var helper: Matchup = free_h
	var is_free: bool = free_h != null
	if helper == null and leak_h != null and star_edge - leak_threat >= float(dt.get("min_gap", 0.06)):
		helper = leak_h
	if helper == null:
		return
	star.off_bonus += float(dt.get("bonus", 0.0))
	star.meta["double"] = "star"
	star.text += " The defense's best rusher is on you and %s is coming to help: a double team." % helper.off_player.full_name
	ctx.dbl = {"rusher": String(star.def_slot), "blocker": String(star.off_slot), "helper": String(helper.off_slot), "free": is_free, "leaked": ""}
	if not is_free:
		helper.off_bonus -= float(dt.get("leak", 0.0))
		helper.meta["double"] = "leak"
		helper.text += " You are helping %s on the double team: your man gets a better chance." % star.off_player.full_name
		ctx.dbl["leaked"] = String(helper.def_slot)
	else:
		helper.meta["double"] = "free"


## A big hit over the middle: the linebacker or safety who lays the wood on a receiver in the middle of the field and knocks the ball
## loose before the catch is made ("" = nobody). Only a pass that was about to be caught is rolled here.
func _big_hit(ctx: PlayContext, target: Matchup, win: Dictionary, help_slot: String, pressured: bool, is_open: bool, qb: Player, recv: Player,
		pt: Vector2) -> String:
	var bh: Dictionary = playbook.rules.get("big_hit", {})
	if bh.is_empty() or not bool(bh.get("on", true)) or bool(ctx.off_call.get("screen", false)):
		return ""
	if absf(pt.y) > float(bh.get("mid_y", 9.5)) or pt.x < 3.0 or pt.x > 20.0:
		return ""
	var cands: Dictionary = {}   # slot -> weight
	var tk: String = String(target.def_slot)
	if tk.begins_with("LB") or tk.begins_with("S_"):
		cands[tk] = 1.0
	for w in win["list"]:
		var sl: String = String(w["slot"])
		if sl.begins_with("LB") or sl.begins_with("S_"):
			cands[sl] = maxf(float(cands.get(sl, 0.0)), float(w["w"]))
	if help_slot != "" and (help_slot.begins_with("S_") or help_slot.begins_with("LB")):
		cands[help_slot] = maxf(float(cands.get(help_slot, 0.0)), 0.7)
	if cands.is_empty():
		return ""
	var q: float = 1.0
	if pressured:
		q *= float(bh.get("pressured", 1.0))
	if not is_open:
		q *= float(bh.get("forced", 1.0))
	q *= 1.0 + float(bh.get("crowd", 0.0)) * float(win["crowd"])
	q *= clampf(1.0 + (76.0 - qb.stat("accuracy")) * 0.02, 0.6, 1.8)
	q *= clampf(1.0 + (82.0 - recv.stat("hands")) * 0.012, 0.7, 1.4)
	# who lays it on him: weighted by position in the window and by how hard he hits
	var tot: float = 0.0
	var pw: Dictionary = {}
	for sl in cands:
		var hp: Player = ctx.def_team.player_at(String(sl))
		if hp == null:
			continue
		var power: float = clampf((0.6 * hp.stat("tackling") + 0.4 * hp.stat("strength")) / 75.0, 0.7, 1.4)
		if String(sl) == ctx.human_slot and (String(ctx.choices.get("lb_tackle", "")) == "hit" or String(ctx.choices.get("s_tackle", "")) == "shot"):
			power *= float(bh.get("choice_mult", 1.0))
		pw[sl] = float(cands[sl]) * power
		tot += float(pw[sl])
	if tot <= 0.0:
		return ""
	var p: float = clampf(float(bh.get("p", 0.0)) * q * minf(tot, 2.0), 0.0, float(bh.get("max", 0.3)))
	if rng.randf() >= p:
		return ""
	var roll: float = rng.randf() * tot
	var pick: String = ""
	for sl in pw:
		pick = String(sl)
		roll -= float(pw[sl])
		if roll <= 0.0:
			break
	return pick


## A man call: its free defenders (the safeties over the top: not on a man, not rushing) sit in their landmarks, and some snaps the
## DC doubles the best receiver with the defenders the call names (the better the DC, the more often).
func _setup_man(ctx: PlayContext) -> void:
	var defc: Dictionary = ctx.def_call
	if String(defc.get("coverage", "")) != "man" or not bool(playbook.zone_model.get("zones_on", true)):
		return
	var rush: Array = _rusher_bases(defc)
	var assigned: Array = []
	for r in defc.get("cover_map", {}):
		assigned.append(String(defc["cover_map"][r]))
	var shell: Dictionary = playbook.zone_shells.get(String(defc.get("free", "")), {})
	for s in shell:
		if String(s).begins_with("_") or rush.has(String(s)) or assigned.has(String(s)):
			continue
		var a: Array = shell[s]
		ctx.free_set[String(s)] = Vector4(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
	var dbl: Dictionary = defc.get("doubles", {})
	if dbl.is_empty() or String(ctx.off_call.get("type", "")) != "pass" or bool(ctx.off_call.get("screen", false)):
		return
	var p: float = float(dbl.get("p", 0.0)) * clampf(0.6 + (ctx.def_team.dc_adapt - 55.0) / 100.0, 0.3, 1.4) * float(playbook.zone_model.get("double_dc_scale", 1.0))
	if rng.randf() >= p:
		return
	var by: Array = []
	for s in dbl.get("by", []):
		if not rush.has(String(s)) and not assigned.has(String(s)):
			by.append(String(s))
	if by.is_empty():
		return
	var best: String = ""
	var best_v: float = -1.0
	var n_reads: int = 0
	for rd in ctx.off_call.get("reads", []):
		var rs: String = String(rd["slot"])
		if ctx.real_o(rs) == "FB" or not defc.get("cover_map", {}).has(rs):
			continue
		n_reads += 1
		var pl: Player = ctx.off_team.player_at(ctx.real_o(rs))
		var v: float = pl.weighted(Coordinator.W_ROUTE) if pl != null else 0.0
		if v > best_v:
			best_v = v
			best = rs
	if n_reads >= 2 and best != "":
		# a backer only helps on a receiver within about twelve yards of the middle; the safeties can go anywhere
		var by_y: float = absf(float((ctx.off_align.get(ctx.real_o(best), _BASE_SPOT.get(best, Vector2.ZERO)) as Vector2).y))
		var capable: Array = []
		for s2 in by:
			if String(s2).begins_with("S_") or by_y <= 12.0:
				capable.append(s2)
		if capable.is_empty():
			return
		ctx.double_on = best
		ctx.double_by = capable


## Catch point and waiting defenders of a route against MAN coverage: the free safeties whose landmark the catch falls in, and the
## defenders doubling this receiver. Returns the meta fields ("pt", "window").
func _man_meta(ctx: PlayContext, rslot: String, route: String, depth: float, cover_base: String) -> Dictionary:
	var pt: Vector2 = _catch_point(ctx, rslot, route, depth)
	var edge: float = float(playbook.zone_model.get("window_edge", 1.05))
	var cover_real: String = ctx.real_d(cover_base)
	var window: Array = []
	for s in ctx.free_set:
		if ctx.real_d(String(s)) == cover_real:
			continue
		var v: Vector4 = ctx.free_set[s]
		var d: float = sqrt(pow((pt.x - v.x) / v.z, 2.0) + pow((pt.y - v.y) / v.w, 2.0))
		if d <= edge:
			window.append({"slot": ctx.real_d(String(s)), "d": d})
	if ctx.double_on == rslot:
		for s in ctx.double_by:
			var rs: String = ctx.real_d(String(s))
			var have: bool = false
			for w in window:
				if String(w["slot"]) == rs:
					have = true
					w["d"] = minf(float(w["d"]), 0.5)
					w["dbl"] = true
			if not have and rs != cover_real:
				window.append({"slot": rs, "d": 0.5, "dbl": true})
	return {"pt": pt, "window": window}


## Is this receiver's cover man fixed by the call (a lineman dropping to the flat, or a coordinator's mismatch), not by the zones?
func _fixed_cover(ctx: PlayContext, rslot: String) -> bool:
	var d: String = String(ctx.def_call.get("cover_map", {}).get(rslot, ""))
	if d.begins_with("DE_") or d.begins_with("DT_"):
		return true
	return not ctx.mismatch.is_empty() and String(ctx.mismatch.get("recv", "")) == ctx.real_o(rslot)


## Where this route is caught: the depth of the read and a lateral spot from where the receiver lines up and how the route moves.
func _catch_point(ctx: PlayContext, rslot: String, route: String, depth: float) -> Vector2:
	var al: Vector2 = ctx.off_align.get(ctx.real_o(rslot), _BASE_SPOT.get(rslot, Vector2(0.0, 5.0)))
	var y0: float = al.y
	if absf(y0) < 3.0:
		var te_y: float = float((ctx.off_align.get(ctx.real_o("TE"), _BASE_SPOT["TE"]) as Vector2).y)
		var side: float = 1.0 if te_y >= 0.0 else -1.0
		if String(ctx.off_call.get("id", "")).hash() % 3 == 0 and rslot == "RB":
			side = -side   # some concepts send the back to the other side
		y0 = side * 5.0
	var lat: Array = (playbook.zone_model.get("route_lateral", {}) as Dictionary).get(route, [1.0, 0.0])
	var y: float = signf(y0) * (absf(y0) * float(lat[0]) + float(lat[1]))
	return Vector2(depth, clampf(y, -25.0, 25.0))


## The zone defender who owns this catch point (nearest landmark) and the others whose zone it also falls in (waiting in the window).
## Returns {"def": base slot, "meta": {"pt", "window": [{"slot": real slot, "d"}]}}.
func _zone_assign(ctx: PlayContext, pt: Vector2) -> Dictionary:
	var best: String = ""
	var bd: float = 1e9
	var ds: Dictionary = {}
	for s in ctx.zone_set:
		var v: Vector4 = ctx.zone_set[s]
		var d: float = sqrt(pow((pt.x - v.x) / v.z, 2.0) + pow((pt.y - v.y) / v.w, 2.0))
		ds[s] = d
		if d < bd:
			bd = d
			best = String(s)
	var edge: float = float(playbook.zone_model.get("window_edge", 1.05))
	var window: Array = []
	for s in ds:
		if String(s) != best and float(ds[s]) <= edge:
			window.append({"slot": ctx.real_d(String(s)), "d": float(ds[s])})
	return {"def": best, "meta": {"pt": pt, "window": window}}


## The defenders waiting in the window of this route matchup (zone men, and the deep-help safety if he won his rep), each with a
## weight: nearer the middle of his zone and better in zone coverage counts more. "crowd" is the zone men only (the help safety
## already has his own completion penalty); "int_crowd" adds the help safety, for interception chances.
func _window_of(ctx: PlayContext, target: Matchup, help_slot: String = "") -> Dictionary:
	var zm: Dictionary = playbook.zone_model
	var edge: float = float(zm.get("window_edge", 1.05))
	var list: Array = []
	var crowd: float = 0.0
	var dbl_crowd: float = 0.0
	for w in target.meta.get("window", []):
		var sl: String = String(w["slot"])
		if sl == String(target.def_slot) or sl == help_slot:
			continue
		var wp: Player = ctx.def_team.player_at(sl)
		if wp == null:
			continue
		var wt: float = clampf(1.15 - 0.55 * float(w["d"]) / edge, 0.35, 1.0) * clampf(0.7 + (wp.stat("zone_coverage") - 70.0) * 0.012, 0.5, 1.3)
		list.append({"slot": sl, "w": wt})
		crowd += wt
		if bool(w.get("dbl", false)):
			dbl_crowd += wt
	var int_crowd: float = crowd
	if help_slot != "":
		list.append({"slot": help_slot, "w": 0.8})
		int_crowd += 0.8
	return {"list": list, "crowd": crowd, "int_crowd": int_crowd, "dbl_crowd": dbl_crowd}


func _build_pass(ctx: PlayContext) -> void:
	var play: Dictionary = ctx.off_call
	var defc: Dictionary = ctx.def_call
	var pro_bonus: float = float(play.get("pass_pro_bonus", 0.0)) + float(ctx.fx.get("pass_pro", 0.0))
	if ctx.off_map.values().has("FB"):
		pro_bonus += 1.5   # a fullback in the backfield helps pick up the rush
	var rush_mod: float = float(defc.get("rush_mod", 0.0))
	var busy: Array = []   # RB/TE slots held in to block

	if play.has("blocking"):
		# Scripted blocking (e.g. screens)
		var scripted: Dictionary = play["blocking"]
		# The men the call sends after the quarterback (the rushers the tackles still set against, and the blitzers) are
		# not out in space: a lineman releasing on a screen never blocks one of them, he takes the next man at the second
		# level instead (else one defender would have a screen-block rep AND a rush rep, and could block-fight downfield
		# and get the sack on the same snap).
		var rushers: Dictionary = {}
		for blitzer in defc.get("extra_pairs", {}):
			rushers[String(blitzer)] = true
		for rs in scripted:
			if String(scripted[rs]["kind"]) != "screen_block":
				var rd0: String = _pair_def(defc, String(rs), String(scripted[rs].get("target", "front")), true)
				if rd0 != "":
					rushers[rd0] = true
		var screened: Dictionary = {}
		for slot in scripted:
			var b: Dictionary = scripted[slot]
			var target: String = String(b.get("target", "front"))
			var d_slot: String = _pair_def(defc, String(slot), target, true)
			if String(b["kind"]) == "screen_block" and d_slot != "" and (rushers.has(d_slot) or screened.has(d_slot)):
				d_slot = ""
				for alt in [String(defc.get("second", {}).get(slot, "")), "LB_M", "LB_L", "LB_R", "S_S", "S_F"]:
					if alt != "" and not rushers.has(alt) and not screened.has(alt) and not defc.get("screen_second", {}).values().has(alt):
						d_slot = alt
						break
			if d_slot == "":
				continue
			var is_screen: bool = String(b["kind"]) == "screen_block"
			if is_screen:
				screened[d_slot] = true
			var role_name: String = "screen" if is_screen else "rush"
			var bonus: float = float(b.get("bonus", 0.0))
			var dbonus: float = 0.0
			if not is_screen:
				bonus += pro_bonus
				dbonus = rush_mod
			_add(ctx, _make(ctx, String(b["kind"]), String(slot), d_slot, role_name,
					String(b["text"]), bonus, dbonus))
	else:
		var pairs: Dictionary = defc["pass_pairs"]
		for slot in OL_SLOTS:
			if not pairs.has(slot):
				continue
			var pr: Dictionary = pairs[slot]
			var dmod: float = float(pr.get("mod", 0.0))
			var txt: String = String(play.get("ol_text", "Pass set."))
			if dmod < 0.0:
				txt += " The linebacker over you looks like he is dropping: scan for a looping rusher."
			var pm: Matchup = _make(ctx, "pass_block", String(slot), String(pr["def"]), "rush",
					txt, pro_bonus, dmod + rush_mod)
			if dmod < 0.0:
				pm.meta["dropping"] = true   # his man is dropping into coverage: no real rush, the rep is not graded
			_add(ctx, pm)

	var read_slots: Array = []
	for r in play["reads"]:
		read_slots.append(String(r["slot"]))

	# Extra rushers beyond the line (blitzers) go to RB/TE, or to the QB if those are on routes.
	var extras: Dictionary = defc.get("extra_pairs", {})
	var blitzer_mod: Dictionary = defc.get("blitzer_mod", {})   # a defensive back or backer who comes free off the edge
	for blitzer in extras:
		var blocker: String = String(extras[blitzer])
		var blitz_y: float = clampf(float(ctx.def_align.get(ctx.real_d(String(blitzer)), _BASE_DEF_SPOT.get(String(blitzer), Vector2.ZERO)).y), -6.5, 6.5)
		if blocker != "QB" and (ctx.is_detached(ctx.real_o(blocker)) or not _near_blitz(ctx, blocker, blitz_y)):
			# the man assigned to pick him up is split out wide (or is on the far side of the formation): another
			# back / tight end next to the blitzer takes him, else nobody does
			var alt_found: String = "QB"
			for alt in ["RB", "TE"]:
				if alt != blocker and not read_slots.has(alt) and not busy.has(alt) and not ctx.is_detached(ctx.real_o(alt)) and _near_blitz(ctx, alt, blitz_y):
					alt_found = alt
					break
			blocker = alt_found
		if blocker != "QB" and not read_slots.has(blocker):
			busy.append(blocker)
			var pk: String = "rb_pass_block" if blocker == "RB" else "te_pass_block"
			_add(ctx, _make(ctx, pk, blocker, String(blitzer), "rush",
					"Stay in and pick up the blitzer.", pro_bonus, rush_mod + float(blitzer_mod.get(blitzer, 0.0))))
		else:
			_add(ctx, _make(ctx, "qb_escape", "QB", String(blitzer), "rush",
					"Unblocked blitzer! Escape or get rid of it.", pro_bonus, rush_mod + float(blitzer_mod.get(blitzer, 0.0))))

	_apply_double_team(ctx)

	# Routes in progression order
	var is_zone: bool = String(defc["coverage"]) == "zone"
	var route_bonus: Dictionary = play.get("route_bonus", {})
	var rb_bonus: float = float(route_bonus.get("zone" if is_zone else "man", 0.0)) + float(ctx.fx.get("route", 0.0))
	if (play.get("tags", []) as Array).has("play_action"):
		rb_bonus += float(ctx.fx.get("pa_route", 0.0))
	var depth_mod: Dictionary = defc.get("depth_mod", {})
	var cover_map: Dictionary = defc["cover_map"]
	var def_pen: float = float(play.get("def_penalty", 0.0))
	for rd in play["reads"]:
		var rslot: String = String(rd["slot"])
		if busy.has(rslot) or not cover_map.has(rslot) or ctx.real_o(rslot) == "FB":
			continue
		var rkind: String = "route_zone" if is_zone else "route_man"
		var cls: String = String(rd.get("class", "short"))
		var dm: float = float(depth_mod.get(cls, 0.0)) - def_pen
		var zinfo: Dictionary = {}
		var cover_base: String = String(cover_map[rslot])
		if not ctx.zone_set.is_empty() and not _fixed_cover(ctx, rslot):
			zinfo = _zone_assign(ctx, _catch_point(ctx, rslot, String(rd.get("route", "")), float(rd.get("depth", 8))))
			cover_base = String(zinfo["def"])
			ctx.zone_map[rslot] = cover_base
		elif not ctx.free_set.is_empty() or ctx.double_on != "":
			zinfo = {"meta": _man_meta(ctx, rslot, String(rd.get("route", "")), float(rd.get("depth", 8)), cover_base)}
		var rm: Matchup = _make(ctx, rkind, rslot, cover_base, "route", "", rb_bonus, dm)
		if rm != null:
			rm.meta = rd
			if not zinfo.is_empty():
				rm.meta = rd.duplicate()
				rm.meta.merge(zinfo["meta"])
		_add(ctx, rm)

	# Every eligible receiver gets a route rep, even when he is not a read on this play. They are
	# rolled and recorded (so a WR/TE/RB role always has a rep) but do not change who gets the ball
	# or the result yet: see docs/position_plan.md.
	var rep_kind: String = "route_zone" if is_zone else "route_man"
	for rep_slot in ["WR1", "WR2", "WR3", "TE", "RB"]:
		if read_slots.has(rep_slot) or busy.has(rep_slot) or not cover_map.has(rep_slot) or ctx.real_o(rep_slot) == "FB":
			continue
		var dr: Dictionary = playbook.rules.get("decoy_routes", {})
		var rt: String = ""
		var concept_dr: Dictionary = play.get("decoys", {})   # what this concept has its other receivers run
		if concept_dr.has(rep_slot):
			rt = String(concept_dr[rep_slot])
		elif dr.has(rep_slot):
			var opts: Array = dr[rep_slot]
			rt = String(opts[rng.randi() % opts.size()])
		var rep_depth: int = int(playbook.rules.get("route_depth", {}).get(rt, 10)) if rt != "" else 10
		var rep_zone: Dictionary = {}
		var rep_cover: String = String(cover_map[rep_slot])
		if not ctx.zone_set.is_empty() and not _fixed_cover(ctx, rep_slot):
			rep_zone = _zone_assign(ctx, _catch_point(ctx, rep_slot, rt, float(rep_depth)))
			rep_cover = String(rep_zone["def"])
			ctx.zone_map[rep_slot] = rep_cover
		elif not ctx.free_set.is_empty() or ctx.double_on != "":
			rep_zone = {"meta": _man_meta(ctx, rep_slot, rt, float(rep_depth), rep_cover)}
		var rep: Matchup = _make(ctx, rep_kind, rep_slot, rep_cover, "route_rep", "",
				rb_bonus, float(depth_mod.get("medium", 0.0)) - def_pen)
		if rep != null:
			rep.meta = {"slot": rep_slot, "depth": 10, "class": "medium", "yac": 3, "read": false}
			if rt != "":
				rep.meta["route"] = rt
				rep.meta["depth"] = rep_depth
			if not rep_zone.is_empty():
				rep.meta.merge(rep_zone["meta"])
		_add(ctx, rep)


## Could this defender physically be at the ball when it arrives? From where he lines up to where the target lines up, with the
## time a route of that depth gives him (a deep ball takes longer to arrive than a screen or a flat route).
func _can_reach_ball(ctx: PlayContext, def_slot: String, target: Matchup) -> bool:
	var dsp: Vector2 = ctx.def_align.get(def_slot, _BASE_DEF_SPOT.get(def_slot, Vector2(5.0, 0.0)))
	var osp: Vector2 = ctx.off_align.get(target.off_slot, _BASE_SPOT.get(target.off_slot, Vector2(0.0, 0.0)))
	var depth: float = float(target.meta.get("depth", 6)) if not target.meta.is_empty() else 6.0
	if bool(ctx.off_call.get("screen", false)):
		depth = 0.0
	return dsp.distance_to(osp) <= 5.5 + 0.9 * depth


# ------------------------------------------------------ center protection calls
# The calls and reads are data (data/choices.json); this is the engine side.

const MAX_PROTECT_ROUTE_PENALTY: float = 2.5
const PROT_READ: String = "defense_look"


## The protection call that is actually best against the defense on this snap.
func best_protection(ctx: PlayContext) -> String:
	return ChoiceBook.shared().best_option(PROT_READ, String(ctx.def_call["id"]))


func protection_value(ctx: PlayContext, call: String) -> float:
	return ChoiceBook.shared().option_value(PROT_READ, String(ctx.def_call["id"]), call)


## Sets the center's call: replaces whatever call was applied before (idempotent).
func apply_protection(ctx: PlayContext, call: String) -> void:
	for m in ctx.matchups:
		if m.role == "rush" and m.off_slot != "QB":
			m.off_bonus -= ctx.prot_rush
		elif m.role == "route":
			m.off_bonus -= ctx.prot_route
	ctx.prot_rush = 0.0
	ctx.prot_route = 0.0
	ctx.protection = call
	if String(ctx.off_call["type"]) != "pass":
		return
	ctx.prot_rush = protection_value(ctx, call)
	ctx.prot_route = -MAX_PROTECT_ROUTE_PENALTY if call == "max" else 0.0
	for m in ctx.matchups:
		if m.role == "rush" and m.off_slot != "QB":
			m.off_bonus += ctx.prot_rush
		elif m.role == "route":
			m.off_bonus += ctx.prot_route


## What the center sees of the defense (right with probability = his read accuracy).
func read_defense(ctx: PlayContext, center: Player, cues: bool = false) -> void:
	ctx.reads[PROT_READ] = ChoiceBook.shared().make_look(PROT_READ, ctx, center, rng, cues)   # a disguised call shows another look


## An AI center acts on his (possibly mistaken) read of the defense.
func ai_protection(ctx: PlayContext, center: Player) -> String:
	read_defense(ctx, center)
	return ChoiceBook.shared().best_option(PROT_READ, String(ctx.reads[PROT_READ]["shown"]))


# --------------------------------------------------------------- resolving

func resolve(ctx: PlayContext) -> PlayResult:
	_broken_excl = {}
	for ex in ctx.matchups:
		if ex.role == "route_rep" or ex.role == "wr_block" or ex.role == "pursuit" or ex.role == "help":
			ex.do_roll(rng)
	# a human defender who jumps the snap risks lining up offside
	var off_risk: float = 0.0
	for gid in ctx.run_fx:
		off_risk += float(ctx.run_fx[gid].get("offside", 0.0))
	if off_risk > 0.0 and rng.randf() < off_risk:
		var pres := PlayResult.new()
		pres.outcome = "penalty"
		pres.yards = 5
		pres.seconds = 8
		pres.penalty_def = String(ctx.choices.get("_def_slot", ""))
		pres.penalty_kind = "offside"
		pres.lines.append("FLAG! Defensive offside. 5-yard penalty, replay the down.")
		pres.matchups = ctx.matchups
		return pres
	var res: PlayResult
	if String(ctx.off_call["type"]) == "run":
		res = _resolve_run(ctx)
	else:
		res = _resolve_pass(ctx)
	# Every route rep is rolled and recorded even if the quarterback never got to that read, so receivers
	# and the defenders covering them get credit for every route (the roll cannot change the play).
	for lm in ctx.matchups:
		if lm.role == "route" and not lm.rolled:
			lm.do_roll(rng)
	return res


func _holding(ctx: PlayContext, res: PlayResult) -> bool:
	for m in ctx.matchups:
		if ((m.is_blocking() and OL_SLOTS.has(m.off_slot)) or (m.role == "wr_block" and m.hold_mult > 1.0)) and m.beaten_badly() and rng.randf() < HOLD_CHANCE * m.hold_mult:
			res.outcome = "penalty"
			res.yards = -10
			res.seconds = 10
			res.penalty_slot = m.off_slot
			res.lines.append("FLAG! Offensive holding on #%d %s. 10-yard penalty, replay the down." %
					[m.off_player.number, m.off_player.full_name])
			# the flagged rep is the one that decided the snap: it goes first, so the rusher / defender who beat his blocker gets it
			# as his rep (a won rep, not a pressure) even when he had more than one man on him
			ctx.matchups.erase(m)
			ctx.matchups.push_front(m)
			res.matchups = ctx.matchups
			return true
	return false


func _pi_model() -> Dictionary:
	return playbook.rules.get("pi_model", {})


## Defensive pass interference on a throw that was not caught cleanly: the slot of the defender flagged, or "". Any defender in
## coverage can be flagged, human or not. The man on the receiver is flagged more when he LOST his rep (beaten, he grabs to recover)
## than when he won it (too handsy in a tight window); deep throws draw more flags. Awareness keeps him disciplined; a receiver much
## faster than him on a deep ball makes him grab. A help safety who won his rep is right there too and is sometimes the one flagged.
## The human's "Gamble for the ball" choice adds its own risk on top (fx_pi). `mult` scales the roll (a declined flag on a catch).
func _dpi_roll(ctx: PlayContext, target: Matchup, help_slot: String, cls: String, human_def: bool, fx_pi: float, mult: float) -> String:
	var pm: Dictionary = _pi_model()
	if pm.is_empty() or int(target.meta.get("depth", 5)) <= 0:      # (no interference on a throw behind the line: a screen)
		return ""
	if target.off_player == null or not (target.off_player.pos == "WR" or target.off_player.pos == "TE"):
		return ""      # a back on a check-down: the ball is out before anyone can get to him (rare in the NFL too)
	var dslot: String = String(target.def_slot)
	var dp: Player = ctx.def_team.player_at(dslot)
	if dp == null:
		return ""
	var p: float = float(pm["base_lost"]) if target.won else float(pm["base_won"])
	p *= float((pm["class_mult"] as Dictionary).get(cls, 1.0))
	p *= clampf(1.0 - (dp.stat("awareness") - 70.0) * float(pm["aware_k"]), 0.5, 1.6)
	if cls == "deep" and target.off_player != null:
		p *= clampf(1.0 + (target.off_player.stat("speed") - dp.stat("speed")) * float(pm["speed_k"]), 0.7, 1.6)
	p *= float(pm.get("scale", 1.0)) * mult
	if human_def:
		p += fx_pi * mult
	if rng.randf() >= clampf(p, 0.0, 0.6):
		return ""
	if help_slot != "" and ctx.def_team.player_at(help_slot) != null and rng.randf() < float(pm.get("help_share", 0.3)):
		return help_slot
	return dslot


## Offensive pass interference on the receiver thrown to (a wide receiver or tight end on a throw past the line): true when flagged.
## More often when he LOST his rep (he pushes off to get open) than when he won it (a hand-fight at the break); deeper throws more,
## a polished route runner (route_man) less. The human receiver's physical choices add risk (pi_model.opi.choice: "group:option").
func _opi_roll(ctx: PlayContext, target: Matchup, cls: String) -> bool:
	var om: Dictionary = _pi_model().get("opi", {})
	var recv: Player = target.off_player
	if om.is_empty() or recv == null or not (recv.pos == "WR" or recv.pos == "TE") or int(target.meta.get("depth", 5)) <= 0:
		return false
	var p: float = float(om["base_won"]) if target.won else float(om["base_lost"])
	p *= float((om["class_mult"] as Dictionary).get(cls, 1.0))
	p *= clampf(1.0 - (recv.stat("route_man") - 75.0) * float(om["route_k"]), 0.5, 1.6)
	p *= float(om.get("scale", 1.0))
	if ctx.human_slot != "" and ctx.human_slot == String(target.off_slot):
		var oc: Dictionary = om.get("choice", {})
		for gid in ctx.choices:
			p += float(oc.get("%s:%s" % [String(gid), String(ctx.choices[gid])], 0.0))
	return rng.randf() < clampf(p, 0.0, 0.5)


func _gain_text(y: int) -> String:
	if y > 0:
		return "for %d yard%s" % [y, "" if y == 1 else "s"]
	if y < 0:
		return "for a loss of %d" % -y
	return "for no gain"


## Free defenders chase the ball carrier: a dominant win gets there very fast (yards off the run), a loss is late (yards on).
## `y` is the run so far: a run stopped at the line has nobody to chase, one that got through has the most to gain or lose.
func _pursuit_yards(ctx: PlayContext, y: float) -> float:
	_pursuit_line = ""
	var pc: Dictionary = playbook.rules.get("pursuit", {})
	if pc.is_empty():
		return 0.0
	var total: float = 0.0
	var best: Matchup = null      # the chase that decided it: the most extreme rep on the winning side of the total
	var best_v: float = 0.0
	for pm in ctx.matchups:
		if pm.role != "pursuit" or not pm.rolled:
			continue
		if y < float(pc.get("void_below", -99.0)) and not _grades_for(String(pm.def_slot)).is_empty():
			pm.rolled = false      # a safety's chase of a run stopped at the line is not a rep: nothing to chase, so no grade
			continue
		var v: float      # (a matchup's `won` means the OFFENSE won: the chaser wins when the ball carrier does not)
		if not pm.won:
			v = float(pc["dominant"]) if pm.grade == "BEATEN BADLY" else float(pc["won"])
		else:
			v = float(pc["badly"]) if pm.grade == "DOMINANT WIN" else float(pc["lost"])
		total += v + float(pc.get("offset", 0.0))
		if best == null or absf(v) > absf(best_v):
			best = pm
			best_v = v
	total = clampf(total, float(pc["cap_won"]), float(pc["cap_lost"]))
	var adj: float = total * clampf((y + 1.0) / (float(pc["full_at"]) + 1.0), 0.0, 1.0)
	if best != null and absf(adj) >= float(pc.get("text_at", 0.5)) and (adj < 0.0) == (best_v < 0.0):
		var who: Player = ctx.def_team.player_at(ctx.real_d(String(best.def_slot)))
		if who != null:
			if best_v <= float(pc["dominant"]):
				_pursuit_line = ("%s flies to the ball and runs him down from behind." if y >= 4.0 else "%s flies to the ball and stops him short.") % who.full_name
			elif best_v >= float(pc["badly"]):
				_pursuit_line = "%s is very late to the ball and the ball carrier gets extra yards." % who.full_name
			elif best_v < 0.0:
				_pursuit_line = "%s closes fast and cuts the run short." % who.full_name
			else:
				_pursuit_line = "%s is a step late chasing the play." % who.full_name
	return adj


## The grade rules (rules.safety_grades / rules.corner_grades) of the defender in this slot: {} if his position is not graded this way (yet).
func _grades_for(slot: String) -> Dictionary:
	if slot.begins_with("S_"):
		return playbook.rules.get("safety_grades", {})
	if slot.begins_with("CB"):      # CB_L, CB_R and the nickel / dime corners (CB3, CB4)
		return playbook.rules.get("corner_grades", {})
	if slot.begins_with("LB"):
		return playbook.rules.get("lb_grades", {})
	if slot.begins_with("DE") or slot.begins_with("DT"):
		return playbook.rules.get("dl_grades", {})
	return {}


## A front-seven defender (linebacker or lineman): his blitz / spy reps are graded.
func _is_front(slot: String) -> bool:
	return slot.begins_with("LB") or slot.begins_with("DE") or slot.begins_with("DT")


## A graded defender's run reps limit the run: a dominant one (fit, support tackle, chase) caps it when he is the defender nearest the
## ball carrier's end spot, a bad loss gives it a floor.
func _graded_run_limits(ctx: PlayContext, res: PlayResult, y: float) -> float:
	var dom: Array = []
	var bad: Array = []
	for m in ctx.matchups:
		if not m.rolled or _grades_for(String(m.def_slot)).is_empty():
			continue
		if m.role != "block" and m.role != "wr_block" and m.role != "carry" and m.role != "pursuit":
			continue
		if not m.won and m.grade == "BEATEN BADLY":
			dom.append(m)
		elif m.won and m.grade == "DOMINANT WIN":
			bad.append(m)
	if not dom.is_empty():
		var cbase: String = String(ctx.off_call.get("carry", {}).get("slot", "RB"))
		var lane: float = float((ctx.off_align.get(ctx.real_o(cbase), _BASE_SPOT.get(cbase, Vector2.ZERO)) as Vector2).y)
		var spot: Vector2 = Vector2(maxf(y, 0.0), lane)
		var out: Dictionary = _knocked(ctx)
		out.merge(_tied_up(ctx))
		var nearest: String = ""
		var best_d: float = 1.0e9
		for ds in ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R", "S_F", "S_S"]:
			var rs: String = ctx.real_d(ds)
			if out.has(rs):
				continue
			var dp: Vector2 = ctx.def_align.get(rs, _BASE_DEF_SPOT.get(ctx.base_d(rs), Vector2(5.0, 0.0)))
			var dd: float = dp.distance_to(spot)
			if dd < best_d:
				best_d = dd
				nearest = rs
		for m2 in dom:
			if String(m2.def_slot) == nearest:
				var cap: float = float(_grades_for(nearest)["run_cap"])
				if y > cap:
					y = cap
				res.explosive = false
				res.explosive_kind = ""
				return y
		return y
	if not bad.is_empty():
		y = maxf(y, float(_grades_for(String((bad[0] as Matchup).def_slot))["run_floor"]))
	return y


## The route / after-the-catch / block rules for a back (rules.rb_grades) or a wide receiver / tight end (rules.receiver_grades); {} for anyone else.
func _receiver_rules(pos: String) -> Dictionary:
	if pos == "RB":
		return playbook.rules.get("rb_grades", {})
	if pos == "WR" or pos == "TE":
		return playbook.rules.get("receiver_grades", {})
	return {}


## A running back's own carry reps (rules.rb_grades): a dominant win never loses yards or fumbles (a floor of `carry_floor`), a bad
## loss is capped at `carry_cap` yards, has no breakaway and never scores (a normal loss still can). A dominant win has priority.
func _graded_carry_limits(ctx: PlayContext, res: PlayResult, y: float) -> float:
	_carry_dom = false
	var rg: Dictionary = playbook.rules.get("rb_grades", {})
	if rg.is_empty():
		return y
	var dom: bool = false
	var bad: bool = false
	for m in ctx.matchups:
		if m.role != "carry" or not m.rolled or m.off_player == null or m.off_player.pos != "RB":
			continue
		if m.won and m.grade == "DOMINANT WIN":
			dom = true
		elif not m.won and m.grade == "BEATEN BADLY":
			bad = true
	if dom:
		_carry_dom = true
		return maxf(y, float(rg["carry_floor"]))
	if bad:
		res.explosive = false
		res.explosive_kind = ""
		return minf(minf(y, float(rg["carry_cap"])), float(99 - ctx.ball_on))
	return y


## The graded defenders' reps on the targeted receiver: {dom: the defender who won dominantly (a safety over the top has the credit
## before a corner on the receiver), bad: some graded defender was beaten badly}. Only safeties' help reps and corners' coverage reps count.
func _graded_closer(ctx: PlayContext, target: Matchup) -> Dictionary:
	var dom: Matchup = null
	var bad: bool = false
	for gm in ctx.matchups:
		if not gm.rolled or gm.off_slot != target.off_slot or _grades_for(String(gm.def_slot)).is_empty():
			continue
		var help: bool = gm.role == "help"
		if not help and not ((gm == target or gm.role == "route_rep" or gm.role == "route") and (String(gm.def_slot).begins_with("CB") or String(gm.def_slot).begins_with("LB"))):
			continue
		if not gm.won and gm.grade == "BEATEN BADLY":
			if dom == null or (help and dom.role != "help"):
				dom = gm
		elif gm.won and gm.grade == "DOMINANT WIN":
			bad = true
	return {"dom": dom, "bad": bad}


## A graded defender who wins his rep on the target dominantly closes on the ball: it is never a completion, he picks it off
## (his ball skills) or breaks it up.
func _closes(ctx: PlayContext, res: PlayResult, target: Matchup, hm: Matchup, qb: Player, depth: int) -> PlayResult:
	var sg: Dictionary = _grades_for(String(hm.def_slot))
	var s: Player = hm.def_player
	var p: float = clampf(float(sg["int_base"]) + (s.stat("ball_skills") - 70.0) * float(sg["int_slope"]), float(sg["int_min"]), float(sg["int_max"]))
	var over_top: bool = hm.role == "help"
	if rng.randf() < p:
		res.outcome = "interception"
		res.yards = maxi(depth, 0)
		res.return_yards = rng.randi_range(0, 25)
		res.seconds = rng.randi_range(10, 18)
		res.int_by = String(hm.def_slot)
		res.lines.append("INTERCEPTED! %s %s and takes %s's throw to %s." % [s.full_name, "closes over the top" if over_top else "jumps the route", qb.full_name, target.off_player.full_name])
		return res
	res.outcome = "incomplete"
	res.seconds = rng.randi_range(6, 10)
	res.defended_by = String(hm.def_slot)
	res.lines.append("%s %s and breaks up the throw to %s." % [s.full_name, "closes over the top" if over_top else "stays on him", target.off_player.full_name])
	return res


var _carry_dom: bool = false      # a running back's dominant carry rep on this run (no fumble)
var _pursuit_line: String = ""      # the text for the chase that changed this run ("" if none)


func _resolve_run(ctx: PlayContext) -> PlayResult:
	var res := PlayResult.new()
	var play: Dictionary = ctx.off_call
	var defc: Dictionary = ctx.def_call
	var weight_sum: float = 0.0
	var weight_won: float = 0.0
	var carry: Matchup = null
	var olg: Dictionary = playbook.rules.get("ol_grades", {})
	var ol_yards: float = 0.0      # a lineman's dominant block helps the run, a bad loss hurts it (and takes the breakaway away)
	var ol_bad: bool = false
	for m in ctx.matchups:
		m.do_roll(rng)
		if m.role == "block":
			weight_sum += m.weight
			if m.won:
				weight_won += m.weight
			if not olg.is_empty() and OL_SLOTS.has(String(m.off_slot)):
				if m.won and m.grade == "DOMINANT WIN":
					ol_yards += float(olg["run_block_dom"])
				elif not m.won and m.grade == "BEATEN BADLY":
					ol_yards -= float(olg["run_block_bad"])
					ol_bad = true
		elif m.role == "carry":
			carry = m
	if _holding(ctx, res):
		return res

	var wrb: Dictionary = playbook.rules.get("wr_block", {})
	var wr_yards: float = 0.0
	for wm in ctx.matchups:
		if wm.role == "wr_block" and wm.rolled:
			var yd: Dictionary = playbook.matchup_kinds[wm.kind].get("yards", wrb)
			if not yd.is_empty():
				wr_yards += float(yd["won"]) if wm.won else float(yd["lost"])
				if wm.off_player != null and not _receiver_rules(String(wm.off_player.pos)).is_empty():
					var rbg: Dictionary = _receiver_rules(String(wm.off_player.pos))      # a receiver's or back's block: a dominant win helps the run, a bad loss hurts it
					if wm.won and wm.grade == "DOMINANT WIN":
						wr_yards += float(rbg["block_dom"])
					elif not wm.won and wm.grade == "BEATEN BADLY":
						wr_yards -= float(rbg["block_bad"])
	var share: float = weight_won / weight_sum if weight_sum > 0.0 else 0.5
	var cdata: Dictionary = play.get("carry", {})
	var cslot: String = String(cdata.get("slot", "RB"))
	var rb: Player = ctx.off_team.player_at(ctx.real_o(cslot))
	var fx_mean: float = 0.0
	var fx_sd: float = 1.0
	var fx_exp: float = 1.0
	var fx_fumble: float = 0.0
	for gid in ctx.run_fx:
		var rf: Dictionary = ctx.run_fx[gid]
		fx_mean += float(rf.get("mean", 0.0))
		fx_sd *= float(rf.get("sd", 1.0))
		fx_exp *= float(rf.get("exp", 1.0))
		fx_fumble += float(rf.get("fumble", 0.0))
	var rm: Dictionary = playbook.rules.get("run_model", {})      # league calibration of the ordinary run (see data/playbook.json)
	var y: float = float(play["run"]["mean"]) + float(defc.get("run_mod", 0.0)) + fx_mean + float(ctx.fx.get("run", 0.0)) + float(playbook.rules.get("run_shift", 0.0))
	y += (share - 0.5) * 7.0 + rng.randfn(0.0, float(play["run"]["sd"]) * fx_sd * float(rm.get("sd_scale", 1.0))) + wr_yards + ol_yards

	var broke_free: bool = false
	var carry_won: bool = false
	if carry != null:
		if carry.won:
			carry_won = true
			y += 1.0 + (0.8 if carry.grade == "DOMINANT WIN" else 0.0)
			var support: Matchup = _make(ctx, "rb_open" if String(cdata.get("kind", "rb_run")) == "rb_run" else String(cdata.get("kind")), cslot, String(cdata.get("support", defc["run_support"])), "carry",
					"Open field.")
			if support != null:
				support.do_roll(rng)
				ctx.matchups.append(support)
				if support.won:
					y += rng.randf_range(1.0, 3.0)
					broke_free = true
		else:
			y -= 0.8

	y += _pursuit_yards(ctx, y)
	# the second level: a run that gets past it without breaking away is usually tackled there (only part of the extra survives);
	# the breakaway below is how a run turns into a long gain
	var lvl: float = float(rm.get("second_level", 99.0))
	if y > lvl:
		y = lvl + (y - lvl) * float(rm.get("past_level_keep", 1.0))

	# --- explosive overlay: the back wins the first tackle AND the second level, behind a line that wins
	var ex: Dictionary = playbook.explosive.get("run", {})
	if not ex.is_empty() and not ol_bad:
		var p_exp: float = float(ex["base_lost"])
		if carry_won:
			p_exp = float(ex["base_break"]) if broke_free else float(ex["base_carry"])
		var safety: Player = ctx.def_team.player_at(ctx.real_d(String(defc["run_support"])))
		p_exp *= fx_exp * float(play.get("explosive_mult", 1.0))      # (a sneak almost never breaks away)
		p_exp *= 1.0 + 1.2 * (share - 0.5)
		p_exp *= 1.0 + 0.04 * ctx.scheme_adv
		p_exp *= 1.0 + ((rb.stat("mobility") if cslot == "QB" else rb.stat("speed")) - safety.stat("speed")) * 0.01
		if rng.randf() < clampf(p_exp, 0.0, 0.6):
			var big: float = float(ex["min_yards"]) - log(maxf(rng.randf(), 0.02)) * float(ex["tail"])
			if big > y:
				y = big
				res.explosive = true
				res.explosive_kind = "breakaway"

	y = _graded_run_limits(ctx, res, y)
	y = _graded_carry_limits(ctx, res, y)
	res.yards = maxi(roundi(y), -4)
	res.tackler_slot = _run_tackler(ctx, res)
	if not res.explosive:
		_break_tackles(ctx, res, rb, "run", func() -> String: return _run_tackler(ctx, res))
	_add_assists(ctx, res, true, [])
	_credit_dominant_chasers(ctx, res)
	res.carrier_slot = ctx.real_o(cslot)
	res.seconds = rng.randi_range(30, 40)
	res.matchups = ctx.matchups
	if ctx.option_keep:
		res.lines.append("%s reads the end, keeps it on %s %s." % [rb.full_name, String(play["name"]), _gain_text(res.yards)])
	elif cslot == "QB":
		res.lines.append("%s runs it himself on %s %s." % [rb.full_name, String(play["name"]), _gain_text(res.yards)])      # a designed quarterback run
	else:
		res.lines.append("%s takes the handoff on %s %s." % [rb.full_name, String(play["name"]),
				_gain_text(res.yards)])
	if res.explosive:
		res.lines.append("EXPLOSIVE RUN! %s breaks free of the second level and takes off." % rb.full_name)
	elif broke_free and res.yards >= 5:      # (only a run that really got to the second level)
		res.lines.append("He breaks into the second level and makes the safety miss!")
	if share >= 0.8:
		res.lines.append("The offensive line wins across the board.")
	elif share <= 0.3:
		res.lines.append("The front collapses the line of scrimmage.")
	if _pursuit_line != "":
		res.lines.append(_pursuit_line)

	# his tackle choice (strip / wrap) only matters when he is actually in on the tackle
	if ctx.human_slot == "" or not (res.tackler_slot == ctx.human_slot or res.assist_slots.has(ctx.human_slot)):
		for tg in ["lb_tackle", "s_tackle"]:
			if ctx.run_fx.has(tg):
				fx_fumble -= float((ctx.run_fx[tg] as Dictionary).get("fumble", 0.0))
	if not _carry_dom and rng.randf() < clampf(0.022 + fx_fumble, 0.002, 0.08):
		res.lines.append("FUMBLE!")
		if rng.randf() < 0.6:
			res.forced_by = res.tackler_slot   # the tackler (or the first man to the pile) punched it out
			var ff_p: Player = ctx.def_team.player_at(res.forced_by) if res.forced_by != "" else null
			if ff_p != null:
				res.lines.append("%s punches it out!" % ff_p.full_name)
		if rng.randf() < 0.5:
			res.outcome = "fumble_lost"
			res.lines.append("Recovered by the defense!")
			res.return_yards = rng.randi_range(0, 8)
			var rec_pool: Array = [res.tackler_slot]
			rec_pool.append_array(res.assist_slots)
			rec_pool.append(ctx.real_d("LB_M"))
			rec_pool.append(ctx.real_d("S_F"))
			res.recovered_by = String(rec_pool[rng.randi() % rec_pool.size()])
		else:
			res.lines.append("Offense recovers.")
		return res
	res.outcome = "run"
	return res


## Who ends a run: on a stuff, one of the defenders who beat his block (the worst beaten blockers
## first, ties at random); otherwise the man who won the first tackle contest, then the support man.
## Stats and the animation both use this.
func _run_tackler(ctx: PlayContext, res: PlayResult) -> String:
	var knocked: Dictionary = _knocked(ctx)   # on the ground: out of the play altogether
	if res.yards <= 0:
		var worst: int = -1
		var cands: Array = []
		for m in ctx.matchups:
			if m.role == "block" and m.rolled and not m.won and not knocked.has(String(m.def_slot)):
				var sev: int = 2 if m.grade == "BEATEN BADLY" else 1
				if sev > worst:
					worst = sev
					cands = [m]
				elif sev == worst:
					cands.append(m)
		if not cands.is_empty():
			# linemen make most tackles for loss; a linebacker who beats his block gets fewer of them
			var cw: Dictionary = {}
			for cm2 in cands:
				var ds: String = String((cm2 as Matchup).def_slot)
				cw[ds] = float(cw.get(ds, 0.0)) + (0.5 if ds.begins_with("LB") else 1.0)
			return _weighted_slot(cw)
	var tied_up: Dictionary = {}   # defenders engaged with a blocker cannot also make the tackle downfield
	for bm in ctx.matchups:
		# a defender is tied up by a block the offense won (a defender who won his block is free to run the play down)
		if (bm.role == "block" or bm.role == "wr_block") and bm.won:
			tied_up[String(bm.def_slot)] = true
	var seen: int = 0
	for m in ctx.matchups:
		if m.role != "carry":
			continue
		seen += 1
		if not m.won and not tied_up.has(String(m.def_slot)) and not knocked.has(String(m.def_slot)) and rng.randf() < 0.62:
			return String(m.def_slot)   # (often, not always: the pile or a teammate finishes it)
		if seen >= 2:
			break
	if res.touchdown:
		return ""
	# No contest named him: the nearest free defender runs the play down (stats and animation both use this).
	# Defenders who lost their own contest to the runner, or are tied up with a block, are not candidates.
	var beaten: Dictionary = {}
	for cm in ctx.matchups:
		if cm.role == "carry" and cm.won:
			beaten[String(cm.def_slot)] = true
	var bw: Dictionary = _band_weights(res.yards)
	var pool: Dictionary = {}
	for bs in bw:
		var rs: String = ctx.real_d(String(bs))
		# a defender who lost his block rep did not get free of it in time: he cannot make the tackle
		if not beaten.has(rs) and not knocked.has(rs) and not tied_up.has(rs):
			pool[rs] = float(pool.get(rs, 0.0)) + float(bw[bs])
	if pool.is_empty():
		for bs2 in bw:
			var rs2: String = ctx.real_d(String(bs2))
			if not knocked.has(rs2):
				pool[rs2] = float(pool.get(rs2, 0.0)) + float(bw[bs2]) * (_tied_factor(rs2) if tied_up.has(rs2) else 1.0)
	return _weighted_slot(pool)



## Who tends to make a tackle when no contest names him, by how far the play went: linebackers on short
## gains, safeties and corners as the play gets longer.
func _band_weights(yards: int) -> Dictionary:
	if yards >= 10:
		return {"S_F": 2.8, "S_S": 1.6, "CB_L": 1.5, "CB_R": 1.5, "LB_M": 1.5, "LB_L": 0.5, "LB_R": 0.35,
				"DE_L": 0.15, "DE_R": 0.15, "DT_L": 0.1, "DT_R": 0.1}
	if yards >= 4:
		return {"S_S": 0.8, "S_F": 1.0, "CB_L": 0.9, "CB_R": 0.9, "LB_M": 3.8, "LB_L": 0.9, "LB_R": 0.65,
				"DE_L": 0.5, "DE_R": 0.5, "DT_L": 0.5, "DT_R": 0.5}
	return {"LB_M": 4.4, "LB_L": 1.1, "LB_R": 0.8, "S_S": 0.5, "S_F": 0.35, "CB_L": 0.5, "CB_R": 0.5,
			"DE_L": 0.9, "DE_R": 0.9, "DT_L": 0.8, "DT_R": 0.8}


## A defender the offense blocked is not out of the play: linebackers scrape and shed late (the middle
## linebacker most of all), so he is still a candidate at a reduced weight (linemen and others much less).
func _tied_factor(slot_real: String) -> float:
	if slot_real == "LB_M":
		return 0.7
	if slot_real.begins_with("LB"):
		return 0.35
	if slot_real.begins_with("S") or slot_real.begins_with("CB"):
		return 0.3
	return 0.25


## Defenders the offense beat DOMINANTLY on their block: they are on the ground (a gray X in the animation) and cannot
## make or share the tackle. (A block the offense merely won ties a defender up but he can still shed late.)
func _knocked(ctx: PlayContext) -> Dictionary:
	var out: Dictionary = {}
	for bm in ctx.matchups:
		if (bm.role == "block" or bm.role == "wr_block") and bm.rolled and bm.won and bm.grade == "DOMINANT WIN":
			out[String(bm.def_slot)] = true
	for bk in _broken_excl:
		out[String(bk)] = true      # a man whose tackle was just broken is behind the play
	return out


func _tied_up(ctx: PlayContext) -> Dictionary:
	var tied_up: Dictionary = {}
	for bm in ctx.matchups:
		if (bm.role == "block" or bm.role == "wr_block") and bm.won:   # the offense won the block: he is tied up
			tied_up[String(bm.def_slot)] = true
	return tied_up


func _weighted_slot(weights: Dictionary) -> String:
	var total: float = 0.0
	for k in weights:
		total += float(weights[k])
	if total <= 0.0:
		return ""
	var r: float = rng.randf() * total
	for k in weights:
		r -= float(weights[k])
		if r <= 0.0:
			return String(k)
	return String(weights.keys()[weights.size() - 1])


## NFL-style assists: about 22% of tackled plays are shared (more on a stuff or a long gain); then the tackler
## and one partner (rarely two) each get an assist instead of a solo tackle.
func _add_assists(ctx: PlayContext, res: PlayResult, run: bool, exclude: Array, target: Matchup = null) -> void:
	if res.tackler_slot == "" or res.touchdown:
		return
	var p: float = 0.17 + (0.07 if (res.yards <= 1 or res.yards >= 8) else 0.0)
	# the deep help on the target: a safety who had the receiver over the top is the natural second man on a big catch
	var helpers: Array = []
	if not run and target != null:
		for hm in ctx.matchups:
			if hm.role == "help" and hm.off_slot == target.off_slot and hm.def_slot != res.tackler_slot:
				helpers.append(String(hm.def_slot))
		if not helpers.is_empty() and res.yards >= 12:
			p = maxf(p, 0.34)
	if rng.randf() >= p:
		return
	var weights: Dictionary = {}
	var tied: Dictionary = _tied_up(ctx)
	if run:
		for m in ctx.matchups:
			if m.role == "block" and m.rolled and not m.won:   # linemen who beat their blocks join the pile
				weights[String(m.def_slot)] = float(weights.get(String(m.def_slot), 0.0)) + 3.0
	var beaten: Dictionary = {}
	for cm in ctx.matchups:
		if cm.role == "carry" and cm.won:
			beaten[String(cm.def_slot)] = true
	var bwa: Dictionary = _band_weights(res.yards)
	var near_y: float = _catch_y(ctx, target) if (not run and target != null) else 0.0
	for bs in bwa:
		var rs: String = ctx.real_d(String(bs))
		if not beaten.has(rs) and not (run and tied.has(rs)) and (run or target == null or _near(ctx, rs, near_y) > 0.0):
			weights[rs] = float(weights.get(rs, 0.0)) + float(bwa[bs]) * (_tied_factor(rs) if tied.has(rs) else 1.0) * (_near(ctx, rs, near_y) if (not run and target != null) else 1.0)
	if not run and target != null:
		# on a pass the men rushing or covering somebody else are not chasing this catch (a linebacker on the back by the
		# line of scrimmage does not join a tackle forty yards downfield); the deep help is
		for bm in ctx.matchups:
			var bs2: String = String(bm.def_slot)
			if bm.role == "rush" or bm.role == "screen":
				weights.erase(bs2)
			elif (bm.role == "route" or bm.role == "route_rep") and bs2 != String(target.def_slot) and not bool(bm.meta.get("hook", false)):
				weights.erase(bs2)
			elif bm.role == "help" and String(bm.off_slot) != String(target.off_slot):
				weights.erase(bs2)      # a safety who is over the top of ANOTHER receiver is not in on this tackle
		for hs in helpers:
			weights[hs] = float(weights.get(hs, 0.0)) + 1.6 + (1.2 if res.yards >= 20 else 0.0)
		# nobody joins a tackle he could not physically get to: more than a dozen yards from where it happens is out of reach
		var spot: Vector2 = Vector2(float(res.yards), near_y)
		for ws in weights.keys():
			var wp: Vector2 = ctx.def_align.get(String(ws), _BASE_DEF_SPOT.get(ctx.base_d(String(ws)), Vector2(5.0, 0.0)))
			if wp.distance_to(spot) > 12.0:
				weights.erase(ws)
	for kd in _knocked(ctx):
		weights.erase(String(kd))
	weights.erase(res.tackler_slot)
	for ex in exclude:
		weights.erase(String(ex))
	var first: String = _weighted_slot(weights)
	if first == "":
		return
	res.assist_slots.append(first)
	if rng.randf() < 0.2:
		weights.erase(first)
		var second: String = _weighted_slot(weights)
		if second != "":
			res.assist_slots.append(second)


## How far across the field a catch is: the lateral spot where the route ends.
func _catch_y(ctx: PlayContext, target: Matchup) -> float:
	var pt: Vector2 = target.meta.get("pt", Vector2(-99.0, 0.0))
	if pt.x < -90.0:
		pt = _catch_point(ctx, ctx.base_o(String(target.off_slot)), String(target.meta.get("route", "")), float(target.meta.get("depth", 6)))
	return pt.y


## A defender chases a ball carrier only if he is near: the weight of a tackler falls off with the lateral distance between where
## he lines up and where the catch is (a linebacker on the left does not run down a receiver at the right sideline).
func _near(ctx: PlayContext, real_slot: String, catch_y: float) -> float:
	var spot: Vector2 = ctx.def_align.get(real_slot, _BASE_DEF_SPOT.get(ctx.base_d(real_slot), Vector2(5.0, 0.0)))
	return clampf(1.25 - absf(spot.y - catch_y) / 14.0, 0.0, 1.0) if absf(spot.y - catch_y) < 17.0 else 0.0      # (nobody runs down a catch from the far side)


## After a completion: the man who covered the target tackles him, unless the receiver beat him after the catch,
## then the nearest free defender does.
func _completion_tackler(ctx: PlayContext, res: PlayResult, target: Matchup, yac_receiver_won: bool, hook_m: Matchup = null) -> void:
	var tk: String = _completion_pick(ctx, res, target, yac_receiver_won, hook_m)
	res.tackler_slot = tk
	if not res.explosive:
		var recv: Player = target.off_player
		_break_tackles(ctx, res, recv, "catch", func() -> String: return _completion_pick(ctx, res, target, true, null))
		tk = res.tackler_slot
	var skip: Array = [String(target.def_slot)] if (tk != String(target.def_slot) and hook_m == null) else []
	for bk in res.broken:
		skip.append(String(bk))
	_add_assists(ctx, res, false, skip, target)
	_credit_dominant_chasers(ctx, res)


## A completion that ends in a tackle can still come out (rules.rec_fumble): the receiver is hit after the catch and the ball pops loose.
## More often when his after-the-catch rep went badly, when the hook man was on him at the catch, in a crowded window, the longer he
## runs with it, and against a hard-hitting tackler (a linebacker or safety over the middle: a big hit); less with sure hands (a back's
## power too). A dominant break of the tackle never fumbles. The human receiver's catch style and the human tackler's tackle choice
## add their `fumble` fx. Sets res.rec_fumble; the outcome turns to fumble_lost only when the defense recovers.
func _catch_fumble(ctx: PlayContext, res: PlayResult, target: Matchup, recv: Player, cfx: Dictionary, yac_grade: String, hooked: bool,
		crowd: float) -> void:
	var cfg: Dictionary = playbook.rules.get("rec_fumble", {})
	if cfg.is_empty() or not bool(cfg.get("on", true)) or res.tackler_slot == "" or recv == null:
		return
	if ctx.ball_on + res.yards >= 100 or yac_grade == "W:DOMINANT WIN":
		return      # in the end zone (a touchdown), or he ran clean through the tackle
	var tk: Player = ctx.def_team.player_at(res.tackler_slot)
	if tk == null:
		return
	var p: float = float(cfg["p"])
	if yac_grade == "L:BEATEN BADLY":
		p *= float(cfg["yac_bad"])
	elif yac_grade.begins_with("L:"):
		p *= float(cfg["yac_lost"])
	if hooked:
		p *= float(cfg["hook"])
	p *= 1.0 + float(cfg["crowd"]) * crowd
	p *= minf(1.0 + float(cfg["per_yac"]) * float(maxi(res.yac_yards, 0)), float(cfg["yac_max"]))
	p *= 1.0 + float(cfg["per_break"]) * float(res.broken.size())      # every tackle he broke was more contact
	var power: float = clampf((0.6 * tk.stat("tackling") + 0.4 * tk.stat("strength")) / 75.0, 0.7, 1.4)
	p *= power
	var secure: float = recv.stat("hands")
	if recv.pos == "RB" or recv.pos == "FB":
		secure = 0.7 * secure + 0.3 * recv.stat("power")
	p *= clampf(1.0 + (80.0 - secure) * float(cfg["per_hands"]), 0.6, 1.6)
	# a big hit: a linebacker or safety making the tackle over the middle, short or intermediate
	var pt: Vector2 = target.meta.get("pt", Vector2(-99.0, 0.0))
	var big: bool = (res.tackler_slot.begins_with("LB") or res.tackler_slot.begins_with("S_")) and absf(pt.y) <= float(cfg["mid_y"]) \
			and pt.x >= 3.0 and pt.x <= 20.0
	if big:
		p *= float(cfg["big_hit"])
	p += float(cfg.get("choice_scale", 1.0)) * float(cfx.get("fumble", 0.0))
	if ctx.human_slot != "" and res.tackler_slot == ctx.human_slot:
		for tg in ["lb_tackle", "s_tackle"]:
			if ctx.run_fx.has(tg):
				p += float(cfg.get("choice_scale", 1.0)) * float((ctx.run_fx[tg] as Dictionary).get("fumble", 0.0))
	if rng.randf() >= clampf(p, float(cfg["min"]), float(cfg["max"])):
		return
	res.rec_fumble = true
	res.lines.append("FUMBLE!")
	if big:
		res.fumble_hit = res.tackler_slot
		res.lines.append("%s lays the wood on %s after the catch and the ball comes out!" % [tk.full_name, recv.full_name])
	if big or rng.randf() < float(cfg["forced"]):
		res.forced_by = res.tackler_slot
		if not big:
			res.lines.append("%s punches it out!" % tk.full_name)
	if rng.randf() < float(cfg["lost"]):
		res.outcome = "fumble_lost"
		res.lines.append("Recovered by the defense!")
		res.return_yards = rng.randi_range(0, 8)
		var rec_pool: Array = [res.tackler_slot]
		rec_pool.append_array(res.assist_slots)
		rec_pool.append(String(target.def_slot))
		res.recovered_by = String(rec_pool[rng.randi() % rec_pool.size()])
	else:
		res.lines.append("%s recover it." % ctx.off_team.nickname)


## Who makes the tackle after a catch (nobody who already missed one on this play).
func _completion_pick(ctx: PlayContext, res: PlayResult, target: Matchup, yac_receiver_won: bool, hook_m: Matchup = null) -> String:
	var busy: Dictionary = {}
	for m in ctx.matchups:
		if (m.role == "rush" and not bool(m.meta.get("dropping", false))) or m.role == "screen":
			busy[String(m.def_slot)] = true      # (a linebacker dropping into his zone has a nominal rush rep only: he is free to close on the catch)
		elif (m.role == "route" or m.role == "route_rep" or m.role == "help") and m.def_slot != target.def_slot \
				and not bool(m.meta.get("hook", false)):
			busy[String(m.def_slot)] = true   # covering or helping on someone else: he does not leave his man
			# (a linebacker in a hook zone has no man to stay with: he closes on the catch)
	for bx in _broken_excl:
		busy[String(bx)] = true
	var tk: String = String(target.def_slot)
	if yac_receiver_won or busy.has(tk):
		var cw: Dictionary = {}
		var bwc: Dictionary = _band_weights(maxi(res.yards, 4))
		var cy: float = _catch_y(ctx, target)
		for bs in bwc:
			var rs: String = ctx.real_d(String(bs))
			if rs != String(target.def_slot) and not busy.has(rs) and _near(ctx, rs, cy) > 0.0:
				cw[rs] = float(bwc[bs]) * _near(ctx, rs, cy)
		tk = _weighted_slot(cw)
		if tk == "":
			tk = String(target.def_slot)
	if hook_m != null and not yac_receiver_won:
		tk = String(hook_m.def_slot)   # the hook defender who won his rep is the man right there
	var cy2: float = _catch_y(ctx, target)
	if _near(ctx, tk, cy2) <= 0.0 or _broken_excl.has(tk):
		# the man who owns the route is on the far side of the field from where it was caught: whoever lines up near it makes the tackle
		var near_w: Dictionary = {}
		var bwn: Dictionary = _band_weights(maxi(res.yards, 4))
		for bn in bwn:
			var rn: String = ctx.real_d(String(bn))
			var rushing: bool = _broken_excl.has(rn)
			for m3 in ctx.matchups:
				if ((m3.role == "rush" and not bool(m3.meta.get("dropping", false))) or m3.role == "screen") and String(m3.def_slot) == rn:
					rushing = true
			var nf: float = _near(ctx, rn, cy2)
			if not rushing and nf > 0.0:
				near_w[rn] = float(bwn[bn]) * nf
		var alt: String = _weighted_slot(near_w)
		if alt != "":
			tk = alt
	return tk


## The ball carrier (or receiver after the catch) against the man making the tackle: the tackler's tackling against the carrier's
## elusiveness (a back's power too). A broken tackle is a missed tackle for that defender, gains yards, and the next man is the
## tackler (a longer gain brings the safeties and corners in): the same contest, a bit harder for the carrier the second time.
## kind: "run" | "catch". `repick` returns the next tackler (the men who missed are excluded through _broken_excl).
func _break_tackles(ctx: PlayContext, res: PlayResult, carrier: Player, kind: String, repick: Callable) -> void:
	var cfg: Dictionary = playbook.rules.get("tackle_break", {})
	if cfg.is_empty() or carrier == null or res.tackler_slot == "" or res.touchdown:
		return
	var skill: float = carrier.stat("elusiveness")
	if carrier.pos == "QB":
		skill = carrier.stat("mobility")
	elif carrier.pos == "RB" or carrier.pos == "FB":
		skill = skill * (1.0 - float(cfg["power_share"])) + carrier.stat("power") * float(cfg["power_share"])
	var k: Dictionary = cfg[kind]
	var n: int = 0
	while n < int(cfg["max_breaks"]) and res.tackler_slot != "":
		var tk: Player = ctx.def_team.player_at(res.tackler_slot)
		if tk == null:
			break
		var p: float = float(k["base"]) + float(cfg["per_point"]) * (skill - tk.stat("tackling"))
		p *= float((cfg["group"] as Dictionary).get(_tackle_group(res.tackler_slot), 1.0))
		if n > 0:
			p *= float(cfg["second_mult"])
		p = clampf(p, float(cfg["min"]), float(cfg["max"]))
		if rng.randf() >= p:
			break
		var bump: Array = k["bump"] if n == 0 else k["bump2"]
		res.broken.append(res.tackler_slot)
		_broken_excl[res.tackler_slot] = true
		res.lines.append("%s breaks %s's tackle%s." % [carrier.full_name, tk.full_name, " at the line" if (kind == "run" and n == 0 and _tackle_group(res.tackler_slot) == "DL") else ""])
		res.yards += roundi(rng.randf_range(float(bump[0]), float(bump[1])))
		if kind == "catch":
			res.yac_yards = res.yards - res.air_yards
		n += 1
		var nxt: String = String(repick.call())
		if nxt == "" or _broken_excl.has(nxt):
			break
		res.tackler_slot = nxt


## The tackle group of a defensive slot, for the break chance's multiplier.
func _tackle_group(slot: String) -> String:
	if slot.begins_with("DE") or slot.begins_with("DT"):
		return "DL"
	if slot.begins_with("LB"):
		return "LB"
	if slot.begins_with("CB"):
		return "CB"
	return "S"


## A safety or corner who DOMINANTLY won a chase or tackle rep is in on the tackle: a dominant carry / after-the-catch
## contest earns the tackle (the man who had it becomes an assist); a dominant pursuit rep earns at least an assist.
func _credit_dominant_chasers(ctx: PlayContext, res: PlayResult) -> void:
	if res.tackler_slot == "" or res.touchdown:
		return
	var knocked: Dictionary = _knocked(ctx)
	for m in ctx.matchups:
		if not (m.role == "carry" or m.role == "yac" or m.role == "pursuit") or not m.rolled or m.won or m.grade != "BEATEN BADLY":
			continue
		var d: String = String(m.def_slot)
		if _grades_for(d).is_empty() or knocked.has(d) or d == res.tackler_slot:
			continue
		if m.role == "pursuit":
			if not res.assist_slots.has(d) and res.assist_slots.size() < 2:
				res.assist_slots.append(d)
			continue
		var old: String = res.tackler_slot
		res.assist_slots.erase(d)
		res.tackler_slot = d
		if old != "" and not res.assist_slots.has(old) and res.assist_slots.size() < 2:
			res.assist_slots.append(old)


func _resolve_pass(ctx: PlayContext) -> PlayResult:
	var res := PlayResult.new()
	var play: Dictionary = ctx.off_call
	var qb: Player = ctx.off_team.player_at("QB")
	var beaten: int = 0
	var screen_wins: int = 0
	var loser: Matchup = null
	var beaten_ms: Array = []
	for m in ctx.matchups:
		if m.role == "rush" and bool(m.meta.get("dropping", false)):
			m.won = true      # his man is dropping into coverage: no real rush, so the rep is never rolled, graded or counted (and never pressures)
			continue
		if m.role == "rush" or m.role == "screen":
			m.do_roll(rng)
			if m.role == "rush" and not m.won:
				beaten += 1
				beaten_ms.append(m)
				if loser == null:
					loser = m
			elif m.role == "screen" and m.won:
				screen_wins += 1
	if _holding(ctx, res):
		return res

	var pressured: bool = beaten > 0
	res.matchups = ctx.matchups
	# a linebacker or lineman who wins his rush rep dominantly gets home: a sack, else a hurried throw that is never a completion
	var lb_dom: Matchup = null
	for bm0 in beaten_ms:
		if bm0.grade == "BEATEN BADLY" and _is_front(String(bm0.def_slot)) and not _grades_for(String(bm0.def_slot)).is_empty():
			lb_dom = bm0
			break

	# --- sack check
	if pressured:
		var sack_p: float = 0.225 + 0.14 * float(beaten - 1) + float(play.get("sack_risk", 0.0)) + float(ctx.fx.get("sack", 0.0)) + float(playbook.rules.get("sack_shift", 0.0))
		sack_p = clampf(sack_p, 0.03, 0.8)
		sack_p *= 1.0 - (qb.stat("mobility") - 60.0) / 250.0
		if lb_dom != null:
			sack_p = maxf(sack_p, float(_grades_for(String(lb_dom.def_slot)).get("sack_p", 0.6)))
			loser = lb_dom
		if rng.randf() < sack_p:
			var loss: int = rng.randi_range(4, 9)
			res.outcome = "sack"
			res.blame_slot = loser.off_slot
			res.yards = -loss
			res.seconds = rng.randi_range(25, 35)
			res.lines.append("%s beats %s and sacks %s for a loss of %d!" %
					[loser.def_player.full_name, loser.off_player.full_name, qb.full_name, loss])
			if not ctx.dbl.is_empty():
				if String(ctx.dbl.get("leaked", "")) == String(loser.def_slot):
					res.lines.append("He came free where the line doubled %s." % ctx.def_team.player_at(String(ctx.dbl["rusher"])).full_name)
				elif String(ctx.dbl["rusher"]) == String(loser.def_slot):
					res.lines.append("He beat the double team.")
			# about one sack in five is shared between two rushers (half a sack each)
			res.sack_credits = {String(loser.def_slot): 1.0}
			if rng.randf() < 0.2:
				var partners: Array = []
				for bm in beaten_ms:
					if bm.def_slot != loser.def_slot and not partners.has(String(bm.def_slot)):
						partners.append(String(bm.def_slot))
				if not partners.is_empty():
					var partner: String = String(partners[rng.randi() % partners.size()])
					res.sack_credits = {String(loser.def_slot): 0.5, partner: 0.5}
					res.lines.append("The sack is shared with %s." % ctx.def_team.player_at(partner).full_name)
			if rng.randf() < 0.2:
				res.lines.append("FUMBLE!")
				if rng.randf() < 0.6:
					res.forced_by = String(loser.def_slot)
				if rng.randf() < 0.5:
					res.outcome = "fumble_lost"
					res.lines.append("Recovered by the defense!")
					var keys: Array = res.sack_credits.keys()
					res.recovered_by = String(keys[rng.randi() % keys.size()])
			return res

	if lb_dom != null:
		res.outcome = "incomplete"
		res.seconds = rng.randi_range(6, 10)
		res.miss_reason = "hurried"
		res.lines.append("%s comes free on the blitz and gets to %s: the throw is hurried and falls incomplete." % [lb_dom.def_player.full_name, qb.full_name])
		return res

	# --- scramble: he beat the unblocked blitzer, or slipped the pressure, and takes off
	for em in ctx.matchups:
		if em.kind == "qb_escape" and em.rolled and em.won and _scramble_roll(ctx, qb, "escape"):
			return _resolve_scramble(ctx, res, qb, "escape", em)
	if pressured and _scramble_roll(ctx, qb, "pressure"):
		return _resolve_scramble(ctx, res, qb, "pressure", loser)

	# --- read progression
	var routes: Array = []
	for m in ctx.matchups:
		if m.role == "route":
			routes.append(m)
	if routes.is_empty():
		res.outcome = "incomplete"
		res.seconds = 8
		res.lines.append("%s has nobody to throw to and throws it away." % qb.full_name)
		return res

	var fx_int: float = 0.0
	var fx_exp: float = 1.0
	var fx_comp: float = 0.0
	var fx_pi: float = 0.0
	for gid in ctx.run_fx:
		var pf: Dictionary = ctx.run_fx[gid]
		fx_int += float(pf.get("int", 0.0))
		fx_exp *= float(pf.get("exp", 1.0))
		fx_comp += float(pf.get("comp", 0.0))
		fx_pi += float(pf.get("pi", 0.0))
	var allowed: int = maxi(1, routes.size() - beaten)
	# (the human corner is never singled out: the old "picked on" read order and completion bonus were removed 2026-12-23,
	# because the AI corners never had them)
	# a receiver who is wide open (a dominant win on his rep) without being a read: a quarterback with good processing
	# finds him and goes to him second. Any defender can be burned this way, not only the human's.
	if not bool(play.get("screen", false)) and not routes.is_empty():
		var hot: Array = []
		for hm in ctx.matchups:
			if hm.role == "route_rep" and hm.rolled and hm.won and hm.grade == "DOMINANT WIN" and not bool(hm.meta.get("hook", false)) and not bool(hm.meta.get("keyed", false)):
				hot.append(hm)
		var p_find: float = clampf((qb.stat("processing") - 40.0) / 160.0, 0.08, 0.45) * float(playbook.rules.get("open_find_scale", 1.0))
		if not hot.is_empty() and rng.randf() < p_find:
			var hrep: Matchup = hot[rng.randi() % hot.size()]
			var hdep: int = int(hrep.meta.get("depth", 8))
			hrep.role = "route"
			hrep.meta = {"slot": hrep.off_slot, "depth": hdep, "class": "short" if hdep <= 7 else ("medium" if hdep <= 12 else "deep"),
					"yac": 3, "read": false, "route": String(hrep.meta.get("route", "dig")), "window": hrep.meta.get("window", []), "pt": hrep.meta.get("pt", Vector2.ZERO)}
			routes.insert(mini(1, routes.size()), hrep)
	var target: Matchup = null
	var is_open: bool = false
	var last_rolled: Matchup = null
	for i in mini(allowed, routes.size()):
		var rm: Matchup = routes[i]
		if ctx.avoid > 0.0 and ctx.human_slot != "" and rm.def_slot == ctx.human_slot and i + 1 < mini(allowed, routes.size()) \
				and rng.randf() < clampf(0.08 * ctx.avoid, 0.0, 0.4):
			continue   # the quarterback has stopped looking at the corner who keeps winning
		rm.do_roll(rng)
		last_rolled = rm
		if rm.won and i + 1 < mini(allowed, routes.size()):
			# he is open on his rep but defenders are waiting in the window: a quarterback who processes it well looks elsewhere
			var seen: float = minf(float(_window_of(ctx, rm)["crowd"]), 1.5) / 1.5
			if seen > 0.0 and rng.randf() < clampf((qb.stat("processing") - 50.0) / 100.0, 0.05, 0.8) * seen * float(playbook.zone_model.get("see_crowd", 0.5)):
				continue
		if rm.won:
			target = rm
			is_open = true
			break

	if pressured:
		res.lines.append("%s is pressured by %s." % [qb.full_name, loser.def_player.full_name])
		if not ctx.dbl.is_empty():
			if String(ctx.dbl.get("leaked", "")) == String(loser.def_slot):
				res.lines.append("%s comes free where the line doubled %s." % [loser.def_player.full_name, ctx.def_team.player_at(String(ctx.dbl["rusher"])).full_name])
			elif String(ctx.dbl["rusher"]) == String(loser.def_slot):
				res.lines.append("%s beats the double team." % loser.def_player.full_name)

	if target == null and _scramble_roll(ctx, qb, "covered"):
		return _resolve_scramble(ctx, res, qb, "covered", null)      # nobody open: he tucks it and runs before he looks to dump it off
	var cd: Dictionary = playbook.rules.get("check_down", {})
	if target == null and bool(cd.get("enabled", false)) and not bool(play.get("screen", false)):
		# nobody downfield: dump it to a receiver who got open anyway
		var cands: Array = []
		for cm in ctx.matchups:
			if cm.role == "route_rep" and cm.rolled and cm.won:
				cands.append(cm)
		if not cands.is_empty() and rng.randf() < float(cd.get("p", 0.6)):
			target = cands[rng.randi() % cands.size()]
			target.role = "route"
			target.meta = {"slot": target.off_slot, "depth": int(cd.get("depth", 4)), "class": "short", "yac": 2, "read": false, "route": "flat", "window": target.meta.get("window", []), "pt": target.meta.get("pt", Vector2.ZERO)}
			is_open = true
			res.lines.append("Nothing downfield. %s checks down to %s." % [qb.full_name, target.off_player.full_name])
	if target == null:
		var throw_away_p: float = clampf(0.15 + (qb.stat("processing") - 60.0) * 0.012, 0.1, 0.7) * float(playbook.rules.get("throw_away_scale", 1.0))
		if rng.randf() < throw_away_p:
			res.outcome = "incomplete"
			res.seconds = rng.randi_range(6, 10)
			res.lines.append("Nobody is open. %s throws it away." % qb.full_name)
			return res
		target = last_rolled
		res.lines.append("Coverage is tight, but %s forces it to %s." %
				[qb.full_name, target.off_player.full_name])

	var recv: Player = target.off_player
	var defender: Player = target.def_player
	res.target_slot = target.off_slot
	if ctx.double_on != "" and target.off_slot == ctx.real_o(ctx.double_on):
		var dn: Array = []
		for ds in ctx.double_by:
			var dpl: Player = ctx.def_team.player_at(ctx.real_d(String(ds)))
			if dpl != null:
				dn.append(dpl.full_name)
		res.lines.append("%s is doubled: %s on him with %s." % [recv.full_name, defender.full_name, " and ".join(dn)])
	var cls: String = String(target.meta.get("class", "short"))
	var depth: int = int(target.meta.get("depth", 5))
	var depth_pen: float = 0.0
	if cls == "medium":
		depth_pen = 0.03
	elif cls == "deep":
		depth_pen = 0.17
	var qbm: Dictionary = playbook.rules.get("qb_model", {})
	var press_pen: float = 0.08 if pressured else 0.0
	if pressured and not qbm.is_empty():
		# pocket presence: a quarterback who reads it well (processing) and can move (mobility) is hurt less by pressure
		press_pen *= clampf(1.0 - (qb.stat("processing") - 86.0) * float(qbm["pocket_proc"]) - (qb.stat("mobility") - 72.0) * float(qbm["pocket_mob"]), 0.3, 1.8)

	var comp_p: float
	if is_open:
		comp_p = 0.885 + (qb.stat("accuracy") - 80.0) * 0.004 + (recv.stat("hands") - 80.0) * 0.003
		if not qbm.is_empty():
			comp_p += (qb.stat("accuracy") - 82.0) * float(qbm["acc_open"])
	else:
		comp_p = 0.30 + (qb.stat("accuracy") - 80.0) * 0.003 + (recv.stat("hands") - 80.0) * 0.003
		if not qbm.is_empty():
			comp_p += (qb.stat("accuracy") - 82.0) * float(qbm["acc_contested"])
	if not qbm.is_empty():
		# arm strength: it matters the further the ball goes
		comp_p += (qb.stat("power") - 82.0) * (float(qbm["power_deep"]) if cls == "deep" else (float(qbm["power_medium"]) if cls == "medium" else 0.0))
	var help_state: int = 0   # 1: the safety won the deep-help rep on the target; -1: the receiver beat him
	var human_help: bool = false
	var help_slot: String = ""
	for hm in ctx.matchups:
		if hm.role == "help" and hm.rolled and hm.off_slot == target.off_slot:
			help_state = 1 if not hm.won else -1
			help_slot = String(hm.def_slot) if help_state == 1 else ""
			if help_state == 1 and ctx.human_slot != "" and hm.def_slot == ctx.human_slot:
				human_help = true
	# A hook-zone linebacker on the back who is thrown to is the SECOND man on him (the back's own cover man is someone
	# else): if he wins his rep he is right there, so the throw is harder, the catch smaller and he makes the stop.
	var hook_m: Matchup = null
	for hk in ctx.matchups:
		if hk.role == "route_rep" and hk.rolled and bool(hk.meta.get("hook", false)) and hk.off_slot == target.off_slot and hk.def_slot != target.def_slot:
			hook_m = hk
			break
	if hook_m == null and bool(play.get("screen", false)):
		# a screen: a defender who beat his screen block dominantly is not fooled, and is the one who closes on the back
		for sm in ctx.matchups:
			if sm.role == "screen" and sm.rolled and not sm.won and sm.grade == "BEATEN BADLY" and sm.def_slot != target.def_slot:
				hook_m = sm
				break
	var hook_state: int = 0   # 1: the hook / screen defender won his rep, -1: the back beat him
	if hook_m != null:
		hook_state = 1 if not hook_m.won else -1
	var human_hook: bool = hook_state == 1 and ctx.human_slot != "" and hook_m.def_slot == ctx.human_slot
	var human_def: bool = (ctx.human_slot != "" and target.def_slot == ctx.human_slot) or human_help or human_hook
	# defenders waiting in the window (zone men whose zone the throw also lands in, and the help safety who won his rep): a throw
	# into traffic is harder to complete and, when it fails, more likely picked off
	var zmod: Dictionary = playbook.zone_model
	var win: Dictionary = _window_of(ctx, target, help_slot)
	var crowd: float = float(win["crowd"])
	if not (win["list"] as Array).is_empty():
		res.crowd = float(win["int_crowd"])
		for wv in win["list"]:
			res.window_slots.append(String(wv["slot"]))
	if human_def:
		comp_p += fx_comp
	var cfx: Dictionary = ctx.catch_fx if String(ctx.catch_fx.get("slot", "")) == target.off_slot else {}
	if not cfx.is_empty():
		comp_p += float(cfx.get("comp_open" if is_open else "comp_tight", 0.0))
	if ctx.trust_slot == target.off_slot:
		comp_p += ctx.trust * 0.012   # the QB trusts his guy: a catchable ball, a tighter window
	comp_p -= ctx.rattle * 0.01   # a rattled quarterback is a little less accurate
	# deep help: a safety who wins his rep on the target doubles him (the catch itself gets harder, deep throws most);
	# one who loses it leaves the corner on an island
	if help_state == 1:
		comp_p -= 0.10 * (1.4 if cls == "deep" else 1.0)
	elif help_state == -1:
		comp_p += 0.03
	if hook_state == 1:
		comp_p -= 0.10 if hook_m.grade == "BEATEN BADLY" else 0.05   # (the grade is the offense's: beaten badly = he won dominantly)
	elif hook_state == -1:
		comp_p += 0.02
	var floor_p: float = 0.05
	if crowd > 0.0 and not bool(play.get("screen", false)):
		var dbl_crowd: float = float(win["dbl_crowd"])
		var pen_w: float = (crowd - dbl_crowd) * float(zmod.get("window_comp_pen", 0.0)) + dbl_crowd * float(zmod.get("double_comp_pen", 0.0))
		comp_p -= minf(pen_w, float(zmod.get("window_comp_pen_max", 0.0)) + (float(zmod.get("double_comp_pen_extra", 0.0)) if dbl_crowd > 0.0 else 0.0))
		# the perfect throw and the amazing catch: rare, but better players pull it off more often
		floor_p = maxf(0.05, float(zmod.get("window_floor", 0.05)) + maxf(0.0, qb.stat("accuracy") - 85.0) * 0.002 + maxf(0.0, recv.stat("hands") - 85.0) * 0.002)
	var comp_shift: float = float(playbook.rules.get("screen_comp_shift" if bool(play.get("screen", false)) else "pass_comp_shift", 0.0))   # (screens have their own calibration)
	comp_p = clampf(comp_p - press_pen - depth_pen + comp_shift, floor_p, 0.97)

	# Graded wins: a receiver who beat his man dominantly is wide open (an easier catch), one who merely won is open but contested
	# (the defender is in the picture: a harder catch and a chance of a breakup).
	var pos_shift: float = float((playbook.rules.get("comp_pos_shift", {}) as Dictionary).get(recv.pos, 0.0))   # wide receivers are the hardest catches, backs the easiest
	if is_open and not bool(play.get("screen", false)):
		if target.grade == "DOMINANT WIN":
			comp_p += float(playbook.rules.get("win_grade_dominant", 0.0))
		elif target.grade == "WIN":
			comp_p += float(playbook.rules.get("win_grade_contested", 0.0))
		comp_p += pos_shift
		comp_p = clampf(comp_p, floor_p, 0.98)
	elif bool(play.get("screen", false)) and pos_shift > 0.0:
		comp_p = clampf(comp_p + pos_shift, 0.05, 0.98)   # a screen to a back is as catchable as any other throw to a back
	# graded defenders on the target (rules.safety_grades / corner_grades): a dominant win never completes, a bad loss always does
	var gc: Dictionary = _graded_closer(ctx, target)
	if gc["dom"] != null:
		return _closes(ctx, res, target, gc["dom"], qb, depth)
	var help_bad: bool = bool(gc["bad"])
	# a running back who wins his route dominantly is always open and always makes the catch (no breakup, no interception)
	var rb_open: bool = is_open and target.off_player != null and target.grade == "DOMINANT WIN" and not _receiver_rules(String(target.off_player.pos)).is_empty()
	help_bad = help_bad or rb_open
	var completes: bool = help_bad or rng.randf() < comp_p
	var hit_by: String = ""
	if completes and not help_bad:
		var hpt: Vector2 = target.meta.get("pt", Vector2(-99.0, 0.0))
		if hpt.x < -90.0:
			hpt = _catch_point(ctx, String(target.off_slot), String(target.meta.get("route", "")), float(depth))
		hit_by = _big_hit(ctx, target, win, help_slot, pressured, is_open, qb, recv, hpt)
		if hit_by != "":
			completes = false
	if _opi_roll(ctx, target, cls):
		# 10 yards from the line, replay the down: a catch is wiped out. On a throw that falls incomplete on 3rd or 4th down the
		# defense declines it (the down is worth more than ten yards) and the play stands.
		if completes or ctx.down <= 2:
			var ores := PlayResult.new()
			ores.outcome = "penalty"
			ores.yards = -10
			ores.seconds = 8
			ores.penalty_slot = target.off_slot
			ores.penalty_kind = "opi"
			ores.pi_caught = completes
			ores.air_yards = depth
			ores.target_slot = target.off_slot
			ores.matchups = ctx.matchups
			ores.lines.append_array(res.lines)
			ores.lines.append("%s throws for %s, who %s %s %s." % [qb.full_name, recv.full_name,
					"pushes off" if target.won else "shoves", defender.full_name,
					"at the break" if target.won else "to get open"])
			ores.lines.append("FLAG! Offensive pass interference on #%d %s. %s10-yard penalty, replay the down." % [recv.number, recv.full_name,
					"The catch is wiped out. " if completes else ""])
			return ores
		res.lines.append("Flag on %s for offensive pass interference, but the defense declines it: the down is worth more." % recv.full_name)
	if completes:
		var air: float = float(depth)
		if depth >= 8:
			air += rng.randfn(0.0, 2.2)
		var yac: float = float(target.meta.get("yac", 3))
		if bool(play.get("screen", false)):
			yac += float(screen_wins) * 2.6
		var yac_won: bool = false
		var yac_dom: bool = false      # a safety's dominant tackle after the catch: nothing after the catch, no breakaway
		var yac_gain: float = 0.0      # ... and a bad loss: a fixed extra gain
		var yac_floor: float = 0.0     # a running back's dominant win after the catch: at least this many yards
		var yac_grade: String = ""     # the receiver's after-the-catch rep, for the fumble roll ("" when he had none)
		if is_open:
			yac += (recv.stat("elusiveness") - 70.0) * 0.05
			var ym: Matchup = _make(ctx, "yac", target.off_slot, target.def_slot, "yac", "After the catch.")
			if ym != null:
				ym.do_roll(rng)
				ctx.matchups.append(ym)
				yac_won = ym.won
				yac_grade = ("W:" if ym.won else "L:") + String(ym.grade)
				yac += rng.randf_range(1.0, 3.0) if ym.won else -1.0
				var ycfg: Dictionary = _grades_for(String(ym.def_slot))
				if not ycfg.is_empty():
					if not ym.won and ym.grade == "BEATEN BADLY":
						yac_dom = true
					elif ym.won and ym.grade == "DOMINANT WIN":
						yac_gain = float(ycfg["yac_gain"])
						if not _receiver_rules(String(recv.pos)).is_empty():
							yac_floor = float(_receiver_rules(String(recv.pos))["yac_floor"])      # a receiver's dominant break of the tackle: at least this many after the catch
		else:
			yac = 0.5
		yac += float(cfx.get("yac", 0.0))
		if hook_state == 1:
			yac -= 1.5 if hook_m.grade == "BEATEN BADLY" else 0.8   # the second man is on him as soon as he catches it
		for sp in ctx.matchups:      # a linebacker spying the back / reading the quarterback: his rep is the tackle on the catch
			if sp.role == "pursuit" and sp.rolled and _is_front(String(sp.def_slot)) and not _grades_for(String(sp.def_slot)).is_empty():
				if not sp.won and sp.grade == "BEATEN BADLY":
					yac_dom = true
				elif sp.won and sp.grade == "DOMINANT WIN" and not yac_dom:
					yac_gain = maxf(yac_gain, float(_grades_for(String(sp.def_slot))["yac_gain"]))
		yac = 0.0 if yac_dom else maxf(yac + yac_gain, yac_floor)
		var total: float = (air + maxf(yac, 0.0)) * (1.0 if bool(play.get("screen", false)) else float(playbook.rules.get("pass_yards_scale", 1.0)))
		var olgs: Dictionary = playbook.rules.get("ol_grades", {})
		if bool(play.get("screen", false)) and not olgs.is_empty():
			for sm in ctx.matchups:      # the linemen out in front of a screen: a dominant block gains yards, a bad loss costs them
				if sm.role == "screen" and sm.rolled and OL_SLOTS.has(String(sm.off_slot)):
					if sm.won and sm.grade == "DOMINANT WIN":
						total += float(olgs["screen_dom"])
					elif not sm.won and sm.grade == "BEATEN BADLY":
						total -= float(olgs["screen_bad"])
		total *= float((playbook.rules.get("pass_yards_pos_scale", {}) as Dictionary).get(recv.pos, 1.0))   # a back or tight end gains more after the catch than a checkdown depth alone gives
		var air_final: float = air

		# --- explosive overlay: beats his man on a deeper route, or breaks tackles after the catch
		var xp: Dictionary = playbook.explosive.get("pass", {})
		if not xp.is_empty() and not yac_dom:
			var p_exp: float = float(xp["screen"]) if bool(play.get("screen", false)) else float(xp.get(cls, 0.05))
			if is_open:
				p_exp *= 1.5 if target.grade == "DOMINANT WIN" else 1.0
			else:
				p_exp *= 0.15
			p_exp *= clampf(1.0 + (recv.stat("speed") - defender.stat("speed")) * 0.012, 0.6, 1.5)
			p_exp *= 1.0 + 0.035 * ctx.scheme_adv
			p_exp *= float(cfx.get("exp", 1.0))
			if human_def:
				p_exp *= fx_exp
			# the deep-help rep: a safety who wins it makes the big play harder, one who loses it makes it easier
			p_exp *= 0.82 if help_state == 1 else (1.1 if help_state == -1 else 1.0)
			if hook_state == 1:
				p_exp *= 0.75
			if cls == "deep":
				p_exp *= clampf(1.0 - 0.05 * ctx.hesitate, 0.6, 1.3)
			if yac_won:
				p_exp *= 1.4
			if rng.randf() < clampf(p_exp, 0.0, 0.7):
				var big: float = float(xp["min_yards"]) - log(maxf(rng.randf(), 0.02)) * float(xp["tail"])
				if big > total:
					total = big
					res.explosive = true
					if cls == "deep" or air >= 14.0:
						res.explosive_kind = "deep"
						air_final = total * rng.randf_range(0.62, 0.9)
					else:
						res.explosive_kind = "yac"
						air_final = minf(air, total)

		res.outcome = "complete"
		res.yards = roundi(total)
		res.air_yards = roundi(air_final)
		res.yac_yards = res.yards - res.air_yards
		_completion_tackler(ctx, res, target, yac_won, hook_m if hook_state == 1 else null)
		res.seconds = rng.randi_range(20, 30)
		var how: String = ("open" if hook_state == 1 else "wide open") if is_open else "in tight coverage"
		res.lines.append("%s completes it to %s %s (%s on %s) %s." %
				[qb.full_name, recv.full_name, how, String(play["name"]),
				defender.full_name, _gain_text(res.yards)])
		if hook_state == 1:
			res.lines.append("%s was in the area and closes on the catch." % hook_m.def_player.full_name)
		if res.explosive:
			if res.explosive_kind == "deep":
				res.lines.append("EXPLOSIVE PLAY! %s beats %s over the top." % [recv.full_name, defender.full_name])
			else:
				res.lines.append("EXPLOSIVE PLAY! %s breaks free after the catch." % recv.full_name)
		if not is_open:
			# he held on through the contact: the flag comes out, but the offense takes the catch (declined, not charged)
			var decl_slot: String = _dpi_roll(ctx, target, help_slot, cls, human_def, fx_pi, float(_pi_model().get("declined_mult", 0.5)))
			if decl_slot != "":
				res.lines.append("Flag on %s for pass interference, but %s held on: the offense declines it." % [ctx.def_team.player_at(decl_slot).full_name, recv.full_name])
		_catch_fumble(ctx, res, target, recv, cfx, yac_grade, hook_state == 1, crowd)
		return res

	# --- incomplete or intercepted
	if hit_by != "":
		res.outcome = "incomplete"
		res.seconds = rng.randi_range(6, 10)
		res.big_hit = hit_by
		res.defended_by = hit_by
		var hitter: Player = ctx.def_team.player_at(hit_by)
		res.lines.append("%s lays the wood on %s over the middle! The ball is knocked loose before he can hold it: incomplete." % [hitter.full_name, recv.full_name])
		return res
	var dpi_slot: String = _dpi_roll(ctx, target, help_slot, cls, human_def, fx_pi, 1.0)
	if dpi_slot != "":
		# an NFL spot foul: the ball goes to where it was thrown, with no cap (on the 1 when the foul is in the end zone), and a first down
		var pres := PlayResult.new()
		pres.outcome = "penalty"
		var spot: int = depth
		if cls == "deep" and target.won:      # he got behind his man: the ball was thrown to where he was going, further than the break
			spot += rng.randi_range(0, int(_pi_model().get("deep_extra", 0)))
		pres.yards = clampi(spot, 1, maxi(99 - ctx.ball_on, 1))
		pres.seconds = 8
		pres.penalty_def = dpi_slot
		pres.penalty_kind = "pi"
		pres.air_yards = depth      # (where the receiver was going: the animation draws the throw there)
		pres.target_slot = res.target_slot
		pres.matchups = ctx.matchups
		pres.lines.append_array(res.lines)
		var fouler: Player = ctx.def_team.player_at(dpi_slot)
		var spot_txt: String = "Spot foul in the end zone: ball on the 1" if ctx.ball_on + spot >= 100 else "Spot foul, %d yards" % pres.yards
		pres.lines.append("%s throws for %s, and %s %s him before the ball arrives." % [qb.full_name, recv.full_name, fouler.full_name,
				"grabs" if dpi_slot == target.def_slot else "crashes into"])
		pres.lines.append("FLAG! Defensive pass interference on #%d %s. %s and an automatic first down." % [fouler.number, fouler.full_name, spot_txt])
		return pres
	var int_p: float = 0.07 if is_open else 0.125
	int_p += 0.05 if pressured else 0.0
	int_p += float(cfx.get("int", 0.0)) + ctx.rattle * 0.004
	if human_def:
		int_p += fx_int
	if help_state == 1:
		int_p += 0.012
	if cls == "deep":
		int_p += ctx.hesitate * 0.006
	int_p += (defender.stat("ball_skills") - 70.0) * 0.0015
	int_p -= (qb.stat("processing") - 80.0) * 0.001
	if not qbm.is_empty() and cls == "deep":
		int_p -= (qb.stat("power") - 82.0) * float(qbm["power_deep_int"])
	if is_open:
		int_p *= float(playbook.rules.get("int_dominant_mult", 1.0)) if target.grade == "DOMINANT WIN" else float(playbook.rules.get("int_contested_mult", 1.0))
	int_p *= 1.0 + float(zmod.get("window_int_boost", 0.0)) * float(win["int_crowd"])
	int_p = clampf(int_p * float(playbook.rules.get("int_scale", 1.0)), 0.01, 0.30)
	if rng.randf() < int_p:
		res.outcome = "interception"
		res.yards = maxi(depth, 0)
		res.return_yards = rng.randi_range(0, 25)
		res.seconds = rng.randi_range(10, 18)
		# whoever is best placed takes it: the man on the receiver or a defender waiting in the window (better hands win it more)
		var pick_k: float = float(zmod.get("int_pick_skill", 22.0))
		var picker: String = String(target.def_slot)
		var pool: Array = [{"slot": picker, "w": exp((defender.stat("ball_skills") - 70.0) / pick_k)}]
		var pool_sum: float = float(pool[0]["w"])
		for wv in win["list"]:
			var wp2: Player = ctx.def_team.player_at(String(wv["slot"]))
			var ww: float = float(wv["w"]) * exp((wp2.stat("ball_skills") - 70.0) / pick_k)
			pool.append({"slot": String(wv["slot"]), "w": ww})
			pool_sum += ww
		var roll_pick: float = rng.randf() * pool_sum
		for pv in pool:
			roll_pick -= float(pv["w"])
			if roll_pick <= 0.0:
				picker = String(pv["slot"])
				break
		res.int_by = picker
		if picker == String(target.def_slot) and is_open:
			# the receiver won his rep: the throw, not the coverage, gave it away (no rng here: the narration must not shift the sim)
			if cls == "deep":
				res.lines.append("INTERCEPTED! %s had a step on %s, but %s's throw hangs and %s recovers to pick it off." % [recv.full_name, defender.full_name, qb.full_name, defender.full_name])
			else:
				res.lines.append("INTERCEPTED! %s gets open, but %s's throw sails behind him and %s, trailing the play, picks it off." % [recv.full_name, qb.full_name, defender.full_name])
		elif picker == String(target.def_slot):
			res.lines.append("INTERCEPTED! %s jumps the route and picks off %s." % [defender.full_name, qb.full_name])
		else:
			var pk: Player = ctx.def_team.player_at(picker)
			res.lines.append("INTERCEPTED! %s was waiting in the window: he takes %s's throw to %s." % [pk.full_name, qb.full_name, recv.full_name])
		return res

	res.outcome = "incomplete"
	res.seconds = rng.randi_range(6, 10)
	# A pass defensed is credited only to a defender who actually won his rep (or the second man who did): a receiver who
	# beat his man and was missed by the quarterback is not a breakup.
	var credited: String = ""
	if not target.won:
		credited = String(target.def_slot)
	elif target.grade == "WIN" and rng.randf() < _breakup_chance(ctx.def_team.player_at(String(target.def_slot))):
		credited = String(target.def_slot)    # a contested catch he got a hand in on (better ball skills, more often)
	else:
		for hm2 in ctx.matchups:
			# the second man (deep help, hook) gets the breakup when he clearly won his own rep; a lesser win still gives him a
			# chance by his ball skills (he tracks the throw and sticks an arm out even while running backwards)
			if hm2.role == "help" and hm2.rolled and not hm2.won and hm2.off_slot == target.off_slot:
				if hm2.grade == "BEATEN BADLY" or rng.randf() < _help_breakup_chance(ctx.def_team.player_at(String(hm2.def_slot))):
					credited = String(hm2.def_slot)
		if credited == "" and hook_state == 1 and hook_m != null and (hook_m.grade == "BEATEN BADLY" or (not hook_m.won and rng.randf() < _help_breakup_chance(hook_m.def_player))):
			credited = String(hook_m.def_slot)
	if credited != "" and not _can_reach_ball(ctx, credited, target):
		# nobody gets a breakup for a ball he could not have been near (a back's check-down, a screen, a far-side safety): the man
		# who was on the receiver gets the credit if he was in reach (he got a hand on it), otherwise nobody does
		credited = String(target.def_slot) if (String(target.def_slot) != credited and _can_reach_ball(ctx, String(target.def_slot), target)) else ""
	res.defended_by = credited
	if credited != "":
		# a receiver who won his rep (an ordinary win) and still did not catch it: the defender got a hand in
		var hand: String = " gets a hand on it and" if target.won and credited == String(target.def_slot) else ""
		res.lines.append("%s's pass to %s falls incomplete: %s%s breaks it up." % [qb.full_name, recv.full_name, (ctx.def_team.player_at(credited) as Player).full_name, hand])
	else:
		res.miss_reason = _miss_reason(qb, recv, pressured)
		match res.miss_reason:
			"hurried":
				res.lines.append("%s is hurried and the throw to %s sails incomplete." % [qb.full_name, recv.full_name])
			"dropped":
				res.lines.append("%s puts it on %s, but he drops it." % [qb.full_name, recv.full_name])
			"overthrown":
				res.lines.append("%s overthrows %s. Incomplete." % [qb.full_name, recv.full_name])
			"underthrown":
				res.lines.append("%s underthrows %s. Incomplete." % [qb.full_name, recv.full_name])
			_:
				res.lines.append("%s throws wide of %s. Incomplete." % [qb.full_name, recv.full_name])
	return res


## Chance the man on the receiver gets a hand in on a contested catch: rules.breakup_p, moved by his ball skills.
func _breakup_chance(d: Player) -> float:
	var r: Dictionary = playbook.rules
	return clampf(float(r.get("breakup_p", 0.0)) + (d.stat("ball_skills") - 70.0) * float(r.get("breakup_per_ball", 0.0)), 0.1, 0.9)


## Chance a second man (deep help, hook) who won his own rep still gets to the ball: rules.help_breakup_p plus his ball skills.
func _help_breakup_chance(d: Player) -> float:
	var r: Dictionary = playbook.rules
	return clampf(float(r.get("help_breakup_p", 0.0)) + (d.stat("ball_skills") - 70.0) * float(r.get("help_breakup_per_ball", 0.0)), 0.0, 0.6)


# ------------------------------------------------------ scrambles

## A defender reading the quarterback on a pass (a spy): a chase rep on a dropback by a man who is not rushing.
func _spy_reps(ctx: PlayContext) -> Array:
	var out: Array = []
	for m in ctx.matchups:
		if m.role == "pursuit" and m.kind == "dl_pursuit":
			out.append(m)
	return out


## Does the quarterback take off on this snap? `trigger`: "pressure" | "covered" | "escape" (rules.scramble).
func _scramble_roll(ctx: PlayContext, qb: Player, trigger: String) -> bool:
	var sc: Dictionary = playbook.rules.get("scramble", {})
	if sc.is_empty() or not bool(sc.get("enabled", true)) or bool(ctx.off_call.get("screen", false)):
		return false
	var p: float = float((sc["p"] as Dictionary).get(trigger, 0.0)) * (1.0 + (qb.stat("mobility") - float(sc["mob_center"])) * float(sc["mob_slope"]))
	for gid in ctx.run_fx:
		p *= float((ctx.run_fx[gid] as Dictionary).get("scramble", 1.0))      # a human end who stays home to keep contain
	if not _spy_reps(ctx).is_empty():
		p *= float(sc.get("spy_p", 1.0))
	return rng.randf() < clampf(p, float(sc["p_min"]), float(sc["p_max"]))


## The quarterback runs it himself. `by`: the rep that set it up (the beaten blocker's rusher on pressure, the blitzer he made miss
## on an escape; null when nobody was open). A run on the books: outcome "run", carrier the quarterback, never a fumble. A slide or a
## sideline exit has no broken tackles (he gives himself up).
func _resolve_scramble(ctx: PlayContext, res: PlayResult, qb: Player, trigger: String, by: Matchup) -> PlayResult:
	var sc: Dictionary = playbook.rules["scramble"]
	var mob: float = qb.stat("mobility")
	var rushers: Dictionary = {}      # real slots of the men coming after him: they are behind the play once he is out of the pocket
	for m in ctx.matchups:
		if (m.role == "rush" and not bool(m.meta.get("dropping", false))) or m.kind == "dl_free_rush":
			rushers[String(m.def_slot)] = true
	if trigger == "escape" and by != null:
		rushers[String(by.def_slot)] = false      # the blitzer he made miss: on the ground behind the play
	var y: float = float(sc["mean"]) + (mob - float(sc["mob_center"])) * float(sc["mob_yards"]) + rng.randfn(0.0, float(sc["sd"]))
	if trigger == "pressure":
		y += float(sc["pressure_yards"])
	if String(ctx.def_call.get("coverage", "zone")) == "man":
		y += float(sc["man_yards"])
	y += float(rushers.size() - 4) * float(sc["rusher_yards"])

	# the spy: the man reading the quarterback is the first one in his way
	var spy: Matchup = null
	for sm in _spy_reps(ctx):
		if not sm.rolled or rushers.has(String(sm.def_slot)):
			continue
		if spy == null or (spy.won and not sm.won):
			spy = sm
	var tackler: String = ""
	var spy_line: String = ""
	var open: bool = false
	if spy != null and not spy.won:
		y = minf(y, float(sc["spy_cap_dom"]) if spy.grade == "BEATEN BADLY" else float(sc["spy_cap"]))
		tackler = String(spy.def_slot)
		spy_line = "%s was spying him and is right there." % spy.def_player.full_name
		res.scramble_spy = String(spy.def_slot)
	else:
		if spy != null and spy.grade == "DOMINANT WIN":
			y += float(sc["spy_beat"])
			spy_line = "He makes %s, the spy, miss." % spy.def_player.full_name
			res.scramble_spy = String(spy.def_slot)
			res.scramble_spy_beaten = true
		var excl: Dictionary = rushers.duplicate()
		if spy != null:
			excl[String(spy.def_slot)] = true      # the spy he beat is behind him
		tackler = _scramble_tackler(ctx, y, excl)
		if tackler != "":
			var tm: Matchup = _make(ctx, "qb_run", "QB", ctx.base_d(tackler), "carry", "Scramble: find a lane and get what you can.")
			if tm != null:
				tm.do_roll(rng)
				ctx.matchups.append(tm)
				if tm.won:
					open = true
					y += rng.randf_range(float(sc["open_gain"][0]), float(sc["open_gain"][1]))
				else:
					y += float(sc["lost_tackle"])

	# a breakaway: he wins the first man and outruns the deep safety
	var bk: Dictionary = sc.get("breakaway", {})
	if open and not bk.is_empty():
		var deep: Player = ctx.def_team.player_at(ctx.real_d("S_F"))
		var p_exp: float = float(bk["base"]) * (1.0 + float(bk["speed_slope"]) * (mob - (deep.stat("speed") if deep != null else 70.0)))
		if rng.randf() < clampf(p_exp, 0.0, 0.4):
			var big: float = float(bk["min_yards"]) - log(maxf(rng.randf(), 0.02)) * float(bk["tail"])
			if big > y:
				y = big
				res.explosive = true
				res.explosive_kind = "breakaway"

	res.yards = maxi(roundi(y), int(sc["min_yards"]))
	var slide: bool = false
	var sideline: bool = false
	if not res.explosive and res.yards >= int(sc["slide"]["from"]) and rng.randf() < float(sc["slide"]["p"]):
		slide = true
	elif not res.explosive and rng.randf() < float(sc["sideline_p"]):
		sideline = true
	var at: int = res.lines.size()
	res.tackler_slot = tackler      # (on a slide: the man who closed and touched him down)
	if not slide and not sideline and not res.explosive:
		var repick: Callable = func() -> String: return _scramble_tackler(ctx, float(res.yards), rushers)      # (_broken_excl keeps out the men who missed)
		_break_tackles(ctx, res, qb, "run", repick)
	_add_assists(ctx, res, true, rushers.keys() if res.yards > 2 else rushers.keys().filter(func(k): return rushers[k] == false))
	_credit_dominant_chasers(ctx, res)
	res.outcome = "run"
	res.scramble = true
	res.scramble_kind = trigger
	res.scramble_by = String(by.def_slot) if by != null else ""
	res.carrier_slot = ctx.real_o("QB")
	res.seconds = rng.randi_range(6, 10) if sideline else rng.randi_range(30, 38)
	res.matchups = ctx.matchups
	var main: String
	match trigger:
		"escape":
			main = "%s makes the unblocked %s miss and takes off %s." % [qb.full_name, by.def_player.full_name if by != null else "blitzer", _gain_text(res.yards)]
		"pressure":
			main = "%s is pressured by %s, escapes the pocket and scrambles %s." % [qb.full_name, by.def_player.full_name if by != null else "the rush", _gain_text(res.yards)]
		_:
			main = "Nobody is open. %s tucks it and scrambles %s." % [qb.full_name, _gain_text(res.yards)]
	res.lines.insert(at, main)
	if spy_line != "":
		res.lines.insert(at + 1, spy_line)
	if res.explosive:
		res.lines.append("EXPLOSIVE RUN! %s is out of the pocket and gone." % qb.full_name)
	elif slide:
		res.lines.append("He slides before the hit.")
	elif sideline:
		res.lines.append("He gets out of bounds.")
	return res


## Who runs a scrambling quarterback down (a real slot, "" if nobody can): the free defenders by how far he got, never a man in `excl`
## (the rushers he left behind, the spy he beat, a man who already missed). On a short one a rusher can still get him.
func _scramble_tackler(ctx: PlayContext, y: float, excl: Dictionary) -> String:
	var bw: Dictionary = _band_weights(roundi(y))
	var man: bool = String(ctx.def_call.get("coverage", "zone")) == "man"
	var covering: Dictionary = {}
	for m in ctx.matchups:
		if m.role == "route" or m.role == "route_rep" or m.role == "help":
			covering[String(m.def_slot)] = true
	var pool: Dictionary = {}
	for bs in bw:
		var rs: String = ctx.real_d(String(bs))
		if _broken_excl.has(rs):
			continue
		var w: float = float(bw[bs])
		if excl.has(rs):
			if y > 2.0 or bool(excl[rs]) == false:
				continue      # (false: the blitzer he made miss on an escape, never the man who gets him)
			w *= 0.5      # a short scramble: the rusher he slipped turns and gets him
		elif man and covering.has(rs):
			w *= 0.5      # in man his back is turned, running with his receiver
		pool[rs] = float(pool.get(rs, 0.0)) + w
	return _weighted_slot(pool)


## Why a pass the defense did not break up fell incomplete: pressure on the quarterback, a drop (worse hands drop more),
## or an inaccurate throw (worse accuracy misses more, long or short or wide).
func _miss_reason(qb: Player, recv: Player, pressured: bool) -> String:
	if pressured and rng.randf() < 0.55:
		return "hurried"
	var drop_p: float = clampf(0.26 - (recv.stat("hands") - 70.0) * 0.011, 0.04, 0.45)
	if rng.randf() < drop_p:
		return "dropped"
	var r: float = rng.randf()
	if r < 0.38:
		return "overthrown"
	if r < 0.68:
		return "underthrown"
	return "wide"
