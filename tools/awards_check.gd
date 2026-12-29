extends SceneTree
## Phase 5 acceptance: godot --headless --path . --script res://tools/awards_check.gd -- [seasons] [seed]
## Plays seasons of a career through the playoffs and the awards, and checks the playoffs, the awards against the stat leaders,
## the accolades on the records, the Hall of Fame score and a save round trip.

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 2
	var seed: int = int(a[1]) if a.size() > 1 else 5
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Award Tester", "number": 50, "height_in": 74, "weight_lb": 240}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	for yr in seasons:
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
		_check_season(st, yr)
		st.advance()    # awards -> season review
		var off: Dictionary = CareerOffseason.run(st)
		if bool(off["retired"]):
			break
		st.advance()
		st.advance()
		st.advance()
	_check_save(st)
	_check_hof(st)
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check_season(st: CareerState, yr: int) -> void:
	var year: int = int(st.season["year"])
	ok(st.calendar.is_phase("playoffs"), "the regular season ends at the playoffs")
	var po: Dictionary = CareerPlayoffs.auto(st)
	var pl: Dictionary = st.season["playoffs"]
	var s: Standings = CareerSeason.standings(st)
	# seeds follow the standings
	for conf in st.league.conference_ids():
		var seeds: Array = pl["seeds"][conf]
		var per_conf: int = int(st.league.playoffs["per_conference"])
		ok(seeds.size() == per_conf, "%d seeds in the %s" % [per_conf, conf])
		var order: Array = s.order(st.league.teams_in_conference(String(conf)))
		if per_conf == 2:
			ok(seeds[0] == order[0] and seeds[1] == order[1], "the %s seeds are the top two of the standings (%s vs %s)" % [conf, str(seeds), str(order.slice(0, 2))])
		else:
			for d in st.league.conferences:
				if String(d["id"]) != String(conf):
					continue
				var winners: int = 0
				for dv in d["divisions"]:
					var best: String = String(s.order(dv["teams"])[0])
					ok(seeds.slice(0, (d["divisions"] as Array).size()).has(best), "the %s winner %s is among the top seeds %s" % [dv["id"], best, str(seeds)])
	var rounds: Array = pl["rounds"]
	var n_rounds: int = st.league.playoff_round_count()
	ok(rounds.size() == n_rounds, "%d playoff rounds were played" % n_rounds)
	var finalists: Array = []
	for g in rounds[n_rounds - 2]["games"]:
		ok(int(g["home_score"]) != int(g["away_score"]), "a playoff game has a winner")
		var sd: Array = pl["seeds"][g["conference"]]
		ok(sd.find(g["home"]) < sd.find(g["away"]), "the higher seed hosts the conference championship")
		finalists.append(g["winner"])
	var sb: Dictionary = rounds[n_rounds - 1]["games"][0]
	ok(finalists.has(sb["home"]) and finalists.has(sb["away"]), "the Super Bowl is between the two conference champions")
	ok(String(pl["champion"]) == String(sb["winner"]) and String(pl["champion"]) != "", "the champion is the Super Bowl winner")
	var po_games: int = 0
	for uid in (st.season["po_ledger"] as Dictionary):
		po_games += 1
	ok(po_games > 40, "the playoff games are in the playoff ledger (%d players)" % po_games)
	# the awards
	var aw: Dictionary = CareerSeasonEnd.run(st)
	# the nickel group (CB3 / CB4): its eligible players, its All-Pro and Pro Bowl places, and where it stands in the DPOY vote
	var sc_nb: Dictionary = CareerAwards.scores(st, year, false)
	ok((sc_nb.get("NB", []) as Array).size() >= 3, "the nickel group has a field (%d eligible)" % (sc_nb.get("NB", []) as Array).size())
	ok((aw["all_pro_1"].get("NB", []) as Array).size() == 1 and (aw["all_pro_1"].get("CB", []) as Array).size() == 2, "All-Pro: 2 CB + 1 NB")
	if not (sc_nb.get("NB", []) as Array).is_empty():
		ok(String(aw["all_pro_1"]["NB"][0]) == String(sc_nb["NB"][0]["id"]), "the All-Pro nickel is the best-scoring nickel")
	var pb_nb: int = 0
	for cf in aw["pro_bowl"]:
		pb_nb += (aw["pro_bowl"][cf].get("NB", []) as Array).size()
	var dpoy_groups: Array = (aw["candidates"].get("DPOY", []) as Array).map(func(e): return String(e.get("group", "")))
	print("  nickel group: %d eligible, %d outside corners eligible; Pro Bowl nickels %d; DPOY candidates by group %s" % [(sc_nb.get("NB", []) as Array).size(), (sc_nb.get("CB", []) as Array).size(), pb_nb, str(dpoy_groups)])
	var hrow: Dictionary = st.history[st.history.size() - 1]
	ok((aw["winners"] as Dictionary).has("MVP"), "an MVP was named")
	if (aw["winners"] as Dictionary).has("MVP"):
		var mvp_rec: PlayerRecord = st.players[String(aw["winners"]["MVP"])]
		ok(mvp_rec.accolades.any(func(a): return String(a["award"]) == "MVP" and int(a["season"]) == yr_of(st)), "the MVP has the accolade")
	ok(hrow["awards"].has("candidates") and (hrow["awards"]["candidates"] as Dictionary).has("MVP"), "the history row keeps the vote lists")
	ok(not (hrow.get("playoffs", {}) as Dictionary).is_empty() and (hrow["playoffs"]["rounds"] as Array).size() == st.league.playoff_round_count(), "the history row keeps the playoff bracket")
	var plays: Dictionary = CareerAwards.team_plays(st)
	for kg in (CareerAwards.data()["kinds"] as Dictionary):
		var want: Dictionary = CareerAwards.data()["kinds"][kg]
		var have: Dictionary = {}
		for id9 in aw["all_pro_1"].get(kg, []):
			var kk: String = CareerAwards.kind_of(st, String(kg), String(id9))
			have[kk] = int(have.get(kk, 0)) + 1
		var good: bool = true
		for kw in want:
			if int(have.get(kw, 0)) != int(want[kw]):
				good = false
		ok(good, "%s all-pro first team has the right mix %s (wanted %s)" % [kg, str(have), str(want)])
	var d: Dictionary = CareerAwards.data()
	for g in d["all_pro_slots"]:
		var n: int = int(d["all_pro_slots"][g])
		var first: Array = aw["all_pro_1"].get(g, [])
		var second: Array = aw["all_pro_2"].get(g, [])
		ok(first.size() == n, "%s: %d on the all-pro first team (%d)" % [g, n, first.size()])
		for id in first:
			ok(not second.has(id), "%s: nobody is on both all-pro teams" % g)
			var prec: PlayerRecord = st.players[id]
			ok(prec.position == ("CB" if g == "NB" else g), "%s: an all-pro %s plays the position" % [g, id])
			if g == "NB" or g == "CB":
				ok(CareerAwards.award_group(prec, st.ledger.get(id, {})) == g, "%s: the all-pro %s played most of his snaps %s" % [g, prec.name, "in the slot" if g == "NB" else "outside"])
				print("  all-pro %s: %s, slot snaps %d, outside snaps %d" % [g, prec.name, int(float(st.ledger[id].get("rsnaps_NB", 0))), int(float(st.ledger[id].get("rsnaps_CB", 0)))])
	for conf2 in aw["pro_bowl"]:
		for g2 in aw["pro_bowl"][conf2]:
			for id2 in aw["pro_bowl"][conf2][g2]:
				ok(st.league.conference_of((st.players[id2] as PlayerRecord).team_id) == conf2, "a %s Pro Bowl player plays in the %s" % [g2, conf2])
	# the Pro Bowl is voted separately: most (not all) first-team All-Pros are Pro Bowlers, and some Pro Bowlers are not All-Pros
	var pb_ids: Dictionary = {}
	for conf3 in aw["pro_bowl"]:
		for g3 in aw["pro_bowl"][conf3]:
			for id5 in aw["pro_bowl"][conf3][g3]:
				pb_ids[id5] = true
	var ap_n: int = 0
	var ap_pb: int = 0
	for g4 in aw["all_pro_1"]:
		for id6 in aw["all_pro_1"][g4]:
			ap_n += 1
			if pb_ids.has(id6):
				ap_pb += 1
	print("first-team All-Pros who are also Pro Bowlers: %d of %d" % [ap_pb, ap_n])
	# winners are eligible and are among the league's best in the obvious numbers
	var op: String = String(aw["winners"].get("OPOY", ""))
	ok(op != "", "an Offensive Player of the Year was chosen")
	if op != "":
		var rank_o: int = _rank_in_position(st, op, false)
		ok(rank_o <= 5, "the OPOY is among the top 5 producers at his position (rank %d)" % rank_o)
		ok((st.players[op] as PlayerRecord).position in ["QB", "RB", "WR", "TE", "OL", "FB"], "the OPOY is an offensive player")
	var dp: String = String(aw["winners"].get("DPOY", ""))
	ok(dp != "", "a Defensive Player of the Year was chosen")
	if dp != "":
		ok((st.players[dp] as PlayerRecord).position in ["DL", "LB", "CB", "S"], "the DPOY is a defensive player")
		var rank_d: int = _rank_in_position(st, dp, true)
		ok(rank_d <= 5, "the DPOY is among the top 5 producers at his position (rank %d)" % rank_d)
	for award in ["OPOY", "DPOY"]:
		var c: Array = aw["candidates"][award]
		var share: float = 0.0
		for e in c:
			share += float(e["share"])
		ok(c.size() == 5 and share > 0.95 and share <= 1.01, "%s lists five candidates whose vote shares add up (%.2f)" % [award, share])
	# accolades are on the records
	var count: int = 0
	for id3 in aw["all_pro_1"]["QB"]:
		var r: PlayerRecord = st.players[id3]
		var found: bool = false
		for a in r.accolades:
			if int(a["season"]) == year and String(a["award"]) == "All-Pro (1st team)":
				found = true
		ok(found, "the all-pro quarterback has the accolade on his record")
		count += 1
	var champ_roster: TeamRoster = st.rosters[String(pl["champion"])]
	var champs: int = 0
	for id4 in champ_roster.active_ids:
		for a2 in (st.players[id4] as PlayerRecord).accolades:
			if int(a2["season"]) == year and String(a2["award"]) == "Super Bowl champion":
				champs += 1
	ok(champs >= 30, "the champions' players carry the title (%d)" % champs)
	ok(st.history.size() == yr + 1 and String(st.history[yr]["champion"]) == String(pl["champion"]), "the league history records the season")
	var with_line: int = 0
	for id5 in st.players:
		if (st.players[id5] as PlayerRecord).career_stats.has(str(year)):
			with_line += 1
	ok(with_line > 300, "every player who played has a season line on his record (%d)" % with_line)
	print("season %d: champions %s; OPOY %s; DPOY %s; user accolades: %s" % [year, String(pl["champion"]), (st.players[op] as PlayerRecord).name if op != "" else "-", (st.players[dp] as PlayerRecord).name if dp != "" else "-",
			str((st.user_player() as PlayerRecord).accolade_counts())])


func _crude(line: Dictionary, defense: bool) -> float:
	if defense:
		return float(line.get("sacks", 0.0)) * 3.0 + float(line.get("def_ints", 0.0)) * 4.0 + float(line.get("pd", 0.0)) + float(line.get("solo", 0.0)) * 0.3 + float(line.get("ast", 0.0)) * 0.15 + float(line.get("tfl", 0.0)) * 1.5
	return float(line.get("pass_yds", 0.0)) * 0.5 + float(line.get("rush_yds", 0.0)) + float(line.get("rec_yds", 0.0)) + 20.0 * (float(line.get("rush_td", 0.0)) + float(line.get("rec_td", 0.0)) + float(line.get("pass_td", 0.0)) * 0.5)


## His rank among the players of his own position by a plain production count (1 = best).
func _rank_in_position(st: CareerState, id: String, defense: bool) -> int:
	var pos: String = (st.players[id] as PlayerRecord).position
	var mine: float = _crude(st.ledger[id], defense)
	var better: int = 0
	for uid in st.ledger:
		if (st.players[uid] as PlayerRecord).position == pos and _crude(st.ledger[uid], defense) > mine:
			better += 1
	return better + 1


func _rank_scrimmage_or_passing(st: CareerState, id: String) -> int:
	var l: Dictionary = st.ledger[id]
	var mine: float = float(l.get("pass_yds", 0.0)) * 0.5 + float(l.get("rush_yds", 0.0)) + float(l.get("rec_yds", 0.0))
	var better: int = 0
	for uid in st.ledger:
		var l2: Dictionary = st.ledger[uid]
		var v: float = float(l2.get("pass_yds", 0.0)) * 0.5 + float(l2.get("rush_yds", 0.0)) + float(l2.get("rec_yds", 0.0))
		if v > mine:
			better += 1
	return better + 1


func _check_save(st: CareerState) -> void:
	var back: CareerState = CareerState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict(), "", true, true)))
	ok(CareerJson.canon(back.to_dict()) == CareerJson.canon(st.to_dict()), "a career with playoffs, awards and history saves and loads identically")
	if CareerJson.canon(back.to_dict()) != CareerJson.canon(st.to_dict()):
		var c1: String = CareerJson.canon(st.to_dict())
		var c2: String = CareerJson.canon(back.to_dict())
		var i0: int = 0
		while i0 < mini(c1.length(), c2.length()) and c1[i0] == c2[i0]:
			i0 += 1
		print("DIFF at %d: ...%s... vs ...%s..." % [i0, c1.substr(maxi(0, i0 - 150), 220), c2.substr(maxi(0, i0 - 150), 220)])
	ok(back.history.size() == st.history.size() and (back.user_player() as PlayerRecord).accolades.size() == (st.user_player() as PlayerRecord).accolades.size(), "history and accolades survive a save")


func _check_hof(st: CareerState) -> void:
	var rec: PlayerRecord = PlayerRecord.new()
	rec.career_stats = {"2026": {"games": 14, "ovr": 90}}
	var low: Dictionary = HallOfFame.evaluate(rec)
	for i in 10:
		rec.career_stats[str(2027 + i)] = {"games": 14, "ovr": 95}
		rec.add_accolade(2027 + i, "All-Pro (1st team)", "X", "QB")
		rec.add_accolade(2027 + i, "Pro Bowl", "X", "QB")
	rec.add_accolade(2030, "OPOY", "X", "QB")
	var high: Dictionary = HallOfFame.evaluate(rec)
	ok(float(high["score"]) > float(low["score"]) and String(high["verdict"]) == "Hall of Famer", "a decade of all-pro seasons is a Hall of Famer (%s vs %s)" % [str(high["score"]), str(low["score"])])
	var avg: PlayerRecord = PlayerRecord.new()
	avg.career_stats = {"2026": {"games": 14, "ovr": 70}, "2027": {"games": 14, "ovr": 72}}
	ok(String(HallOfFame.evaluate(avg)["verdict"]) == "not a Hall of Famer", "a journeyman is not")


func yr_of(st: CareerState) -> int:
	return int(st.season["year"])


## (debug) prints the first paths where two saves differ
var _diffs: int = 0
func _diff(path: String, a: Variant, b: Variant) -> void:
	if _diffs > 8:
		return
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		for k in a:
			if not (b as Dictionary).has(k):
				_diffs += 1
				print("DIFF missing after load: ", path, "/", k)
			else:
				_diff(path + "/" + str(k), a[k], b[k])
		for k2 in b:
			if not (a as Dictionary).has(k2):
				_diffs += 1
				print("DIFF new after load: ", path, "/", k2)
		return
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		for i in mini((a as Array).size(), (b as Array).size()):
			_diff(path + "[" + str(i) + "]", a[i], b[i])
		if (a as Array).size() != (b as Array).size():
			_diffs += 1
			print("DIFF size ", path)
		return
	if str(a) != str(b):
		_diffs += 1
		print("DIFF ", path, ": ", str(a).left(80), " -> ", str(b).left(80))
