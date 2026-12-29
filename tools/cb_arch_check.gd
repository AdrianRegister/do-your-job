extends SceneTree
## A created corner of each archetype (letter B, no free points): his starting stats and the engine's rep ratings.
##   godot --headless --path . --script res://tools/cb_arch_check.gd
func _initialize() -> void:
	var pb: Playbook = Playbook.from_file()
	var kinds: Dictionary = pb.matchup_kinds
	for a in PlayerFactory.archetype_list("CB"):
		var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": String(a["id"]), "points": {}, "letter": "B", "name": "Arch Tester", "number": 21, "height_in": 72, "weight_lb": 195}
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var r: Dictionary = PlayerFactory.create_user_player("T-1", req, rng)
		var rec: PlayerRecord = r["record"]
		var s: Dictionary = rec.stats
		var line: String = ""
		for k in s:
			line += "%s %.1f  " % [String(k).left(5), float(s[k])]
		var reps: String = ""
		for kind in ["route_man", "route_zone", "yac"]:
			var w: Dictionary = kinds[kind]["def"]
			var v: float = 0.0
			for k2 in w:
				v += float(s.get(k2, 0.0)) * float(w[k2])
			reps += "%s %.1f  " % [kind, v]
		print("%-15s OVR %.1f | %s| %s" % [a["id"], DepthRules.natural_overall(rec), line, reps])
	quit(0)
