extends SceneTree
## The user's side of trades, free agency, extensions and cuts, plus save/load.  godot --headless --path . --script res://tools/contract_flow_check.gd
var fails: int = 0


func ok(c: bool, msg: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", msg)


func _in_rosters(st: CareerState, id: String) -> int:
	var n: int = 0
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		n += r.active_ids.count(id) + r.practice_ids.count(id) + r.ir_ids.count(id)
	return n


func _initialize() -> void:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 5)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": PlayerFactory.archetype_list("CB")[0]["id"], "points": {}, "letter": "B", "name": "Flow Tester", "number": 21, "college": "Test State", "height_in": 72, "weight_lb": 195}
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
	CareerSeason.begin(st)
	var year: int = st.calendar.year()
	print("user: %s on %s, %s" % [rec.name, rec.team_id, Contracts.describe(rec.contract)])
	ok(Contracts.has_deal(rec) and String(rec.contract["level"]) == "rookie", "the drafted user has a rookie deal")
	# --- a trade of the user's player
	var old_team: String = rec.team_id
	var buyer: String = ""
	for t in st.rosters:
		if t != old_team:
			buyer = String(t)
			break
	var pk: Dictionary = PickBook.owned(st, buyer)[0]
	var tr: Dictionary = TradeEngine._execute(st, buyer, old_team, rec.id, [{"kind": "pick", "ref": pk, "sv": 100.0, "bv": 100.0, "sal": 0}], 3)
	ok(not tr.is_empty() and rec.team_id == buyer, "the user was traded to the buyer")
	ok(_in_rosters(st, rec.id) == 1, "he is on exactly one roster (%d)" % _in_rosters(st, rec.id))
	ok(String(pk["owner"]) == old_team, "the pick changed hands")
	ok(st.settings.has("trade_notice"), "a notice is waiting for the user")
	print("notice: ", st.settings["trade_notice"])
	# --- extension after season 3
	rec.contract["years"] = 1
	var ext: Dictionary = FreeAgency.extension_offer(st)
	print("extension offer: ", ext)
	if not ext.is_empty():
		FreeAgency.user_extension(st, true)
		ok(String(rec.contract["level"]) == "veteran" and int(rec.contract["years"]) >= 1, "the extension replaced the rookie deal")
	# --- contract over: offers
	rec.contract["years"] = 0
	var data: Dictionary = FreeAgency.user_offers(st)
	print("offers: ", data["offers"].size())
	for o in data["offers"]:
		print("   %s %s x %d as %s" % [o["team"], Contracts.money(int(o["salary_k"])), int(o["years"]), o["tier"]])
	ok(data["offers"].size() > 0, "there are offers")
	var txt: String = FreeAgency.user_accept(st, FreeAgency.user_best_index(st))
	print(txt)
	ok(rec.status != "free_agent" and rec.team_id != "" and int(rec.contract["years"]) > 0, "he signed")
	ok(_in_rosters(st, rec.id) == 1, "still on exactly one roster after signing")
	# --- cut
	FreeAgency.release(st, rec, "play")
	ok(rec.status == "free_agent" and rec.team_id == "" and not Contracts.has_deal(rec), "a cut voids the contract")
	ok(_in_rosters(st, rec.id) == 0, "a cut player is on no roster")
	var d2: Dictionary = FreeAgency.user_offers(st)
	ok(d2["offers"].size() > 0, "offers after a cut")
	FreeAgency.user_accept(st, 0)
	ok(rec.team_id != "" and _in_rosters(st, rec.id) == 1, "signed again after the cut")
	# --- the cap
	var some: String = String(st.rosters.keys()[0])
	for id in (st.rosters[some] as TeamRoster).active_ids:
		var p: PlayerRecord = st.players[id]
		if id != rec.id:
			p.contract["salary_k"] = int(int(p.contract["salary_k"]) * 1.5)
	var before: int = Contracts.payroll_k(st, some)
	var cut: Array = FreeAgency.comply(st)
	print("cap squeeze: %s -> %s, %d players cut (cap %s)" % [Contracts.money(before), Contracts.money(Contracts.payroll_k(st, some)), cut.size(), Contracts.money(Contracts.cap_k(year))])
	ok(Contracts.payroll_k(st, some) <= Contracts.cap_k(year), "comply brings the team under the cap")
	# --- the picks
	ok(st.picks.size() == st.rosters.size() * PickBook.ROUNDS * PickBook.HORIZON, "every team has picks for %d drafts (%d)" % [PickBook.HORIZON, st.picks.size()])
	var slots: Array = PickBook.draft_slots(st, PickBook.last_draft_season(st) + 1)
	ok(slots.size() == st.rosters.size() * PickBook.ROUNDS, "a draft has %d picks" % slots.size())
	# --- save and load
	st.settings["fa_offers"] = {"year": year, "offers": [{"team": some, "salary_k": 1000, "years": 2, "tier": "backup", "gap": 1.0, "interest": 2.0}]}
	var back: CareerState = CareerState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	ok(back.picks.size() == st.picks.size() and back.gms.size() == st.gms.size(), "picks and GMs survive a save")
	ok(int(back.user_player().contract.get("salary_k", 0)) == int(rec.contract["salary_k"]), "the contract survives a save")
	ok(back.settings.has("fa_offers") and back.settings.has("moved"), "pending offers survive a save")
	print("DONE fails=%d" % fails)
	quit(1 if fails > 0 else 0)
