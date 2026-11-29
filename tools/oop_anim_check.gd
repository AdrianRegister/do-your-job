extends SceneTree
## Animations of players working out of position (a free safety at corner, a corner at safety, a linebacker at safety...): the
## defender's track must not cross the field, close a huge gap to his man or teleport. Compares each swap with the natural player in
## the same slot, over every pass play and call.
## godot --headless --path . --script res://tools/oop_anim_check.gd -- [reps per play and call, default 2]

const SWAPS: Array = [
	# [slot the user fills, slot his natural position plays from]
	["CB_L", "S_F"], ["CB_R", "S_S"], ["CB_R", "S_F"], ["CB3", "S_F"], ["CB4", "S_S"],
	["S_F", "CB_L"], ["S_S", "CB_R"], ["LB_M", "S_S"], ["LB_R", "S_F"], ["LB_L", "CB_R"], ["S_S", "LB_R"], ["S_F", "LB_M"],
	["DE_L", "LB_L"], ["DT_R", "DE_R"],
]
const MAX_SPAN: float = 26.0       # yards sideline to sideline a defender may cover in one play
const MAX_GAP: float = 16.0        # yards between a man defender at the snap and the man he is assigned
const MAX_SPEED: float = 12.5

var issues: Dictionary = {}


func _flag(scn: String, cat: String, ex: String) -> void:
	var key: String = "%s | %s" % [scn, cat]
	if not issues.has(key):
		issues[key] = {"n": 0, "ex": []}
	issues[key]["n"] += 1
	if (issues[key]["ex"] as Array).size() < 12:
		issues[key]["ex"].append(ex)


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var reps: int = int(a[0]) if a.size() > 0 else 2
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var kc: Team = teams["KC"]
	var phi: Team = teams["PHI"]
	var passes: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass":
			passes.append(String(o))
	passes.sort()
	var calls: Array = pb.defense.keys()
	calls.sort()
	var totals: Dictionary = {}
	var only_natural: bool = a.size() > 1 and a[1] == "natural"
	for sw in ([["", ""]] if only_natural else [["", ""]] + SWAPS):
		var dst: String = String(sw[0])
		var src: String = String(sw[1])
		var scn: String = "natural defense" if dst == "" else "%s at %s" % [kc.players[src].pos + " " + src, dst]
		var p_in: Player = null
		var p_out: Player = null
		if dst != "":
			p_in = kc.players[src]
			p_out = kc.players.get(dst)
			if p_out == null:
				p_out = kc.bench[0]
			kc.players[dst] = p_in
			p_in.slot = dst
			kc.players[src] = p_out
			p_out.slot = src
		var grp: String = "CB"
		if src.begins_with("S_"):
			grp = "S"
		elif src.begins_with("LB"):
			grp = "LB"
		elif src.begins_with("D"):
			grp = "DL"
		var role: PlayerRole = RoleRegistry.create(grp, kc, dst if dst != "" else "CB_L")
		role.me = p_in if p_in != null else kc.players["CB_L"]
		var n: int = 0
		for o in passes:
			for d in calls:
				for r in reps:
					var pers: String = String((pb.offense[o].get("personnel", ["11"]) as Array)[randi() % (pb.offense[o].get("personnel", ["11"]) as Array).size()])
					var forms: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
					var form: String = String(forms[randi() % forms.size()]) if not forms.is_empty() else "ace"
					var pkgs: Array = ["base", "nickel", "dime"]
					var pkg: String = String(pkgs[randi() % pkgs.size()])
					if pers == "13" or pers == "22":
						pkg = "base"
					var ctx: PlayContext = gs.resolver.build_context(phi, kc, pb.offense[o], pb.defense[d], 0.0, pers, pkg, 0.0, form)
					ctx.ball_on = 40
					var res: PlayResult = gs.execute(ctx)
					var anim: Dictionary = PlayAnimator.build(ctx, res, role)
					n += 1
					_audit(scn, String(o), String(d), pkg, ctx, res, anim)
		totals[scn] = n
		if dst != "":
			kc.players[src] = p_in
			p_in.slot = src
			kc.players[dst] = p_out
			p_out.slot = dst
	var keys: Array = issues.keys()
	keys.sort()
	print("audited %s" % str(totals))
	if keys.is_empty():
		print("NO ISSUES")
	for k in keys:
		print("[%d] %s" % [issues[k]["n"], k])
		for e in issues[k]["ex"]:
			print("      e.g. ", e)
	quit(0)


func _audit(scn: String, o: String, d: String, pkg: String, ctx: PlayContext, res: PlayResult, anim: Dictionary) -> void:
	var dur: float = float(anim["duration"])
	var tag: String = "%s vs %s [%s %d] %s" % [o, d, res.outcome, res.yards, pkg]
	for key in anim["tracks"]:
		var k: String = String(key)
		if not k.begins_with("d:"):
			continue
		var tr: Array = anim["tracks"][key]
		if tr.size() < 2:
			continue
		var ymin: float = 1e9
		var ymax: float = -1e9
		for i in tr.size():
			var y: float = (tr[i][1] as Vector2).y
			ymin = minf(ymin, y)
			ymax = maxf(ymax, y)
			if i > 0:
				var dt: float = (float(tr[i][0]) - float(tr[i - 1][0])) * dur
				var dd: float = (tr[i][1] as Vector2).distance_to(tr[i - 1][1])
				if dt > 0.0 and dd / dt > MAX_SPEED:
					var trs: String = ""
					for kf in tr:
						trs += " %.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y]
					_flag(scn, "teleport", "%s %s %.0f yd/s tackler %s dur %.1f track%s" % [tag, k, dd / dt, res.tackler_slot, dur, trs.substr(0, 330)])
		if ymax - ymin > MAX_SPAN and not String(k).begins_with("d:DE") and not String(k).begins_with("d:DT"):
			var trc: String = ""
			for kf2 in tr:
				trc += " %.2f:(%.1f,%.1f)" % [kf2[0], kf2[1].x, kf2[1].y]
			var mine: Array = []
			for m0 in ctx.matchups:
				if "d:" + String(m0.def_slot) == k and (m0.role == "route" or m0.role == "route_rep" or m0.role == "help"):
					mine.append("%s %s" % [m0.role, m0.off_slot])
			_flag(scn, "crosses the field", "%s %s span %.0f yds, tackler %s, jobs %s, track%s" % [tag, k, ymax - ymin, res.tackler_slot, str(mine), trc.substr(0, 330)])
	# the gap to the man he is assigned at the snap (man coverage)
	if String(ctx.def_call.get("coverage", "")) == "man":
		for m in ctx.matchups:
			if m.role != "route" and m.role != "route_rep":
				continue
			var dk: String = "d:" + String(m.def_slot)
			var ok_: String = "o:" + String(m.off_slot)
			if not (anim["tracks"] as Dictionary).has(dk) or not (anim["tracks"] as Dictionary).has(ok_):
				continue
			var gap: float = ((anim["tracks"][dk][0][1]) as Vector2).distance_to(anim["tracks"][ok_][0][1])
			if gap > MAX_GAP and not bool(m.meta.get("keyed", false)):
				_flag(scn, "man gap at the snap", "%s %s on %s: %.0f yds" % [tag, m.def_slot, m.off_slot, gap])
