extends SceneTree
## For every pass play x call (also with the scheme swaps a coordinator can make) x formation x personnel x package:
## how far is each cover man from the receiver he is covering, at the snap?
## godot --headless --path . --script res://tools/align_check.gd


func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var total: int = 0
	var far: int = 0
	var ex: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) != "pass" or bool(pb.offense[o].get("screen", false)):
			continue
		for pers in pb.offense[o].get("personnel", ["11"]):
			var forms: Array = Coordinator.formation_table(pb, pb.offense[o], String(pers), {}).keys()
			if forms.is_empty():
				forms = ["ace"]
			for form in forms:
				for pkg in ["base", "nickel", "dime"]:
					if (pers == "13" or pers == "22") and pkg != "base":
						continue
					for d in pb.defense:
						for swap in ["", "RB", "TE", "WR3"]:
							var call: Dictionary = (pb.defense[d] as Dictionary).duplicate(true)
							if swap != "":
								var cm: Dictionary = call["cover_map"]
								if not cm.has(swap) or not cm.has("WR1"):
									continue
								var t: String = cm["WR1"]
								cm["WR1"] = cm[swap]
								cm[swap] = t
							var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], call, 0.0, String(pers), pkg, 0.0, String(form))
							PlayAnimator.apply_formation(ctx)
							for m in ctx.matchups:
								if m.role != "route" and m.role != "route_rep":
									continue
								if not PlayAnimator.OFF_ALIGN.has(m.off_slot) or not PlayAnimator.DEF_ALIGN.has(m.def_slot):
									continue
								total += 1
								var dist: float = absf((PlayAnimator.OFF_ALIGN[m.off_slot] as Vector2).y - (PlayAnimator.DEF_ALIGN[m.def_slot] as Vector2).y)
								if dist > 9.5:
									far += 1
									if ex.size() < 6:
										ex.append("%s/%s/%s/%s %s vs %s swap=%s: %s covers %s, %.1f yds apart sideways" % [o, form, pers, pkg, d, "", swap, m.def_slot, m.off_slot, dist])
	print("cover pairs %d, more than 9.5 yards apart sideways at the snap: %d (%.2f%%)" % [total, far, 100.0 * far / maxf(total, 1)])
	for e in ex:
		print("  e.g. ", e)
	quit()
