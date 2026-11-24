extends SceneTree
## On every run play x call (also with the free safety forced onto a receiver, as a scheme swap can do): does a receiver
## ever get a block rep against the free safety, and does the free safety always have a rep of his own?
## godot --headless --path . --script res://tools/fs_check.gd


func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var total: int = 0
	var wr_on_fs: int = 0
	var fs_none: int = 0
	var roles: Dictionary = {}
	for o in pb.offense:
		if String(pb.offense[o]["type"]) != "run":
			continue
		for pers in pb.offense[o].get("personnel", ["11"]):
			var forms: Array = Coordinator.formation_table(pb, pb.offense[o], String(pers), {}).keys()
			if forms.is_empty():
				forms = ["ace"]
			for form in forms:
				for d in pb.defense:
					for slot in ["", "WR1", "WR2", "WR3"]:
						var call: Dictionary = (pb.defense[d] as Dictionary).duplicate(true)
						if slot != "":
							call["cover_map"][slot] = "S_F"
						var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], call, 0.0, String(pers), "base", 0.0, String(form))
						total += 1
						var mine: Array = ctx.matchups_for_defense_slot(ctx.real_d("S_F"))
						if mine.is_empty():
							fs_none += 1
						for m in mine:
							roles[m.role] = int(roles.get(m.role, 0)) + 1
							if m.role == "wr_block":
								wr_on_fs += 1
								if wr_on_fs <= 4:
									print("  e.g. %s/%s/%s vs %s swap=%s: %s (%s) blocks S_F" % [o, form, pers, d, slot, m.off_slot, m.kind])
	print("run snaps %d | a receiver blocking the free safety: %d | free safety with no rep: %d | his roles: %s" % [total, wr_on_fs, fs_none, str(roles)])
	quit()
