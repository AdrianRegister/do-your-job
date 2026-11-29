extends SceneTree
## The Hall of Fame ballot on a COPY of a save (slot dyj_test): makes up a set of retired players (some great, many ordinary), then runs
## the vote year after year and prints each class, the shares, the ballot size and who fell off. Also saves and reloads the result.
##   CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/hall_vote_check.gd
func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var st: CareerState = CareerSave.load_slot("dyj_test")["state"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var ids: Array = st.players.keys()
	ids.sort()
	var made: int = 0
	var awards: Array = ["MVP", "OPOY", "DPOY", "All-Pro (1st team)", "All-Pro (2nd team)", "Pro Bowl", "Super Bowl champion"]
	for id in ids:
		if id == st.user_player_id or made >= 90:
			continue
		var rec: PlayerRecord = st.players[id]
		if rec.status == "retired":
			continue
		made += 1
		rec.status = "retired"
		rec.team_id = ""
		rec.retired_season = 2025 + (made % 6)
		var tier: float = rng.randf()
		var seasons: int = rng.randi_range(4, 15)
		rec.career_stats = {}
		for y in seasons:
			rec.career_stats[str(2010 + y)] = {"games": 16, "ovr": 60 + roundi(tier * 36.0) + rng.randi_range(-3, 3)}
		rec.accolades = []
		var n_acc: int = int(tier * tier * 14.0)
		for i in n_acc:
			var kind: String = awards[mini(int(pow(rng.randf(), 0.5) * awards.size()), awards.size() - 1)]
			if kind == "MVP" and tier < 0.9:
				kind = "All-Pro (1st team)"
			rec.accolades.append({"award": kind, "season": 2015 + i, "team": "X", "detail": ""})
	print("made %d retired players" % made)
	var total: int = 0
	var end_year: int = int(OS.get_environment("HOF_END")) if OS.get_environment("HOF_END") != "" else 2045
	for year in range(2030, end_year + 1):
		var inducted: Array = HallOfFame.hold_vote(st, year)
		total += inducted.size()
		var v: Dictionary = (st.hall["votes"] as Array).back() if not (st.hall["votes"] as Array).is_empty() else {}
		if v.is_empty() or int(v["year"]) != year:
			print("%d: no vote (nobody eligible)" % year)
			continue
		var top: Array = []
		for r in (v["rows"] as Array).slice(0, 4):
			top.append("%s %d%%%s" % [String(r["name"]).get_slice(" ", 1), roundi(100.0 * float(r["share"])), "*" if bool(r["elected"]) else ""])
		var fell: int = 0
		for r2 in v["rows"]:
			fell += 1 if bool(r2["fell_off"]) else 0
		print("%d: %d candidates, class of %d  | top: %s | fell off %d | on ballot after: %d" % [year, int(v["candidates"]), inducted.size(), ", ".join(top), fell, HallOfFame.ballot_rows(st).size()])
	print("total inducted: ", total, " | waiting list now: ", HallOfFame.waiting_rows(st, 2045).size())
	var sv: Dictionary = CareerSave.save(st, "dyj_test")
	var back: Dictionary = CareerSave.load_slot("dyj_test")
	print("save/reload with the ballot: saved ", sv["ok"], ", loaded ", back["ok"], " ", back["error"])
	if bool(back["ok"]):
		var st2: CareerState = back["state"]
		print("inducted after reload: ", (st2.hall["inducted"] as Array).size(), ", votes kept: ", (st2.hall["votes"] as Array).size(), ", ballot entries: ", (st2.hall["ballot"] as Dictionary).size())
	quit(0)
