extends SceneTree
## Round 1 of the yearly AI draft by position.  godot --headless --path . --script res://tools/draft_need_check.gd -- <seed>
func _initialize() -> void:
	var args: Array = OS.get_cmdline_user_args()
	var seed_v: int = int(args[0]) if args.size() > 0 else 7
	var st: CareerState = CareerState.new_career("full", seed_v, "draftcheck", 2026)
	CareerSetup.start_league(st)
	var bars: Dictionary = DraftNeed.bars(st.players, st.rosters)
	var qb_before: Dictionary = {}
	for tid in st.rosters:
		qb_before[tid] = TalentFlow.ref_overalls(st.players, {tid: st.rosters[tid]}).get("QB", 0.0)
	var bs: Array = []
	for d in bars:
		bs.append("%s %.0f" % [d, bars[d]])
	print("bars: ", ", ".join(bs))
	PickBook.ensure(st)
	var slots: Array = PickBook.draft_slots(st, st.calendar.year())
	var seq: Array = [st.id_seq]
	TalentFlow.offseason(st.players, st.rosters, st.calendar.year(), st.rng(), seq, [], "", slots, {})
	var r1: Dictionary = {}
	var top10: Array = []
	var qb_r12: int = 0
	var weak_qb_teams: int = 0
	var weak_qb_drafted: int = 0
	var weak: Dictionary = {}
	for tid2 in qb_before:
		if float(qb_before[tid2]) < 78.0:
			weak[tid2] = true
	for id in st.players:
		var p: PlayerRecord = st.players[id]
		if int(p.draft.get("season", 0)) != st.calendar.year() or int(p.draft.get("round", 0)) <= 0 or p.id.begins_with("P") == false:
			continue
		var rd: int = int(p.draft["round"])
		var pk: int = int(p.draft["pick"])
		if rd == 1:
			r1[p.position] = int(r1.get(p.position, 0)) + 1
			if pk <= 10:
				top10.append([pk, p.position, p.draft["team"]])
		if rd <= 2 and p.position == "QB":
			qb_r12 += 1
			if weak.has(p.draft["team"]):
				weak_qb_drafted += 1
	top10.sort_custom(func(a, b): return a[0] < b[0])
	print("seed %d round1 by position: %s" % [seed_v, str(r1)])
	print("top10: ", str(top10.map(func(t): return "%d %s" % [t[0], t[1]])))
	print("QBs in rounds 1-2: %d  (by teams with a QB starter < 78: %d of %d such teams)" % [qb_r12, weak_qb_drafted, weak.size()])
	quit(0)
