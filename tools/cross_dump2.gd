extends SceneTree
## Debug: for a play and call, flags a defender who travels or starts far (laterally) from the receiver he is matched to.
## godot --headless --path . --script res://tools/cross_dump2.gd -- <play> <call> [defender slot, default CB_L]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var o: String = cl[0]
	var d: String = cl[1]
	var dslot: String = cl[2] if cl.size() > 2 else "CB_L"
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	for form in pb.offense[o].get("formations", []):
		for pers in pb.offense[o].get("personnel", ["11"]):
			for pkg in ["nickel", "base"]:
				for mot in ["", "fly"]:
					for fr in pb.fronts.keys():
						if String(fr).begins_with("_"):
							continue
						_one(gs, teams, pb, o, d, dslot, String(form), String(pers), pkg, mot, String(fr))
	quit(0)


func _one(gs: GameState, teams: Dictionary, pb: Playbook, o: String, d: String, dslot: String, form: String, pers: String, pkg: String, mot: String, fr: String) -> void:
	var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, pers, pkg, 0.0, form, fr, mot)
	ctx.ball_on = 40
	var res: PlayResult = gs.execute(ctx)
	var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("CB", teams["PHI"], dslot))
	for m in ctx.matchups:
		if (m.role == "route" or m.role == "route_rep") and String(m.def_slot) == dslot:
			var ot: Array = a["tracks"].get("o:" + String(m.off_slot), [])
			var dt: Array = a["tracks"].get("d:" + dslot, [])
			if ot.is_empty() or dt.is_empty():
				continue
			var gap: float = absf(float(ot[0][1].y) - float(dt[0][1].y))
			var trav: float = absf(float(dt[dt.size() - 1][1].y) - float(dt[0][1].y))
			if gap > 12.0 or trav > 12.0:
				print("%s+%s %s %s %s: %s <- %s | rec y %.0f -> %.0f | def y %.0f -> %.0f | %s" % [form, mot, pers, pkg, fr, dslot, m.off_slot, ot[0][1].y, ot[ot.size() - 1][1].y, dt[0][1].y, dt[dt.size() - 1][1].y, res.outcome])
