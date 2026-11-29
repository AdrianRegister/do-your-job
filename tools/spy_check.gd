extends SceneTree
## Who a free / strong safety gets as his deep-help man. godot --headless --path . --script res://tools/spy_check.gd -- <play> <call>
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	for o in (cl[0].split(",") if cl.size() > 0 else ["four_verts"]):
		for d in (cl[1].split(",") if cl.size() > 1 else ["cover3", "cover2", "cover4"]):
			for s in ["S_F", "S_S"]:
				var seen: Dictionary = {}
				for i in 30:
					var ctx: PlayContext = gs.resolver.build_context(teams["PHI"], teams["KC"], pb.offense[o], pb.defense[d])
					for m in ctx.matchups_for_defense_slot(s):
						var k: String = "%s %s" % [m.role, m.off_slot]
						seen[k] = int(seen.get(k, 0)) + 1
				print(o, " vs ", d, " ", s, ": ", seen)
	quit(0)
