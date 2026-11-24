extends SceneTree
## Prints the zone-read keep probability for every team's quarterback against every team's read end.
## godot --headless --path . --script res://tools/option_check.gd


func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var opt: Dictionary = pb.offense["read_option"]["option"]
	var vals: Array = []
	for o in teams:
		var qb: Player = (teams[o] as Team).player_at("QB")
		for d in teams:
			if d == o:
				continue
			var read: Player = (teams[d] as Team).player_at("DE_R")
			var p: float = clampf(float(opt.get("p_base", 0.3)) + (qb.stat("mobility") - 60.0) * float(opt.get("p_mobility", 0.007)), 0.08, 0.6)
			p += (read.stat("run_defense") - 60.0) * 0.003
			vals.append(clampf(p, 0.08, 0.6))
		print("%s QB %s mobility %d" % [o, qb.full_name, int(qb.stat("mobility"))])
	var sum: float = 0.0
	for v in vals:
		sum += float(v)
	print("p_base %.2f p_mobility %.3f | mean keep probability %.3f (min %.2f, max %.2f)" % [float(opt.get("p_base", 0.3)), float(opt.get("p_mobility", 0.007)), sum / vals.size(), vals.min(), vals.max()])
	quit()
