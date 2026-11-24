extends SceneTree
## For every offense play x defense call: which field slots have NO matchup (no rep) on that snap?
## godot --headless --path . --script res://tools/involvement_check.gd
## A position is only playable once it has a rep on (nearly) every snap it is on the field.

const OFF_SLOTS := ["LT", "LG", "C", "RG", "RT", "TE", "WR1", "WR2", "WR3", "RB"]   # QB is not a playable position
const DEF_SLOTS := ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R", "S_F", "S_S"]


func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var miss_run: Dictionary = {}
	var miss_pass: Dictionary = {}
	var n_run: int = 0
	var n_pass: int = 0
	var combos: int = 0
	for o in pb.offense:
		var is_run: bool = String(pb.offense[o]["type"]) == "run"
		for pers in pb.offense[o].get("personnel", ["11"]):
			var forms: Array = Coordinator.formation_table(pb, pb.offense[o], String(pers), {}).keys()
			if forms.is_empty():
				forms = ["ace"]
			for form in forms:
				for pkg in ["base", "nickel", "dime"]:
					if (pers == "13" or pers == "22") and pkg != "base":
						continue
					for d in pb.defense:
						for fr in pb.fronts:
							if String(fr).begins_with("_") or not (pb.fronts[fr].get("packages", ["base"]) as Array).has(pkg):
								continue
							var mids: Array = [""]
							mids.append_array(pb.motions.keys().filter(func(k): return not String(k).begins_with("_")))
							var mo: String = String(mids[combos % mids.size()])   # every motion type shows up across the combinations
							var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, String(pers), pkg, 0.0, String(form), String(fr), mo)
							combos += 1
							if is_run:
								n_run += 1
							else:
								n_pass += 1
							for s in OFF_SLOTS:
								var rs: String = ctx.real_o(s)
								if rs == "FB":
									continue   # the fullback is not a playable position
								if ctx.matchups_for_offense_slot(rs).is_empty():
									_bump(miss_run if is_run else miss_pass, s, "%s/%s/%s/%s/%s vs %s" % [o, form, pers, pkg, fr, d])
							for s in DEF_SLOTS:
								var rd: String = ctx.real_d(s)
								if ctx.matchups_for_defense_slot(rd).is_empty():
									_bump(miss_run if is_run else miss_pass, s, "%s/%s/%s/%s/%s vs %s" % [o, form, pers, pkg, fr, d])
	print("Slots with NO rep (out of %d run combos / %d pass combos, every play x formation x personnel x package x call):" % [n_run, n_pass])
	print("  on RUN plays : %s" % _fmt(miss_run))
	print("  on PASS plays: %s" % _fmt(miss_pass))
	quit()


var examples: Dictionary = {}


func _bump(d: Dictionary, k: String, ex: String = "") -> void:
	d[k] = int(d.get(k, 0)) + 1
	if ex != "" and not examples.has(k):
		examples[k] = ex


func _fmt(d: Dictionary) -> String:
	if d.is_empty():
		return "none (every slot has a rep)"
	var parts: Array = []
	for k in d:
		parts.append("%s %d (e.g. %s)" % [k, int(d[k]), String(examples.get(k, ""))])
	return ", ".join(parts)
