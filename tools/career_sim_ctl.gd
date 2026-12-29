extends SceneTree
## Simulates a whole career, season after season up to the playoffs (not built yet), and prints the player's stats.
##   godot --headless --path . --script res://tools/career_sim.gd -- <position> <letter> <seasons> <seed> [archetype_index] [slot_index]
## The player trains by a fixed plan (technique on his first cluster, installs the playbook, studies film), the coaches
## decide his status, and the bot plays his snaps. The rest of the league is simulated by the real engine.

const BOX_KEYS: Array = ["games", "snaps", "rush_att", "rush_yds", "rush_td", "tgt", "rec", "rec_yds", "rec_td", "drops", "solo", "ast", "tfl", "sacks", "def_ints", "pd", "ff", "fr"]
const REP_ROLES: Array = ["route", "carry", "yac", "block", "rush", "screen", "pursuit"]
var arg_pos: String = "RB"
var arg_letter: String = "B"
var seasons: int = 3
var seed: int = 1
var arch_i: int = 0
var slot_i: int = 0


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	arg_pos = a[0] if a.size() > 0 else "RB"
	arg_letter = a[1] if a.size() > 1 else "B"
	seasons = int(a[2]) if a.size() > 2 else 3
	seed = int(a[3]) if a.size() > 3 else 1
	arch_i = int(a[4]) if a.size() > 4 else 0
	slot_i = int(a[5]) if a.size() > 5 else 0
	_run()
	quit(0)


func _run() -> void:
	InjuryModel.data()["base_hazard"] = 0.0      # no injuries anywhere in the league
	((InjuryModel.data()["practice"]) as Dictionary)["per_player_week"] = 0.0
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var archs: Array = PlayerFactory.archetype_list(arg_pos)
	var slots: Array = PlayerFactory.slots_for(arg_pos)
	var req: Dictionary = {"position": arg_pos, "slot": String(slots[slot_i % slots.size()]), "archetype": String(archs[arch_i % archs.size()]["id"]),
			"points": {}, "letter": arg_letter, "name": "Career Test", "number": 22, "college": "Test State", "height_in": 71, "weight_lb": 215}
	# spend the free points on the archetype's strengths
	var tmpl: Dictionary = PlayerFactory.template_stats(arg_pos, String(req["archetype"]))
	var best: Array = tmpl.keys()
	best.sort_custom(func(x, y): return float(tmpl[x]) > float(tmpl[y]))
	req["points"] = {String(best[0]): 5, String(best[1]): 3}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	var cr: Dictionary = CareerSetup.run_user_combine(st, {"skip": [], "extra": "interviews"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	print("==================== %s: %s, %s, potential %s (%s) ====================" % [rec.name, arg_pos, String(archs[arch_i % archs.size()]["label"]), arg_letter, String(rec.potential["growth"])])
	print("Age 21, overall %d (%s), %d in %d lb. Combine: athletic %.1f / 10, grade %d. %s" % [roundi(CareerProgression.overall(rec)), "start", rec.height_in, rec.weight_lb,
			float(cr["athletic"]), roundi(float(cr["grade"])), st.log[st.log.size() - 1]["text"]])
	print("Rookie contract %d years; starts as: %s\n" % [int(rec.contract["years"]), rec.squad_tier])
	var career: Array = []
	var cluster: String = String(Practice.clusters(arg_pos)[0]["id"])
	for yr in seasons:
		var t0: int = Time.get_ticks_msec()
		CareerSeason.begin(st)
		var team_start: String = st.rosters[rec.team_id].display_name()
		var o_start: float = CareerProgression.overall(rec)
		var attrs_start: Dictionary = rec.stats.duplicate()
		for i in 7:
			CareerSeason.offseason_block(st, "technique", cluster)
		var pre: Dictionary = CareerSeason.preseason_step(st)
		var path: Array = []
		var moves: Array = []
		while st.calendar.is_phase("regular_season"):
			var wk: int = st.calendar.week()
			var fin: Dictionary = CareerSeason.auto_week(st, ["technique"])
			path.append(String(rec.squad_tier).substr(0, 1).to_upper())
			if bool(fin["evaluation"]["changed"]):
				moves.append("week %d: %s" % [wk, fin["evaluation"]["text"]])
		var s: Standings = CareerSeason.standings(st)
		var year: int = int(st.season["year"])
		var line: Dictionary = (st.ledger.get(rec.id, {}) as Dictionary).duplicate()
		var results: Array = st.season["results"]
		var grades: Array = []
		for r in results:
			if int(r["snaps"]) > 0 and float(r["grade"]) > 0.0:
				grades.append(float(r["grade"]))
		print("--------------------------------------------------------------- Season %d (%d), age %d ---------------------------------------------------------------" % [yr + 1, year, rec.age])
		print("%s (%s). Overall %d. Status at cut-down: %s." % [team_start, s.record_text(rec.team_id), roundi(o_start), String(pre["text"])])
		for m in moves:
			print("   %s" % m)
		print("Weekly status (S starter, R role, B backup, P practice squad): %s" % "".join(path))
		_print_stats(st, rec, line, grades, results)
		career.append({"year": year, "team": rec.team_id, "line": line, "grades": grades, "overall": o_start, "tier_end": rec.squad_tier})
		# the playoffs, then the awards
		var po: Dictionary = CareerPlayoffs.auto(st)
		var aw: Dictionary = CareerSeasonEnd.run(st)
		_print_postseason(st, rec, po, aw)
		st.advance()    # awards -> the next season review
		var xp_real: float = rec.xp_bank
		rec.xp_bank = float(CareerProgression.data()["xp"]["full"])      # every archetype enters the offseason with the same banked experience
		var off: Dictionary = CareerOffseason.run(st)
		career[career.size() - 1]["attrs_before"] = attrs_start
		career[career.size() - 1]["attrs_after"] = rec.stats.duplicate()
		career[career.size() - 1]["xp_real"] = xp_real
		if bool(off["retired"]):
			print("\n%s retires after the season (age %d)." % [rec.name, rec.age])
			break
		print("Offseason: overall %d -> %d (age %d). Banked experience was spent. Mastery %d, trust %d.%s   [%.0f s]\n" % [roundi(float(off["before"])), roundi(float(off["after"])), int(off["age"]), roundi(rec.scheme_mastery), roundi(rec.coach_trust),
				(" " + String(off["free_agency"]["text"])) if off.has("free_agency") else "", float(Time.get_ticks_msec() - t0) / 1000.0])
		st.advance()    # season review
		st.advance()    # the league draft
		st.advance()    # free agency
	_print_career(rec, career)
	_print_attrs(career)


func _desc(st: CareerState, id: String) -> String:
	var r: PlayerRecord = st.players[id]
	var l: Dictionary = st.ledger.get(id, {})
	var bits: Array = []
	for k in [["pass_yds", "pass yds"], ["pass_td", "pass TD"], ["rush_yds", "rush yds"], ["rush_td", "rush TD"], ["rec_yds", "rec yds"], ["rec_td", "rec TD"], ["sacks", "sacks"], ["def_ints", "INT"], ["pd", "PD"]]:
		if float(l.get(k[0], 0.0)) > 0:
			bits.append("%d %s" % [roundi(float(l[k[0]])), k[1]])
	var tk: float = float(l.get("solo", 0.0)) + float(l.get("ast", 0.0))
	if tk > 0:
		bits.append("%d tkl" % roundi(tk))
	return "%s (%s %s, ovr %d; %s)" % [r.name, r.team_id, r.position, roundi(CareerProgression.overall(r)), ", ".join(bits)]


func _print_postseason(st: CareerState, rec: PlayerRecord, po: Dictionary, aw: Dictionary) -> void:
	var pl: Dictionary = st.season["playoffs"]
	var rounds: Array = []
	for r in pl["rounds"]:
		for g in r["games"]:
			rounds.append("%s %s %d-%d %s%s" % [String(g["label"]), String(g["home"]), int(g["home_score"]), int(g["away_score"]), String(g["away"]), " (OT)" if bool(g["ot"]) else ""])
	print("Playoffs: " + " | ".join(rounds) + " -> champions: " + String(pl["champion"]))
	for u in po["user"]:
		print("   You played: %s, %s %d-%d, %d snaps" % [String(u["label"]), "won" if bool(u["won"]) else "lost", int(u["us"]), int(u["them"]), int(u["snaps"])])
	for award in ["OPOY", "DPOY", "OROY", "DROY"]:
		if aw["winners"].has(award):
			var c: Array = aw["candidates"][award]
			print("   %s: %s [vote %.0f%%; runner-up %s %.0f%%]" % [award, _desc(st, String(aw["winners"][award])), 100.0 * float(c[0]["share"]), (st.players[c[1]["id"]] as PlayerRecord).name if c.size() > 1 else "-", 100.0 * float(c[1]["share"]) if c.size() > 1 else 0.0])
	var mine: Array = []
	for a in rec.accolades:
		if int(a["season"]) == int(st.season["year"]):
			mine.append(String(a["award"]))
	print("   Your accolades this season: " + (", ".join(mine) if not mine.is_empty() else "none"))
	for g in ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "CB", "S"]:
		var ids: Array = aw["all_pro_1"].get(g, [])
		if g == "QB" or g == "RB" or g == "WR" or g == "DL" or g == "CB":
			print("   All-Pro 1st %s: %s" % [g, " | ".join(ids.map(func(i): return _desc(st, String(i))))])


func _val(line: Dictionary, k: String) -> float:
	return float(line.get(k, 0.0))


func _print_stats(st: CareerState, rec: PlayerRecord, line: Dictionary, grades: Array, results: Array) -> void:
	var g: float = _val(line, "games")
	var avg_grade: float = 0.0
	for x in grades:
		avg_grade += float(x)
	avg_grade /= maxf(float(grades.size()), 1.0)
	var unit: int = 0
	for r in results:
		unit += 1
	print("Games with snaps %d of %d, snaps %d (%.1f a game), mean grade %s" % [roundi(g), results.size(), roundi(_val(line, "snaps")), _val(line, "snaps") / maxf(g, 1.0), ("%.1f" % avg_grade) if not grades.is_empty() else "-"])
	var parts: Array = []
	if _val(line, "rush_att") > 0:
		parts.append("Rushing: %d att, %d yds, %.1f ypc, %d TD" % [roundi(_val(line, "rush_att")), roundi(_val(line, "rush_yds")), _val(line, "rush_yds") / maxf(_val(line, "rush_att"), 1.0), roundi(_val(line, "rush_td"))])
	if _val(line, "tgt") > 0:
		parts.append("Receiving: %d tgt, %d rec (%.0f%%), %d yds, %.1f per rec, %d TD, %d drops" % [roundi(_val(line, "tgt")), roundi(_val(line, "rec")), 100.0 * _val(line, "rec") / maxf(_val(line, "tgt"), 1.0), roundi(_val(line, "rec_yds")), _val(line, "rec_yds") / maxf(_val(line, "rec"), 1.0), roundi(_val(line, "rec_td")), roundi(_val(line, "drops"))])
	var scrim: float = _val(line, "rush_yds") + _val(line, "rec_yds")
	if scrim > 0:
		parts.append("Scrimmage yards: %d, touchdowns: %d" % [roundi(scrim), roundi(_val(line, "rush_td") + _val(line, "rec_td"))])
	if _val(line, "solo") + _val(line, "ast") > 0 or _val(line, "pd") > 0 or _val(line, "def_ints") > 0:
		parts.append("Defense: %d tackles (%d solo, %d assisted), %.1f for loss, %.1f stuffs, %.1f sacks, %d passes defensed, %d INT, %d FF, %d FR" % [roundi(_val(line, "solo") + _val(line, "ast")), roundi(_val(line, "solo")), roundi(_val(line, "ast")), _val(line, "tfl"), _val(line, "stf"), _val(line, "sacks"), roundi(_val(line, "pd")), roundi(_val(line, "def_ints")), roundi(_val(line, "ff")), roundi(_val(line, "fr"))])
	if _val(line, "cov_tgt") > 0:
		parts.append("In coverage: %d targets, %d caught (%.0f%%) for %d yds, %d INT, %d broken up, %d incompletions the QB missed" % [roundi(_val(line, "cov_tgt")), roundi(_val(line, "cov_rec")), 100.0 * _val(line, "cov_rec") / maxf(_val(line, "cov_tgt"), 1.0), roundi(_val(line, "cov_yds")), roundi(_val(line, "cov_int")), roundi(_val(line, "cov_pd")), roundi(_val(line, "cov_missed_by_qb"))])
	if _val(line, "pressures") > 0:
		parts.append("Pressures: %d (and %d allowed)" % [roundi(_val(line, "pressures")), roundi(_val(line, "pressures_allowed"))])
	for p in parts:
		print("   " + String(p))
	var reps: Array = []
	for role in REP_ROLES:
		var n: float = _val(line, "o_" + role)
		if n > 0:
			reps.append("%s %d/%d (%.0f%%)" % [role, roundi(_val(line, "o_%s_w" % role)), roundi(n), 100.0 * _val(line, "o_%s_w" % role) / n])
	if not reps.is_empty():
		print("   Rep results won/total: %s" % ", ".join(reps))
	# league ranks (every player's line is in the ledger) and the accolades that follow from them
	var acc: Array = []
	for key in ["rush_yds", "rush_td", "rec", "rec_yds", "rec_td", "scrim", "tackles", "sacks", "def_ints", "pd"]:
		var mine: float = scrim if key == "scrim" else (_val(line, "solo") + _val(line, "ast") if key == "tackles" else _val(line, key))
		if mine <= 0:
			continue
		var rank: int = 1
		var leader: String = ""
		var leader_v: float = -1.0
		for uid in st.ledger:
			var l2: Dictionary = st.ledger[uid]
			var v: float = (float(l2.get("rush_yds", 0.0)) + float(l2.get("rec_yds", 0.0))) if key == "scrim" else ((float(l2.get("solo", 0.0)) + float(l2.get("ast", 0.0))) if key == "tackles" else float(l2.get(key, 0.0)))
			if uid != rec.id and v > mine:
				rank += 1
			if v > leader_v:
				leader_v = v
				leader = (st.players[uid] as PlayerRecord).name
		var label: Dictionary = {"rush_yds": "rushing yards", "rush_td": "rushing touchdowns", "rec": "receptions", "rec_yds": "receiving yards", "rec_td": "receiving touchdowns", "scrim": "scrimmage yards", "tackles": "tackles", "sacks": "sacks", "def_ints": "interceptions", "pd": "passes defensed"}
		if rank <= 5:
			acc.append("#%d in %s (%d; leader %s %d)" % [rank, label[key], roundi(mine), leader, roundi(leader_v)])
	if acc.is_empty():
		print("   League ranks: none in the top 5 of the league.")
	else:
		print("   League ranks (top 5): " + "; ".join(acc))


func _print_career(rec: PlayerRecord, career: Array) -> void:
	print("\n==================== CAREER TOTALS (regular seasons) ====================")
	var tot: Dictionary = {}
	for c in career:
		for k in c["line"]:
			tot[k] = float(tot.get(k, 0.0)) + float(c["line"][k])
	print("Seasons %d, final age %d, overall %d (started at %d), potential %s, status %s, team %s." % [career.size(), rec.age, roundi(CareerProgression.overall(rec)), roundi(float(career[0]["overall"])), String(rec.potential["letter"]), rec.squad_tier, rec.team_id])
	var path: Array = []
	for c in career:
		path.append("%d: %s %s ovr %d" % [int(c["year"]), String(c["team"]), String(c["tier_end"]), roundi(float(c["overall"]))])
	print("By season: " + " | ".join(path))
	var keys: Array = []
	for k2 in BOX_KEYS:
		if float(tot.get(k2, 0.0)) > 0:
			keys.append("%s %d" % [k2, roundi(float(tot[k2]))])
	print("Totals: " + ", ".join(keys))
	if float(tot.get("rush_att", 0.0)) > 0:
		print("Career rushing: %.2f ypc" % (float(tot["rush_yds"]) / float(tot["rush_att"])))
	if float(tot.get("rec", 0.0)) > 0:
		print("Career receiving: %.1f yards per catch, %.0f%% of targets caught" % [float(tot["rec_yds"]) / float(tot["rec"]), 100.0 * float(tot["rec"]) / float(tot["tgt"])])
	var counts: Dictionary = rec.accolade_counts()
	var acc: Array = []
	for k3 in counts:
		acc.append("%s x%d" % [k3, int(counts[k3])])
	print("Accolades: " + (", ".join(acc) if not acc.is_empty() else "none"))
	var hof: Dictionary = HallOfFame.evaluate(rec)
	print("Hall of Fame score %s (line %s): %s. Parts: %s; seasons %d, peak overall %d." % [str(hof["score"]), str(HallOfFame.cfg()["induct_at"]), String(hof["verdict"]), str(hof["parts"]), int(hof["seasons"]), int(hof["peak"])])


func _print_attrs(career: Array) -> void:
	print("\n==================== ATTRIBUTES (start of season -> after offseason) ====================")
	var keys: Array = career[0]["attrs_before"].keys()
	keys.sort()
	for c in career:
		if not c.has("attrs_after"):
			continue
		var b: Array = []
		for k in keys:
			b.append("%s %d" % [k, roundi(float(c["attrs_after"][k]))])
		print("Season %d (xp real %d): %s" % [int(c["year"]), roundi(float(c["xp_real"])), ", ".join(b)])
