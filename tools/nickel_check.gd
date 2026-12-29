extends SceneTree
## The nickel corner (NB) data: who the depth chart puts at CB_L / CB_R / CB3 / CB4 on the career rosters, both overalls of every
## corner there, the offseason relabel, the save migration of a DB without pass_rush, and the NB contract market.
##   PRESET=full godot --headless --path . --script res://tools/nickel_check.gd

var passed: int = 0
var failed: int = 0


func ok(c: bool, what: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL ", what)


func _initialize() -> void:
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[String(tid)] = r
	# every DB has a pass_rush rating; nickels are CBs with detail NB
	var dbs: int = 0
	var nbs: int = 0
	for id in book:
		var rec: PlayerRecord = book[id]
		if rec.engine_group() == "DB":
			dbs += 1
			ok(rec.stats.has("pass_rush"), "%s has pass_rush" % rec.name)
			ok(rec.has_complete_stats(), "%s has a complete DB block" % rec.name)
			if rec.detail == "NB":
				nbs += 1
				ok(rec.position == "CB", "%s: a nickel is a CB" % rec.name)
	ok(nbs >= 32, "about one or two nickels a team (%d)" % nbs)
	# the depth chart
	var at: Dictionary = {}       # slot -> {detail: count}
	var o_sum: Dictionary = {}    # slot -> [cb ovr, nb ovr, pass_rush, n]
	print("%-4s %-30s %-30s %-30s" % ["team", "CB3 (detail  CB-ovr/NB-ovr  rush)", "CB_L", "CB_R"])
	var tids: Array = rosters.keys()
	tids.sort()
	for tid2 in tids:
		var r2: TeamRoster = rosters[tid2]
		var cols: Array = []
		for slot in ["CB3", "CB_L", "CB_R", "CB4"]:
			if not r2.depth.has(slot):
				cols.append("-")
				continue
			var p: PlayerRecord = book[r2.depth[slot]]
			var d: String = DepthRules.detail_of(p)
			if not at.has(slot):
				at[slot] = {}
				o_sum[slot] = [0.0, 0.0, 0.0, 0]
			at[slot][d] = int(at[slot].get(d, 0)) + 1
			var cb: float = DepthRules.overall_at(p.stats, "CB")
			var nb: float = DepthRules.overall_at(p.stats, "NB")
			o_sum[slot][0] += cb
			o_sum[slot][1] += nb
			o_sum[slot][2] += float(p.stats.get("pass_rush", 0.0))
			o_sum[slot][3] += 1
			cols.append("%s %-2s %d/%d %d" % [p.name.substr(0, 16), d, roundi(cb), roundi(nb), roundi(float(p.stats.get("pass_rush", 0.0)))])
		print("%-4s %-30s %-30s %-30s" % [tid2, cols[0], cols[1], cols[2]])
	for slot2 in ["CB_L", "CB_R", "CB3", "CB4"]:
		var s: Array = o_sum[slot2]
		print("%-4s by detail %s | mean CB ovr %.1f, NB ovr %.1f, pass rush %.1f" % [slot2, str(at[slot2]), s[0] / s[3], s[1] / s[3], s[2] / s[3]])
	ok(int(at["CB3"].get("NB", 0)) >= 20, "most teams play a nickel specialist at CB3 (%d of 32)" % int(at["CB3"].get("NB", 0)))
	# the save migration: a corner and a safety saved before pass_rush get one
	var old_cb: Dictionary = {"id": "X-1", "name": "Old Corner", "position": "CB", "detail": "CB", "stats": {"man_coverage": 80, "zone_coverage": 78, "tackling": 70, "speed": 90, "ball_skills": 70, "awareness": 72, "run_defense": 60}}
	var rec1: PlayerRecord = PlayerRecord.from_dict(old_cb)
	ok(rec1.stats.has("pass_rush") and rec1.has_complete_stats(), "an old save's corner gets pass_rush (%.1f)" % float(rec1.stats.get("pass_rush", 0.0)))
	var anc: float = NickelRules.anchor(rec1.stats)
	ok(absf(float(rec1.stats["pass_rush"]) - (anc - 2.0)) < 0.01, "...at the anchor minus 2 for a corner")
	var old_wr: PlayerRecord = PlayerRecord.from_dict({"id": "X-2", "name": "Old Receiver", "position": "WR", "stats": {"speed": 90}})
	ok(not old_wr.stats.has("pass_rush"), "a receiver gets no pass_rush")
	# the relabel: a corner with a slot player's build becomes a nickel; the user's own player keeps his position
	var slot_build: Dictionary = {"man_coverage": 66, "zone_coverage": 70, "tackling": 80, "speed": 74, "ball_skills": 62, "awareness": 70, "run_defense": 76, "pass_rush": 86}
	var t1: PlayerRecord = PlayerRecord.from_dict({"id": "X-3", "name": "Slot Guy", "position": "CB", "detail": "CB", "status": "active", "stats": slot_build})
	var t2: PlayerRecord = PlayerRecord.from_dict({"id": "X-4", "name": "User Guy", "position": "CB", "detail": "CB", "status": "active", "stats": slot_build})
	var cover_build: Dictionary = {"man_coverage": 84, "zone_coverage": 80, "tackling": 62, "speed": 92, "ball_skills": 74, "awareness": 72, "run_defense": 55, "pass_rush": 55}
	var t3: PlayerRecord = PlayerRecord.from_dict({"id": "X-5", "name": "Cover Guy", "position": "CB", "detail": "NB", "status": "active", "stats": cover_build})
	var small: Dictionary = {"X-3": t1, "X-4": t2, "X-5": t3}
	var n_changed: int = NickelRules.relabel(small, ["X-4"])
	ok(t1.detail == "NB" and t2.detail == "CB" and t3.detail == "CB" and n_changed == 2, "relabel: slot build -> NB, cover build -> CB, the user unchanged (%s %s %s)" % [t1.detail, t2.detail, t3.detail])
	var flips: int = 0
	for id3 in book:
		var b: PlayerRecord = book[id3]
		if b.position == "CB":
			var before: String = DepthRules.detail_of(b)
			var lean: float = NickelRules.slot_lean(b.stats)
			if (before != "NB" and lean >= NickelRules.TO_NB) or (before == "NB" and lean <= NickelRules.TO_CB):
				flips += 1
	print("the first relabel would change %d of the world's corners" % flips)
	ok(flips <= 10, "the source labels mostly hold on the first relabel")
	# the market: a nickel is priced in his own market, below the outside corners
	ok(Contracts.market_pos(t1) == "NB" and Contracts.market_pos(t3) == "CB", "market position NB / CB")
	ok(float(Contracts.cfg()["top_k"]["NB"]) < float(Contracts.cfg()["top_k"]["CB"]), "the nickel market tops out below the corners'")
	# the depth rules: a nickel starts outside with no penalty, and is favoured at CB3
	ok(DepthRules.fit(t1, "CB_L") == DepthRules.overall_at(t1.stats, "CB"), "a nickel outside: no penalty")
	ok(DepthRules.fit(t1, "CB3") > DepthRules.overall_at(t1.stats, "NB"), "a nickel at CB3: favoured")
	ok(DepthRules.cut_group(t1) == "CB", "a nickel counts as a corner at the cut-down")
	print("nickel_check: passed %d, failed %d" % [passed, failed])
	quit()
