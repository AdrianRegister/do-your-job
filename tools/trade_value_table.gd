extends SceneTree
## Prints what a prime player of each rating is worth in trade points (and in first-round picks), by position and age.
##   godot --headless --path . --script res://tools/trade_value_table.gd
func _initialize() -> void:
	var c: Dictionary = TradeEngine.cfg()
	for pos in ["QB", "DL", "CB", "WR", "OL", "S", "LB", "RB"]:
		var row: Array = []
		for ovr in [97, 93, 90, 85, 81, 77, 73, 70, 65]:
			var q: float = clampf((float(ovr) - float(c["rating_floor"])) / (float(c["rating_top"]) - float(c["rating_floor"])), 0.0, 1.0)
			row.append("%d:%d" % [ovr, roundi(float(c["v0"]) * pow(q, float(c["curve"])) * float((c["pos_mult"] as Dictionary).get(pos, 0.7)))])
		print("%-3s (age <=27, fair contract) %s" % [pos, "  ".join(row)])
	print("age multipliers: ", [28, 29, 30, 31, 32, 33, 34, 36].map(func(a): return "%d:%.2f" % [a, TradeEngine.age_mult(a)]))
	print("a mid first-round pick is about 1000, pick 1 = 3000, pick 32 about 600, a second about 350")
	quit(0)
