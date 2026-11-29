extends SceneTree
## One-off repair: players on a roster-filler minimum deal who are good enough to start there are released to the market, which
## then signs them at a real price (the save loads, the fix is applied and it is saved).  CAREER_SLOT=career_1
func _initialize() -> void:
	var slot: String = OS.get_environment("CAREER_SLOT")
	var r: Dictionary = CareerSave.load_slot(slot)
	if not bool(r["ok"]):
		print("FIX: cannot load ", r["error"])
		quit(1)
		return
	var st: CareerState = r["state"]
	var minimum: int = Contracts.min_salary_k(st.calendar.year())
	var flagged: Array = []
	for tid in st.rosters:
		var ro: TeamRoster = st.rosters[tid]
		for id in ro.active_ids + ro.practice_ids:
			var rec: PlayerRecord = st.players[id]
			if id == st.user_player_id or int(rec.contract.get("salary_k", 0)) > minimum or String(rec.contract.get("level", "")) != "veteran":
				continue
			var gap: float = CareerProgression.overall(rec) - RookieStatus.weakest_starter(ro, st.players, DepthRules.detail_of(rec))
			if gap >= 3.0 and CareerProgression.overall(rec) >= 70.0:
				flagged.append(rec)
	for rec2 in flagged:
		print("FIX: ", rec2.name, " ", rec2.position, " ", roundi(CareerProgression.overall(rec2)), " on ", rec2.team_id, " ", rec2.status, " $", rec2.contract.get("salary_k"), "k")
		FreeAgency.release(st, rec2, "filler")
	var signed: int = 0
	for i in 2:
		signed += FreeAgency.second_market(st)
	InjuryCare.maintain_rosters(st)
	for rec3 in flagged:
		print("FIX: -> ", rec3.name, " now ", rec3.status, " ", rec3.team_id, " ", Contracts.describe(rec3.contract) if rec3.team_id != "" else "free agent")
	print("FIX: signed ", signed, " in the market")
	var out: Dictionary = CareerSave.save(st, slot)
	print("FIX: saved ", out["ok"], " loads: ", CareerSave.load_slot(slot)["ok"])
	quit(0)
