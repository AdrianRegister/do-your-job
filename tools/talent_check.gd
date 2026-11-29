extends SceneTree
## Phase 2 acceptance: godot --headless --path . --script res://tools/talent_check.gd -- <seasons> <seed>
## (1) what potential letters mean (a created player of each letter grows for 12 offseasons), (2) archetype starts,
## (3) the league's talent over many seasons: starters' level by position, ages, retirements, rookie classes.

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(args[0]) if args.size() > 0 else 20
	var seed: int = int(args[1]) if args.size() > 1 else 1
	_archetypes()
	_letters()
	_league(seasons, seed)
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _archetypes() -> void:
	print("== Archetype templates (the shape of each archetype; the real starting overall comes from the letter) ==")
	var lo: float = 999.0
	var hi: float = 0.0
	for pos in PlayerFactory.playable_positions():
		var parts: Array = []
		for a in PlayerFactory.archetype_list(pos):
			var detail: String = PlayerFactory.detail_for_slot(pos, PlayerFactory.slots_for(pos)[0])
			var d_list: Array = ((PlayerFactory.archetypes()["positions"][pos] as Dictionary)["details"] as Dictionary).keys()
			var vals: Array = []
			for d in d_list:
				var o: float = DepthRules.overall_at(PlayerFactory.template_stats(pos, String(a["id"])), DepthRules.kind_for_detail(String(d)))
				vals.append(o)
				lo = minf(lo, o)
				hi = maxf(hi, o)
			parts.append("%s %s" % [a["id"], " / ".join(vals.map(func(v): return "%.1f" % v))])
		print("%-3s %s" % [pos, " | ".join(parts)])
		# a request round trip
		var req: Dictionary = {"position": pos, "slot": PlayerFactory.slots_for(pos)[0], "archetype": String(PlayerFactory.archetype_list(pos)[0]["id"]),
				"points": {}, "letter": "B", "name": "Test Player", "number": 12}
		ok(PlayerFactory.validate_creation(req) == "", "%s: a plain request is valid" % pos)
	ok(lo >= 52.0 and hi <= 72.0, "archetype overalls within about 55-70 (%.1f to %.1f)" % [lo, hi])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad: Dictionary = {"position": "OL", "slot": "LT", "archetype": "balanced", "points": {"pass_block": 6}, "letter": "B", "name": "X", "number": 70}
	ok(PlayerFactory.validate_creation(bad) != "", "more than the per-stat cap is refused")
	bad["points"] = {"pass_block": 5, "run_block": 5}
	ok(PlayerFactory.validate_creation(bad) != "", "more than the pool is refused")
	bad["points"] = {"pass_block": 5, "run_block": 3}
	ok(PlayerFactory.validate_creation(bad) == "", "exactly the pool is allowed")
	bad["position"] = "QB"
	ok(PlayerFactory.validate_creation(bad) != "", "quarterbacks cannot be created")
	var made: Dictionary = PlayerFactory.create_user_player("U-1", {"position": "OL", "slot": "LT", "archetype": "pass_protector", "points": {"pass_block": 5, "awareness": 3},
			"letter": "F", "name": "Low Ceiling", "number": 71}, rng)
	var rec: PlayerRecord = made["record"]
	ok(made["ok"] and DepthRules.natural_overall(rec) <= float(rec.potential["ceiling"]) - 3.0 + 0.1, "an F start sits under its ceiling (%.1f vs %d)" % [DepthRules.natural_overall(rec), int(rec.potential["ceiling"])])
	ok(rec.detail == "T" and rec.has_complete_stats(), "a created left tackle is a T with a complete stat block")


func _letters() -> void:
	print("\n== What the letters mean: a created WR (route technician) per letter, 300 each, xp 950 a season ==")
	print("%-3s %-9s %6s %6s | mean overall at age: %s | peak age (steady/early/late)" % ["", "ceiling", "start", "peak", "22 24 26 28 30 32"])
	var prev_peak: float = 0.0
	for letter in CareerPotential.letters().duplicate():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(letter) + 7
		var by_age: Dictionary = {}
		var starts: float = 0.0
		var peaks: float = 0.0
		var peak_ages: Dictionary = {"steady": [], "early": [], "late": []}
		var n: int = 300
		for i in n:
			var made: Dictionary = PlayerFactory.create_user_player("U", {"position": "WR", "slot": "WR1", "archetype": "route_technician", "points": {}, "letter": letter,
					"name": "T", "number": 11}, rng)
			var rec: PlayerRecord = made["record"]
			starts += CareerProgression.overall(rec)
			var best: float = 0.0
			var best_age: int = 21
			for y in 12:
				CareerProgression.offseason(rec, 950.0, rng)
				var o: float = CareerProgression.overall(rec)
				by_age[rec.age] = float(by_age.get(rec.age, 0.0)) + o
				if o > best:
					best = o
					best_age = rec.age
			peaks += best
			(peak_ages[String(rec.potential["growth"])] as Array).append(best_age)
		var band: Array = CareerPotential.band(letter)
		var ages: Array = []
		for a in [22, 24, 26, 28, 30, 32]:
			ages.append("%.0f" % (float(by_age[a]) / n))
		var pa: Array = []
		for k in ["steady", "early", "late"]:
			var arr: Array = peak_ages[k]
			var s: float = 0.0
			for v in arr:
				s += float(v)
			pa.append("%.1f" % (s / maxf(float(arr.size()), 1.0)))
		print("%-3s %3d-%-5d %6.1f %6.1f | %s | %s" % [letter, band[0], band[1], starts / n, peaks / n, " ".join(ages), " / ".join(pa)])
		ok(peaks / n >= float(band[0]) - 4.0 and peaks / n <= float(band[1]) + 2.0, "letter %s peaks near its band (%.1f vs %d-%d)" % [letter, peaks / n, band[0], band[1]])
		ok(prev_peak == 0.0 or peaks / n < prev_peak + 0.5, "letters rank by peak (%s)" % letter)
		prev_peak = peaks / n


func _league(seasons: int, seed: int) -> void:
	print("\n== The league over %d seasons (8 teams, automatic yearly refill) ==" % seasons)
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	TalentFlow.prepare_book(book, rng)
	var id_seq: Array = [0]
	var first_means: Dictionary = {}
	var rows: Array = []
	var retire_ages: Dictionary = {}
	for year in seasons + 1:
		var means: Dictionary = _starter_means(book, rosters)
		var rep: Dictionary = {}
		if year > 0:
			var before_status: Dictionary = {}
			rep = TalentFlow.offseason(book, rosters, 2026 + year, rng, id_seq)
			for id in book:
				var rc: PlayerRecord = book[id]
				if rc.status == "retired" and rc.retired_season == 2026 + year:
					var key: String = rc.position
					if not retire_ages.has(key):
						retire_ages[key] = []
					retire_ages[key].append(rc.age - 1)
			means = _starter_means(book, rosters)
		if year == 0:
			first_means = means
		var all_ovr: float = 0.0
		for g in means:
			all_ovr += float(means[g])
		rows.append({"year": 2026 + year, "means": means, "rep": rep, "avg": all_ovr / float(means.size())})
	print("year  avg   QB    RB    WR    TE    OL    DL    LB    CB     S  | age  retired released rookies class")
	for row in rows:
		var m: Dictionary = row["means"]
		var rp: Dictionary = row["rep"]
		print("%d %5.1f %s | %s" % [row["year"], row["avg"], "".join(["QB", "RB", "WR", "TE", "OL", "DL", "LB", "CB", "S"].map(func(g): return "%5.1f " % float(m.get(g, 0.0)))),
				("%4.1f %6d %8d %7d %5d" % [rp["avg_age"], rp["retired"], rp["released"], rp["rookies"], rp["class"]]) if not rp.is_empty() else "start"])
	var first_avg: float = float(rows[0]["avg"])
	var mid_avg: float = 0.0
	var late: float = 0.0
	var cnt: int = 0
	var half: int = maxi((rows.size() - 1) / 2, 1)
	for i in range(rows.size() - 2 * half, rows.size() - half):
		mid_avg += float(rows[i]["avg"])
	mid_avg /= float(half)
	for i2 in range(rows.size() - half, rows.size()):
		late += float(rows[i2]["avg"])
		cnt += 1
	late /= float(cnt)
	print("starters' average %.1f at the start (the estimated real rosters), %.1f over the middle third, %.1f over the last %d seasons" % [first_avg, mid_avg, late, cnt])
	# the league settles at the level its rookie classes imply; what matters is that it has settled (and is not far from where it began)
	ok(absf(late - mid_avg) <= 1.5, "the league has settled: the last %d seasons average %.1f against %.1f before them" % [cnt, late, mid_avg])
	ok(absf(late - first_avg) <= 6.0, "the settled level is within 6 points of the starting rosters (%.1f vs %.1f)" % [late, first_avg])
	var worst: float = 0.0
	for g2 in first_means:
		var l2: float = 0.0
		var c2: int = 0
		for i3 in range(rows.size() - half, rows.size()):
			l2 += float((rows[i3]["means"] as Dictionary).get(g2, 0.0))
			c2 += 1
		worst = maxf(worst, absf(l2 / float(c2) - float(first_means[g2])))
	print("largest gap between a position group's settled starter level and its starting level: %.1f points" % worst)
	ok(worst <= 12.0, "no position group ends up more than 12 points from where it started (%.1f; with 8 teams a group has only 8 to 24 starters)" % worst)
	var ages_line: Array = []
	for pos in ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "CB", "S"]:
		var arr: Array = retire_ages.get(pos, [])
		if arr.is_empty():
			continue
		var s: float = 0.0
		for v in arr:
			s += float(v)
		ages_line.append("%s %.1f (%d)" % [pos, s / float(arr.size()), arr.size()])
	print("average age at retirement: ", " | ".join(ages_line))
	var letters: Dictionary = {}
	for id2 in book:
		var rc2: PlayerRecord = book[id2]
		if rc2.status == "active" or rc2.status == "practice_squad":
			var l: String = String(rc2.potential.get("letter", "?"))
			letters[l] = int(letters.get(l, 0)) + 1
	var parts: Array = []
	for l3 in CareerPotential.letters():
		parts.append("%s %d" % [l3, int(letters.get(l3, 0))])
	print("letters on rosters at the end: ", " ".join(parts))
	# roster health after all those seasons
	for tid2 in rosters:
		var r2: TeamRoster = rosters[tid2]
		ok(r2.active_ids.size() == 53 and r2.practice_ids.size() == 16, "%s still 53 + 16" % tid2)
		ok(r2.validate_depth(book).is_empty(), "%s depth chart valid at the end" % tid2)


func _starter_means(book: Dictionary, rosters: Dictionary) -> Dictionary:
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for tid in rosters:
		var r: TeamRoster = rosters[tid]
		for slot in r.depth:
			var rec: PlayerRecord = book[r.depth[slot]]
			if not DepthRules.BASE_SLOTS.has(slot):
				continue
			var g: String = rec.position
			sums[g] = float(sums.get(g, 0.0)) + DepthRules.fit(rec, String(slot))
			counts[g] = int(counts.get(g, 0)) + 1
	var out: Dictionary = {}
	for g2 in sums:
		out[g2] = float(sums[g2]) / float(counts[g2])
	return out
