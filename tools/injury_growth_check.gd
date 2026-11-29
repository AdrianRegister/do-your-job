extends SceneTree
## Average offseason growth of young players by weeks lost to injury.  godot --headless --path . --script res://tools/injury_growth_check.gd
func _initialize() -> void:
	var st: CareerState = CareerSave.load_slot("career_1")["state"]
	var pool: Array = []
	for id in st.players:
		var p: PlayerRecord = st.players[id]
		if p.status == "active" and p.age <= 24 and float(p.potential.get("ceiling", 0)) - CareerProgression.overall(p) >= 6.0 and id != st.user_player_id:
			pool.append(p)
	print("players tested: ", pool.size())
	for weeks in [0, 2, 6, 10, 14, 18]:
		var sum: float = 0.0
		var n: int = 0
		for p in pool:
			for rep in 12:
				var rec: PlayerRecord = PlayerRecord.from_dict(p.to_dict())
				rec.weeks_out = float(weeks)
				rec.injury = {}
				var rng := RandomNumberGenerator.new()
				rng.seed = 1000 + rep * 31 + n
				sum += float(CareerProgression.offseason(rec, 950.0, rng)["change"])
				n += 1
		print("weeks out %2d: average growth %+.2f ovr" % [weeks, sum / n])
	# still hurt at the offseason
	var rec2: PlayerRecord = PlayerRecord.from_dict((pool[0] as PlayerRecord).to_dict())
	rec2.weeks_out = 6.0
	rec2.injury = {"weeks_left": 30.0}
	print("loss share for 6 weeks out + 30 weeks of rehab left: ", snappedf(CareerProgression.injury_loss(rec2), 0.01))
	quit(0)
