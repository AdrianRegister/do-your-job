extends SceneTree
## Phase 1 roster checks: godot --headless --path . --script res://tools/roster_check.gd
## Loads the eight real rosters, checks sizes, positions, numbers, depth charts and engine teams, and plays one game.

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		ok(r != null, "%s roster loads" % tid)
		if r == null:
			continue
		rosters[tid] = r
		ok(r.active_ids.size() == league.roster_active, "%s has %d active" % [tid, r.active_ids.size()])
		ok(r.practice_ids.size() == league.roster_practice_squad, "%s has %d on the practice squad" % [tid, r.practice_ids.size()])
		# numbers, names, ids unique within the team
		var nums: Dictionary = {}
		var names: Dictionary = {}
		for id in r.active_ids + r.practice_ids:
			var rec: PlayerRecord = book[id]
			ok(not nums.has(rec.number), "%s: number %d used twice" % [tid, rec.number])
			ok(not names.has(rec.name), "%s: name %s used twice" % [tid, rec.name])
			nums[rec.number] = true
			names[rec.name] = true
			ok(rec.has_complete_stats(), "%s: %s has a complete stat block" % [tid, rec.name])
			for k in rec.stats:
				ok(float(rec.stats[k]) >= 20.0 and float(rec.stats[k]) <= 99.0, "%s: %s stat %s = %s in range" % [tid, rec.name, k, rec.stats[k]])
			ok(rec.age >= 20 and rec.age <= 44, "%s: %s age %d" % [tid, rec.name, rec.age])
		# positional minimums among the active
		var counts: Dictionary = {}
		for id2 in r.active_ids:
			var g: String = DepthRules.cut_group(book[id2])
			counts[g] = int(counts.get(g, 0)) + 1
		for g2 in DepthRules.MIN_ACTIVE:
			ok(int(counts.get(g2, 0)) >= int(DepthRules.MIN_ACTIVE[g2]), "%s: %s count %d" % [tid, g2, counts.get(g2, 0)])
		r.auto_depth(book)
		var problems: Array = r.validate_depth(book)
		ok(problems.is_empty(), "%s depth chart: %s" % [tid, str(problems)])
		var t: Team = r.build_engine_team(book)
		ok(t.starters.size() == 27, "%s engine team has 27 starters" % tid)
		ok(t.bench_all.size() == 23, "%s engine bench has %d" % [tid, t.bench_all.size()])
		var rt: Dictionary = t.ratings()
		print("%s %-22s depth means %s | ratings off_run %.1f off_pass %.1f def_run %.1f def_pass %.1f overall %.1f | OC %s DC %s" % [tid, r.display_name(),
				str(r.group_means(book)), rt["off_run"], rt["off_pass"], rt["def_run"], rt["def_pass"], rt["overall"], t.oc_name, t.dc_name])
		# starters are in their natural slots (count out-of-position fills)
		var oop: Array = []
		for slot in r.depth:
			var rec3: PlayerRecord = book[r.depth[slot]]
			if DepthRules.fit(rec3, String(slot)) < DepthRules.overall_at(rec3.stats, String(DepthRules.SLOTS[slot]["kind"])) - 0.01:
				oop.append("%s at %s" % [rec3.name, slot])
		if not oop.is_empty():
			print("   out of position: ", ", ".join(oop))
	# a save round trip with detail
	var some: PlayerRecord = book["BAL-001"]
	var back: PlayerRecord = PlayerRecord.from_dict(JSON.parse_string(JSON.stringify(some.to_dict())))
	ok(back.detail == some.detail and back.detail != "", "detail survives a save")
	# the cut-down rule: 69 -> 53 + 16 and the minimums hold; more players -> released
	var bal: TeamRoster = rosters["BAL"]
	var all_recs: Array = bal.records(book, "active") + bal.records(book, "practice")
	var cut: Dictionary = TeamRoster.cut_down(all_recs, 48, 10)
	ok(cut["active"].size() == 48 and cut["practice"].size() == 10 and cut["released"].size() == all_recs.size() - 58, "cut-down sizes")
	var cc: Dictionary = {}
	for rec4 in cut["active"]:
		var g3: String = DepthRules.cut_group(rec4)
		cc[g3] = int(cc.get(g3, 0)) + 1
	for g4 in DepthRules.MIN_ACTIVE:
		ok(int(cc.get(g4, 0)) >= int(DepthRules.MIN_ACTIVE[g4]), "cut-down keeps %s minimum" % g4)
	# one game
	var pb: Playbook = Playbook.from_file()
	var res: Dictionary = GameRunner.play(book, rosters["BAL"], rosters["PIT"], pb, 12345)
	print("BAL %d - PIT %d, %d plays, ot %s, %d ledger lines" % [res["home_score"], res["away_score"], res["plays"], res["ot"], res["lines"].size()])
	ok(res["plays"] > 80 and res["lines"].size() >= 40, "the game ran and the ledger saw players")
	var res2: Dictionary = GameRunner.play(book, rosters["BAL"], rosters["PIT"], pb, 12345)
	ok(res2["home_score"] == res["home_score"] and res2["away_score"] == res["away_score"] and res2["plays"] == res["plays"], "same seed, same game")
	var lamar: Dictionary = res["lines"].get("BAL-001", {})
	print("sample line: ", str(res["lines"].get(String(bal.depth["QB"]), {})).substr(0, 400))
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
