extends SceneTree
## Payrolls and the market of a fresh 32-team league.  godot --headless --path . --script res://tools/cap_check.gd
func _initialize() -> void:
	var st: CareerState = CareerState.new_career("full", 7, "capcheck", 2026)
	CareerSetup.start_league(st)
	var cap: int = Contracts.cap_k(st.calendar.year())
	print("cap %s  scale %d%%" % [Contracts.money(cap), int(st.settings.get("salary_scale", 0))])
	var shares: Array = []
	for tid in st.rosters:
		shares.append([float(Contracts.payroll_k(st, tid)) / float(cap), tid])
	shares.sort_custom(func(a, b): return a[0] < b[0])
	print("payroll share  min %.2f %s  median %.2f  max %.2f %s" % [shares[0][0], shares[0][1], shares[shares.size() / 2][0], shares[-1][0], shares[-1][1]])
	var by_pos: Dictionary = {}
	for pid in st.players:
		var rec: PlayerRecord = st.players[pid]
		if rec.team_id == "" or not Contracts.has_deal(rec):
			continue
		var mp: String = Contracts.market_pos(rec)      # (a nickel corner has his own market)
		if not by_pos.has(mp):
			by_pos[mp] = []
		by_pos[mp].append(int(rec.contract["salary_k"]))
	for pos in by_pos:
		var arr: Array = by_pos[pos]
		arr.sort()
		print("%-3s n %4d  min %s  median %s  p90 %s  max %s" % [pos, arr.size(), Contracts.money(arr[0]), Contracts.money(arr[arr.size() / 2]), Contracts.money(arr[int(arr.size() * 0.9)]), Contracts.money(arr[-1])])
	var tops: Array = []
	for pid2 in st.players:
		var r2: PlayerRecord = st.players[pid2]
		if r2.team_id != "" and Contracts.has_deal(r2):
			tops.append([int(r2.contract["salary_k"]), "%s %s %s %d ovr age %d, %s" % [r2.name, r2.position, r2.team_id, roundi(CareerProgression.overall(r2)), r2.age, Contracts.describe(r2.contract)]])
	tops.sort_custom(func(a, b): return a[0] > b[0])
	for i in 8:
		print(tops[i][1])
	print("pick 1 %s  pick 32 %s  pick 64 %s  pick 224 %s" % [Contracts.money(Contracts.rookie_salary_k(1, 2026)), Contracts.money(Contracts.rookie_salary_k(32, 2026)), Contracts.money(Contracts.rookie_salary_k(64, 2026)), Contracts.money(Contracts.rookie_salary_k(224, 2026))])
	quit(0)
