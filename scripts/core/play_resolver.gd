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
	if String(ctx.off_call["type"]) == "run":
		_apply_option(ctx)
		_build_run(ctx)
		_add_free_dl(ctx, true)
	else:
		_build_pass(ctx)
		_add_free_dl(ctx, false)
	_apply_motion_fx(ctx)
	return ctx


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
		var real_o0: String = ctx.real_o(String(base_o))
		var spot0: Vector2 = ctx.off_align.get(real_o0, _BASE_SPOT.get(String(base_o), Vector2(-0.8, 0.0)))
		var cur: Vector2 = ctx.def_align.get(real_d0, _BASE_DEF_SPOT.get(base_d, Vector2(5.0, 0.0)))
		if absf(cur.y - spot0.y) <= 9.0:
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


const _BASE_DEF_SPOT := {"DE_L": Vector2(1.5, -5.5), "DT_L": Vector2(1.2, -1.8), "DT_R": Vector2(1.2, 1.8), "DE_R": Vector2(1.5, 5.5),
		"LB_L": Vector2(4.5, -6.0), "LB_M": Vector2(4.5, 0.0), "LB_R": Vector2(4.5, 6.0), "CB_L": Vector2(6.5, -21.5), "CB_R": Vector2(6.5, 21.5),
		"S_F": Vector2(13.0, 0.0), "S_S": Vector2(8.0, 12.0)}


## Can this back / tight end get to a blitzer who comes in at lateral spot `blitz_y` (a blocker only slides about 9 yards)?
func _near_blitz(ctx: PlayContext, blocker: String, blitz_y: float) -> bool:
	var real: String = ctx.real_o(blocker)
	var y: float = float((ctx.off_align.get(real, _BASE_SPOT.get(blocker, Vector2.ZERO)) as Vector2).y)
	return absf(y - blitz_y) <= 9.5


const _BASE_SPOT := {"WR1": Vector2(-0.5, -21.0), "WR2": Vector2(-0.5, 21.0), "WR3": Vector2(-0.8, 12.0), "TE": Vector2(0.0, 6.75), "RB": Vector2(-7.0, 0.0)}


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
	m.def_weights = kd["def"]
	m.edge = float(kd.get("edge", 0.0))
	m.max_p = float(kd.get("max_p", Matchup.MAX_P))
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
	_add(ctx, _make(ctx, String(cdata.get("kind", "rb_run")), cslot, String(cdata.get("free", defc["run_free"])), "carry",
			("Take the handoff, read the blocks and hit the hole." if cslot == "RB" else
			("Keep it: the end crashed on the back, so run it yourself." if cslot == "QB" else "Take the jet handoff at full speed and get to the edge."))))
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
		# deep help: over the top of the deepest read (the free safety) or the next one down (the strong safety)
		var cands: Array = []
		for rd in ctx.off_call.get("reads", []):
			var base_r: String = String(rd["slot"])
			if ctx.real_o(base_r) == "FB" or not ctx.def_call.get("cover_map", {}).has(base_r):
				continue
			cands.append({"slot": base_r, "depth": float(rd.get("depth", 5))})
		cands.sort_custom(func(a, b): return float(a["depth"]) > float(b["depth"]))
		if cands.is_empty():
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Read the quarterback and take away the throw."))
			continue
		var pick: Dictionary = cands[0] if (s == "S_F" or cands.size() == 1) else cands[1]
		_add(ctx, _make(ctx, "s_deep_help", String(pick["slot"]), s, "help", "Deep help: stay over the top of your receiver."))
	# a corner the call took off his receiver (a corner blitz, a rotation) still has a rep
	for s in ["CB_L", "CB_R"]:
		if not ctx.matchups_for_defense_slot(ctx.real_d(s)).is_empty():
			continue
		if run:
			_add(ctx, _make(ctx, "dl_pursuit", String(ctx.off_call.get("carry", {}).get("slot", "RB")), s, "pursuit", "Nobody is on you: run the ball carrier down."))
		else:
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Read the quarterback and stay home: take away the throw."))
	for s in ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R"]:
		var is_lb: bool = s.begins_with("LB")
		var mine: Array = ctx.matchups_for_defense_slot(ctx.real_d(s))
		if is_lb and not run:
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
		elif is_lb:
			_add(ctx, _make(ctx, "dl_pursuit", "RB", s, "pursuit", "Read the quarterback and spy the back: stay home in your zone."))
		else:
			_add(ctx, _make(ctx, "dl_free_rush", "QB", s, "pursuit", "Nobody blocks you: get to the quarterback."))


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
		for slot in scripted:
			var b: Dictionary = scripted[slot]
			var target: String = String(b.get("target", "front"))
			var d_slot: String = _pair_def(defc, String(slot), target, true)
			if d_slot == "":
				continue
			var is_screen: bool = String(b["kind"]) == "screen_block"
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
			_add(ctx, _make(ctx, "pass_block", String(slot), String(pr["def"]), "rush",
					txt, pro_bonus, dmod + rush_mod))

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
		var rm: Matchup = _make(ctx, rkind, rslot, String(cover_map[rslot]), "route", "", rb_bonus, dm)
		if rm != null:
			rm.meta = rd
		_add(ctx, rm)

	# Every eligible receiver gets a route rep, even when he is not a read on this play. They are
	# rolled and recorded (so a WR/TE/RB role always has a rep) but do not change who gets the ball
	# or the result yet: see docs/position_plan.md.
	var rep_kind: String = "route_zone" if is_zone else "route_man"
	for rep_slot in ["WR1", "WR2", "WR3", "TE", "RB"]:
		if read_slots.has(rep_slot) or busy.has(rep_slot) or not cover_map.has(rep_slot) or ctx.real_o(rep_slot) == "FB":
			continue
		var rep: Matchup = _make(ctx, rep_kind, rep_slot, String(cover_map[rep_slot]), "route_rep", "",
				rb_bonus, float(depth_mod.get("medium", 0.0)) - def_pen)
		if rep != null:
			rep.meta = {"slot": rep_slot, "depth": 10, "class": "medium", "yac": 3, "read": false}
			var dr: Dictionary = playbook.rules.get("decoy_routes", {})
			var rt: String = ""
			var concept_dr: Dictionary = play.get("decoys", {})   # what this concept has its other receivers run
			if concept_dr.has(rep_slot):
				rt = String(concept_dr[rep_slot])
			elif dr.has(rep_slot):
				var opts: Array = dr[rep_slot]
				rt = String(opts[rng.randi() % opts.size()])
			if rt != "":
				rep.meta["route"] = rt
				rep.meta["depth"] = int(playbook.rules.get("route_depth", {}).get(rt, 10))
		_add(ctx, rep)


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
func read_defense(ctx: PlayContext, center: Player) -> void:
	ctx.reads[PROT_READ] = ChoiceBook.shared().make_look(PROT_READ, ctx, center, rng)   # a disguised call shows another look


## An AI center acts on his (possibly mistaken) read of the defense.
func ai_protection(ctx: PlayContext, center: Player) -> String:
	read_defense(ctx, center)
	return ChoiceBook.shared().best_option(PROT_READ, String(ctx.reads[PROT_READ]["shown"]))


# --------------------------------------------------------------- resolving

func resolve(ctx: PlayContext) -> PlayResult:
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
			res.matchups = ctx.matchups
			return true
	return false


func _gain_text(y: int) -> String:
	if y > 0:
		return "for %d yard%s" % [y, "" if y == 1 else "s"]
	if y < 0:
		return "for a loss of %d" % -y
	return "for no gain"


func _resolve_run(ctx: PlayContext) -> PlayResult:
	var res := PlayResult.new()
	var play: Dictionary = ctx.off_call
	var defc: Dictionary = ctx.def_call
	var weight_sum: float = 0.0
	var weight_won: float = 0.0
	var carry: Matchup = null
	for m in ctx.matchups:
		m.do_roll(rng)
		if m.role == "block":
			weight_sum += m.weight
			if m.won:
				weight_won += m.weight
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
	var y: float = float(play["run"]["mean"]) + float(defc.get("run_mod", 0.0)) + fx_mean + float(ctx.fx.get("run", 0.0))
	y += (share - 0.5) * 7.0 + rng.randfn(0.0, float(play["run"]["sd"]) * fx_sd) + wr_yards

	var broke_free: bool = false
	var carry_won: bool = false
	if carry != null:
		if carry.won:
			carry_won = true
			y += 1.0 + (0.8 if carry.grade == "DOMINANT WIN" else 0.0)
			var support: Matchup = _make(ctx, String(cdata.get("kind", "rb_run")), cslot, String(cdata.get("support", defc["run_support"])), "carry",
					"Open field.")
			if support != null:
				support.do_roll(rng)
				ctx.matchups.append(support)
				if support.won:
					y += rng.randf_range(1.0, 3.0)
					broke_free = true
		else:
			y -= 0.8

	# --- explosive overlay: the back wins the first tackle AND the second level, behind a line that wins
	var ex: Dictionary = playbook.explosive.get("run", {})
	if not ex.is_empty():
		var p_exp: float = float(ex["base_lost"])
		if carry_won:
			p_exp = float(ex["base_break"]) if broke_free else float(ex["base_carry"])
		var safety: Player = ctx.def_team.player_at(ctx.real_d(String(defc["run_support"])))
		p_exp *= fx_exp
		p_exp *= 1.0 + 1.2 * (share - 0.5)
		p_exp *= 1.0 + 0.04 * ctx.scheme_adv
		p_exp *= 1.0 + ((rb.stat("mobility") if cslot == "QB" else rb.stat("speed")) - safety.stat("speed")) * 0.01
		if rng.randf() < clampf(p_exp, 0.0, 0.6):
			var big: float = float(ex["min_yards"]) - log(maxf(rng.randf(), 0.02)) * float(ex["tail"])
			if big > y:
				y = big
				res.explosive = true
				res.explosive_kind = "breakaway"

	res.yards = maxi(roundi(y), -4)
	res.tackler_slot = _run_tackler(ctx, res)
	_add_assists(ctx, res, true, [])
	res.carrier_slot = ctx.real_o(cslot)
	res.seconds = rng.randi_range(30, 40)
	res.matchups = ctx.matchups
	if ctx.option_keep:
		res.lines.append("%s reads the end, keeps it on %s %s." % [rb.full_name, String(play["name"]), _gain_text(res.yards)])
	else:
		res.lines.append("%s takes the handoff on %s %s." % [rb.full_name, String(play["name"]),
				_gain_text(res.yards)])
	if res.explosive:
		res.lines.append("EXPLOSIVE RUN! %s breaks free of the second level and takes off." % rb.full_name)
	elif broke_free:
		res.lines.append("He breaks into the second level and makes the safety miss!")
	if share >= 0.8:
		res.lines.append("The offensive line wins across the board.")
	elif share <= 0.3:
		res.lines.append("The front collapses the line of scrimmage.")

	if rng.randf() < clampf(0.022 + fx_fumble, 0.002, 0.08):
		res.lines.append("FUMBLE!")
		if rng.randf() < 0.6:
			res.forced_by = res.tackler_slot   # the tackler (or the first man to the pile) punched it out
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
		if not beaten.has(rs) and not knocked.has(rs):
			pool[rs] = float(pool.get(rs, 0.0)) + float(bw[bs]) * (_tied_factor(rs) if tied_up.has(rs) else 1.0)
	if pool.is_empty():
		for bs2 in bw:
			var rs2: String = ctx.real_d(String(bs2))
			if not knocked.has(rs2):
				pool[rs2] = float(pool.get(rs2, 0.0)) + float(bw[bs2])
	return _weighted_slot(pool)



## Who tends to make a tackle when no contest names him, by how far the play went: linebackers on short
## gains, safeties and corners as the play gets longer.
func _band_weights(yards: int) -> Dictionary:
	if yards >= 10:
		return {"S_F": 3.6, "S_S": 1.6, "CB_L": 1.5, "CB_R": 1.5, "LB_M": 1.2, "LB_L": 0.5, "LB_R": 0.35,
				"DE_L": 0.15, "DE_R": 0.15, "DT_L": 0.1, "DT_R": 0.1}
	if yards >= 4:
		return {"S_S": 0.8, "S_F": 1.5, "CB_L": 0.9, "CB_R": 0.9, "LB_M": 3.0, "LB_L": 1.15, "LB_R": 0.65,
				"DE_L": 0.5, "DE_R": 0.5, "DT_L": 0.5, "DT_R": 0.5}
	return {"LB_M": 3.8, "LB_L": 1.5, "LB_R": 0.8, "S_S": 0.5, "S_F": 0.5, "CB_L": 0.5, "CB_R": 0.5,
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
	for bs in bwa:
		var rs: String = ctx.real_d(String(bs))
		if not beaten.has(rs):
			weights[rs] = float(weights.get(rs, 0.0)) + float(bwa[bs]) * (_tied_factor(rs) if tied.has(rs) else 1.0)
	if not run and target != null:
		# on a pass the men rushing or covering somebody else are not chasing this catch (a linebacker on the back by the
		# line of scrimmage does not join a tackle forty yards downfield); the deep help is
		for bm in ctx.matchups:
			var bs2: String = String(bm.def_slot)
			if bm.role == "rush" or bm.role == "screen":
				weights.erase(bs2)
			elif (bm.role == "route" or bm.role == "route_rep") and bs2 != String(target.def_slot) and not bool(bm.meta.get("hook", false)):
				weights.erase(bs2)
		for hs in helpers:
			weights[hs] = float(weights.get(hs, 0.0)) + 1.6 + (1.2 if res.yards >= 20 else 0.0)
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


## After a completion: the man who covered the target tackles him, unless the receiver beat him after the catch,
## then the nearest free defender does.
func _completion_tackler(ctx: PlayContext, res: PlayResult, target: Matchup, yac_receiver_won: bool, hook_m: Matchup = null) -> void:
	var busy: Dictionary = {}
	for m in ctx.matchups:
		if m.role == "rush" or m.role == "screen":
			busy[String(m.def_slot)] = true
		elif (m.role == "route" or m.role == "route_rep" or m.role == "help") and m.def_slot != target.def_slot 				and not bool(m.meta.get("hook", false)):
			busy[String(m.def_slot)] = true   # covering or helping on someone else: he does not leave his man
			# (a linebacker in a hook zone has no man to stay with: he closes on the catch)
	var tk: String = String(target.def_slot)
	if yac_receiver_won or busy.has(tk):
		var cw: Dictionary = {}
		var bwc: Dictionary = _band_weights(maxi(res.yards, 4))
		for bs in bwc:
			var rs: String = ctx.real_d(String(bs))
			if rs != String(target.def_slot) and not busy.has(rs):
				cw[rs] = float(bwc[bs])
		tk = _weighted_slot(cw)
		if tk == "":
			tk = String(target.def_slot)
	if hook_m != null and not yac_receiver_won:
		tk = String(hook_m.def_slot)   # the hook defender who won his rep is the man right there
	res.tackler_slot = tk
	var skip: Array = [String(target.def_slot)] if (tk != String(target.def_slot) and hook_m == null) else []
	_add_assists(ctx, res, false, skip, target)


func _resolve_pass(ctx: PlayContext) -> PlayResult:
	var res := PlayResult.new()
	var play: Dictionary = ctx.off_call
	var qb: Player = ctx.off_team.player_at("QB")
	var beaten: int = 0
	var screen_wins: int = 0
	var loser: Matchup = null
	var beaten_ms: Array = []
	for m in ctx.matchups:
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

	# --- sack check
	if pressured:
		var sack_p: float = 0.225 + 0.14 * float(beaten - 1) + float(play.get("sack_risk", 0.0)) + float(ctx.fx.get("sack", 0.0)) + float(playbook.rules.get("sack_shift", 0.0))
		sack_p = clampf(sack_p, 0.03, 0.8)
		sack_p *= 1.0 - (qb.stat("mobility") - 60.0) / 250.0
		if rng.randf() < sack_p:
			var loss: int = rng.randi_range(4, 9)
			res.outcome = "sack"
			res.blame_slot = loser.off_slot
			res.yards = -loss
			res.seconds = rng.randi_range(25, 35)
			res.lines.append("%s beats %s and sacks %s for a loss of %d!" %
					[loser.def_player.full_name, loser.off_player.full_name, qb.full_name, loss])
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
	# a corner who keeps losing gets picked on: the quarterback looks his way first
	var picked_on: bool = false
	if ctx.avoid < 0.0 and ctx.human_slot != "" and not routes.is_empty():
		var hi: int = -1
		for ri in routes.size():
			if (routes[ri] as Matchup).def_slot == ctx.human_slot:
				hi = ri
				break
		var p_pick: float = clampf(0.2 * -ctx.avoid, 0.0, 0.6)
		if hi > 0 and rng.randf() < p_pick:
			routes.push_front(routes.pop_at(hi))
			picked_on = true
		elif hi < 0 and rng.randf() < p_pick:
			# the man he covers is not a read on this play, but he beat him: the quarterback finds him anyway
			for cm in ctx.matchups:
				if cm.role == "route_rep" and cm.def_slot == ctx.human_slot and cm.rolled and cm.won:
					var dep: int = int(cm.meta.get("depth", 8))
					cm.role = "route"
					cm.meta = {"slot": cm.off_slot, "depth": dep, "class": "short" if dep <= 7 else ("medium" if dep <= 12 else "deep"),
							"yac": 3, "read": false, "route": String(cm.meta.get("route", "dig"))}
					routes.push_front(cm)
					picked_on = true
					break
	# a receiver who is wide open (a dominant win on his rep) without being a read: a quarterback with good processing
	# finds him and goes to him second. Any defender can be burned this way, not only the human's.
	if not picked_on and not bool(play.get("screen", false)) and not routes.is_empty():
		var hot: Array = []
		for hm in ctx.matchups:
			if hm.role == "route_rep" and hm.rolled and hm.won and hm.grade == "DOMINANT WIN" and not bool(hm.meta.get("hook", false)):
				hot.append(hm)
		var p_find: float = clampf((qb.stat("processing") - 40.0) / 160.0, 0.08, 0.45) * float(playbook.rules.get("open_find_scale", 1.0))
		if not hot.is_empty() and rng.randf() < p_find:
			var hrep: Matchup = hot[rng.randi() % hot.size()]
			var hdep: int = int(hrep.meta.get("depth", 8))
			hrep.role = "route"
			hrep.meta = {"slot": hrep.off_slot, "depth": hdep, "class": "short" if hdep <= 7 else ("medium" if hdep <= 12 else "deep"),
					"yac": 3, "read": false, "route": String(hrep.meta.get("route", "dig"))}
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
		if rm.won:
			target = rm
			is_open = true
			break

	if pressured:
		res.lines.append("%s is pressured by %s." % [qb.full_name, loser.def_player.full_name])
	if picked_on and target != null and target.def_slot == ctx.human_slot:
		res.lines.append("%s has seen enough: he goes right at you." % qb.full_name)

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
			target.meta = {"slot": target.off_slot, "depth": int(cd.get("depth", 4)), "class": "short", "yac": 2, "read": false, "route": "flat"}
			is_open = true
			res.lines.append("Nothing downfield. %s checks down to %s." % [qb.full_name, target.off_player.full_name])
	if target == null:
		var throw_away_p: float = clampf(0.15 + (qb.stat("processing") - 60.0) * 0.012, 0.1, 0.7)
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
	var cls: String = String(target.meta.get("class", "short"))
	var depth: int = int(target.meta.get("depth", 5))
	var depth_pen: float = 0.0
	if cls == "medium":
		depth_pen = 0.03
	elif cls == "deep":
		depth_pen = 0.17
	var press_pen: float = 0.08 if pressured else 0.0

	var comp_p: float
	if is_open:
		comp_p = 0.885 + (qb.stat("accuracy") - 80.0) * 0.004 + (recv.stat("hands") - 80.0) * 0.003
	else:
		comp_p = 0.30 + (qb.stat("accuracy") - 80.0) * 0.003 + (recv.stat("hands") - 80.0) * 0.003
	var help_state: int = 0   # 1: the safety won the deep-help rep on the target; -1: the receiver beat him
	var human_help: bool = false
	for hm in ctx.matchups:
		if hm.role == "help" and hm.rolled and hm.off_slot == target.off_slot:
			help_state = 1 if not hm.won else -1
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
	if human_def:
		comp_p += fx_comp
		if ctx.avoid < 0.0:
			comp_p += -ctx.avoid * 0.012   # the quarterback has found the weak spot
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
	comp_p = clampf(comp_p - press_pen - depth_pen + (0.0 if bool(play.get("screen", false)) else float(playbook.rules.get("pass_comp_shift", 0.0))), 0.05, 0.97)

	if rng.randf() < comp_p:
		var air: float = float(depth)
		if depth >= 8:
			air += rng.randfn(0.0, 2.2)
		var yac: float = float(target.meta.get("yac", 3))
		if bool(play.get("screen", false)):
			yac += float(screen_wins) * 2.6
		var yac_won: bool = false
		if is_open:
			yac += (recv.stat("elusiveness") - 70.0) * 0.05
			var ym: Matchup = _make(ctx, "yac", target.off_slot, target.def_slot, "yac", "After the catch.")
			if ym != null:
				ym.do_roll(rng)
				ctx.matchups.append(ym)
				yac_won = ym.won
				yac += rng.randf_range(1.0, 3.0) if ym.won else -1.0
		else:
			yac = 0.5
		yac += float(cfx.get("yac", 0.0))
		if hook_state == 1:
			yac -= 1.5 if hook_m.grade == "BEATEN BADLY" else 0.8   # the second man is on him as soon as he catches it
		var total: float = (air + maxf(yac, 0.0)) * (1.0 if bool(play.get("screen", false)) else float(playbook.rules.get("pass_yards_scale", 1.0)))
		var air_final: float = air

		# --- explosive overlay: beats his man on a deeper route, or breaks tackles after the catch
		var xp: Dictionary = playbook.explosive.get("pass", {})
		if not xp.is_empty():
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
		return res

	# --- incomplete or intercepted
	if human_def and fx_pi > 0.0 and rng.randf() < fx_pi:
		var pres := PlayResult.new()
		pres.outcome = "penalty"
		pres.yards = clampi(depth, 5, 25)
		pres.seconds = 8
		pres.penalty_def = ctx.human_slot
		pres.penalty_kind = "pi"
		pres.target_slot = res.target_slot
		pres.matchups = ctx.matchups
		pres.lines.append("FLAG! Defensive pass interference on %s. %d yards and an automatic first down." % [defender.full_name, pres.yards])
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
	int_p = clampf(int_p, 0.01, 0.30)
	if rng.randf() < int_p:
		res.outcome = "interception"
		res.yards = maxi(depth, 0)
		res.return_yards = rng.randi_range(0, 25)
		res.seconds = rng.randi_range(10, 18)
		res.lines.append("INTERCEPTED! %s jumps the route and picks off %s." %
				[defender.full_name, qb.full_name])
		return res

	res.outcome = "incomplete"
	res.seconds = rng.randi_range(6, 10)
	res.lines.append("%s's pass to %s falls incomplete." % [qb.full_name, recv.full_name])
	return res
