extends SceneTree
## Phase 3 acceptance: godot --headless --path . --script res://tools/draft_check.gd -- <trials> <seed>
## Creates careers, runs the combine and the draft, and checks: stock follows quality and combine, rookie status follows the
## section 9.2 table, rosters stay valid, saves round trip, auto free agency works.

var passed: int = 0
var failed: int = 0
const POS: Array = ["OL", "TE", "WR", "RB", "DL", "LB", "CB", "S"]


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _new_career(seed: int, pos: String, arch_i: int, letter: String, slot_i: int = 0) -> CareerState:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var archs: Array = PlayerFactory.archetype_list(pos)
	var slots: Array = PlayerFactory.slots_for(pos)
	var req: Dictionary = {"position": pos, "slot": String(slots[slot_i % slots.size()]), "archetype": String(archs[arch_i % archs.size()]["id"]), "points": {},
			"letter": letter, "name": "Test Prospect", "number": 13, "height_in": 74, "weight_lb": 230}
	var made: Dictionary = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())
	var rec: PlayerRecord = made["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	return st


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var trials: int = int(args[0]) if args.size() > 0 else 72
	var seed: int = int(args[1]) if args.size() > 1 else 1
	var letters: Array = CareerPotential.letters()
	var by_letter: Dictionary = {}
	var tiers_by_round: Dictionary = {}      # round -> {tier: count}
	var user_tiers: Dictionary = {}
	var class_picks: Array = []
	var undrafted_users: int = 0
	for t in trials:
		var pos: String = String(POS[t % POS.size()])
		var letter: String = String(letters[(t / POS.size()) % letters.size()])
		var st: CareerState = _new_career(seed * 1000 + t, pos, t, letter, t)
		CareerSetup.start_league(st)
		var eng: DraftEngine = CareerSetup.prepare_draft(st)
		ok(eng.class_ids.size() >= CareerSetup.CLASS_PER_TEAM * st.league.team_count() - 3 and eng.order.size() == st.league.team_count(), "a class of %d and the order has every team in the order" % eng.class_ids.size())
		CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
		var user: PlayerRecord = st.user_player()
		ok(user.combine.has("grade") and user.combine.has("athletic"), "the user ran the combine")
		var done: DraftEngine = CareerSetup.run_draft(st)
		ok(done.done and done.picks.size() == 7 * st.league.team_count(), "all picks were made")
		for tid in st.rosters:
			var r: TeamRoster = st.rosters[tid]
			ok(r.active_ids.size() == 53 and r.practice_ids.size() == 16, "%s is 53 + 16 after the draft (%d + %d)" % [tid, r.active_ids.size(), r.practice_ids.size()])
			ok(r.validate_depth(st.players).is_empty(), "%s depth chart valid after the draft" % tid)
		# every drafted player is on the team that picked him
		var all_on: bool = true
		for pk in done.picks:
			var rc: PlayerRecord = st.players[pk["id"]]
			if rc.team_id != pk["team"] or (rc.status != "active" and rc.status != "practice_squad"):
				all_on = false
			var rd: int = int(pk["round"])
			if not tiers_by_round.has(rd):
				tiers_by_round[rd] = {}
			tiers_by_round[rd][rc.squad_tier] = int(tiers_by_round[rd].get(rc.squad_tier, 0)) + 1
		ok(all_on, "every pick is on his team")
		ok(user.team_id != "" and (user.status == "active" or user.status == "practice_squad"), "the user has a team (%s, %s)" % [user.team_id, user.status])
		ok(user.contract.get("level", "") == "rookie", "the user has a rookie contract")
		if bool(user.draft.get("undrafted", false)):
			undrafted_users += 1
			ok(user.status == "practice_squad", "an undrafted user starts on the practice squad")
		var pick_no: int = int(user.draft["pick"]) if not bool(user.draft.get("undrafted", false)) else 70
		if not by_letter.has(letter):
			by_letter[letter] = []
		by_letter[letter].append(pick_no)
		user_tiers[user.squad_tier] = int(user_tiers.get(user.squad_tier, 0)) + 1
		if t < 3:
			# save and load after the draft
			var rt: CareerState = CareerState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict(), "", true, true)))
			ok(CareerJson.canon(rt.to_dict()) == CareerJson.canon(st.to_dict()), "a career after the draft saves and loads identically")
			ok(rt.rosters.size() == st.league.team_count() and (rt.rosters[user.team_id] as TeamRoster).active_ids == (st.rosters[user.team_id] as TeamRoster).active_ids, "rosters survive a save")
		# rookies by round (all picks)
		for pk2 in done.picks:
			class_picks.append(CareerProgression.overall(st.players[pk2["id"]]))
	print("== User draft slot by potential letter (%d careers; 70 = undrafted) ==" % trials)
	var prev: float = -1.0
	var rows: Array = []
	for l in letters:
		if not by_letter.has(l):
			continue
		var arr: Array = by_letter[l]
		var s: float = 0.0
		for v in arr:
			s += float(v)
		rows.append("%s %.0f (n=%d)" % [l, s / float(arr.size()), arr.size()])
	print(" | ".join(rows))
	print("undrafted users: %d of %d; user squad tiers: %s" % [undrafted_users, trials, str(user_tiers)])
	print("\n== Rookie squad tier by round (all picks) ==")
	var round_ok: bool = true
	for rd2 in range(1, 8):
		var m: Dictionary = tiers_by_round.get(rd2, {})
		var n: int = 0
		for k in m:
			n += int(m[k])
		var share: Callable = func(k: String) -> String: return "%.0f%%" % (100.0 * float(m.get(k, 0)) / float(maxi(n, 1)))
		print("round %d: starter %s, role %s, backup %s, practice squad %s" % [rd2, share.call("starter"), share.call("role"), share.call("backup"), share.call("practice_squad")])
	var r1: Dictionary = tiers_by_round.get(1, {})
	var r7: Dictionary = tiers_by_round.get(7, {})
	var n1: int = 0
	var n7: int = 0
	for k1 in r1:
		n1 += int(r1[k1])
	for k7 in r7:
		n7 += int(r7[k7])
	ok(float(r1.get("starter", 0)) / float(maxi(n1, 1)) >= 0.35, "round 1 picks are often day-one starters")
	ok(float(r7.get("practice_squad", 0)) + float(r7.get("backup", 0)) >= 0.7 * float(maxi(n7, 1)), "round 7 picks are backups or practice squad")
	ok(float(r1.get("practice_squad", 0)) == 0.0, "no first-round pick starts on the practice squad")
	_combine_effect(seed)
	_free_agency(seed)
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


## Same player and same draft randomness: attend everything vs skip everything, many times.
func _combine_effect(seed: int) -> void:
	var n: int = 24
	var attend_stock: float = 0.0
	var skip_stock: float = 0.0
	var hi_grade: float = 0.0
	var lo_grade: float = 0.0
	for i in n:
		var st: CareerState = _new_career(seed * 77 + i, "WR", 1, "B")
		CareerSetup.start_league(st)
		CareerSetup.prepare_draft(st)
		var user: PlayerRecord = st.user_player()
		var a: Dictionary = Combine.run(user, {"skip": [], "extra": "none"}, st.rng())
		var sa: float = Combine.stock(user)
		var b: Dictionary = Combine.run(user, {"skip": ["forty", "bench", "vertical", "broad", "cone", "shuttle"], "extra": "none"}, st.rng())
		var sb: float = Combine.stock(user)
		attend_stock += sa
		skip_stock += sb
		hi_grade += float(a["grade"])
		lo_grade += float(b["grade"])
	print("\n== Combine effect on stock (24 B-potential receivers) ==\nattend everything: grade %.1f, stock %.1f | skip all athletic drills: grade %.1f, stock %.1f" % [hi_grade / n, attend_stock / n, lo_grade / n, skip_stock / n])
	ok(skip_stock < attend_stock + 1.0, "skipping the drills does not raise stock on average")
	# a fast player outtests a slow one
	var fast: Dictionary = {}
	var slow: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var made_f: Dictionary = PlayerFactory.create_user_player("F", {"position": "WR", "slot": "WR1", "archetype": "deep_threat", "points": {"speed": 5}, "letter": "B", "name": "Fast", "number": 1}, rng)
	var made_s: Dictionary = PlayerFactory.create_user_player("S", {"position": "WR", "slot": "WR1", "archetype": "possession", "points": {}, "letter": "B", "name": "Slow", "number": 2}, rng)
	var f_sum: float = 0.0
	var s_sum: float = 0.0
	for i2 in 100:
		var rf: PlayerRecord = made_f["record"]
		var rs: PlayerRecord = made_s["record"]
		f_sum += float(Combine.run_drill(rf, "forty", {"height_in": 73, "weight_lb": 200}, rng)["value"])
		s_sum += float(Combine.run_drill(rs, "forty", {"height_in": 73, "weight_lb": 200}, rng)["value"])
	print("mean 40-yard dash: deep threat %.2f, possession receiver %.2f" % [f_sum / 100.0, s_sum / 100.0])
	ok(f_sum < s_sum, "the speed receiver runs the faster 40")


func _free_agency(seed: int) -> void:
	var st: CareerState = _new_career(seed * 5, "CB", 0, "B")
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "interviews"})
	CareerSetup.run_draft(st)
	var user: PlayerRecord = st.user_player()
	var stayed: int = 0
	var moved: int = 0
	for i in 40:
		var copy_st: CareerState = CareerState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict(), "", true, true)))
		copy_st.rng().seed = 1000 + i
		var u: PlayerRecord = copy_st.user_player()
		var res: Dictionary = AutoFreeAgency.resolve(u, copy_st.players, copy_st.rosters, copy_st.rng())
		if bool(res["stayed"]):
			stayed += 1
			ok(u.team_id == res["from_team"], "re-signed players stay")
		else:
			moved += 1
			ok(u.team_id == res["team"] and u.team_id != res["from_team"], "a player who walks joins another team")
			var tr: TeamRoster = copy_st.rosters[u.team_id]
			ok(tr.active_ids.has(u.id) or tr.practice_ids.has(u.id), "he is on the new roster")
			ok(not (copy_st.rosters[res["from_team"]] as TeamRoster).active_ids.has(u.id), "and off the old one")
			ok(tr.active_ids.size() == 53 and tr.practice_ids.size() == 16, "the new team is still 53 + 16")
		ok(String(u.contract.get("level", "")) == "veteran", "a new (veteran) contract")
	print("\n== Auto free agency, 40 resolutions of one rookie contract (tier %s): %d re-signed, %d moved ==" % [user.squad_tier, stayed, moved])
	ok(stayed > 0 and moved > 0, "both outcomes happen")
