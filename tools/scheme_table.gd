extends SceneTree
## Prints the tag-computed scheme-advantage table next to the old hand-written one.
## godot --headless --path . --script res://tools/scheme_table.gd

func _initialize() -> void:
	var pb: Playbook = Playbook.from_file()
	var raw: Dictionary = DataLoader.load_json("res://data/playbook.json")
	var legacy: Dictionary = raw.get("scheme_legacy", {})
	var line: String = "%-14s" % "play"
	for d in pb.defense:
		line += "%15s" % d
	print(line)
	for o in pb.offense:
		line = "%-14s" % o
		for d in pb.defense:
			var old: float = float(legacy.get(o, {}).get(d, 0.0))
			line += "  %5.1f (%5.1f)" % [pb.scheme_adv(o, d), old]
		print(line)
	quit()
