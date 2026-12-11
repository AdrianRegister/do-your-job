extends SceneTree
## Does the coaches' tier rule agree with the depth chart?  godot --headless --path . --script res://tools/tier_check.gd -- <slot>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var st: CareerState = CareerSave.load_slot(a[0] if a.size() > 0 else "career_3")["state"]
	var user: PlayerRecord = st.user_player()
	var r: TeamRoster = st.rosters[user.team_id]
	print("before: %s %s slot %s ; TE1 %s TE2 %s" % [user.name, user.squad_tier, user.slot, st.players[r.depth["TE"]].name, st.players[r.depth["TE2"]].name])
	for t in ["starter", "role", "backup"]:
		print("  gap for %s: %+.1f vs %s" % [t, CoachEval.gap_for(user, st.players, r, t), (CoachEval.rival_for(user, st.players, r, t) as PlayerRecord).name if CoachEval.rival_for(user, st.players, r, t) != null else "nobody"])
	var pre: Dictionary = CoachEval.preseason(user, st.players, r)
	print("preseason: ", pre["text"], " -> ", user.squad_tier, " slot ", user.slot)
	print("TE1 %s  TE2 %s  TE3 %s" % [st.players[r.depth["TE"]].name, st.players[r.depth["TE2"]].name, st.players[r.depth["TE3"]].name])
	for id in r.active_ids:
		var p: PlayerRecord = st.players[id]
		if p.position == "TE":
			print("   %-18s %3d  %s" % [p.name, roundi(CareerProgression.overall(p)), p.squad_tier])
	# league-wide: a player who would hold a starting slot by the rule is a starter on the auto depth chart (and the reverse), every position
	var agree: int = 0
	var off: int = 0
	var by: Dictionary = {}
	for tid in st.rosters:
		var ro: TeamRoster = st.rosters[tid]
		ro.pinned = {}
		ro.benched = []
		ro.auto_depth(st.players)
		for id2 in ro.active_ids:
			var p2: PlayerRecord = st.players[id2]
			if DepthRules.SPECIALISTS.has(DepthRules.detail_of(p2)):
				continue
			var by_rule: bool = CoachEval.gap_for(p2, st.players, ro, "starter") >= 0.0
			var in_chart: bool = ro.depth.values().has(id2) and DepthRules.BASE_SLOTS.has(ro.depth.find_key(id2))
			if by_rule == in_chart:
				agree += 1
			else:
				off += 1
				var d: String = DepthRules.detail_of(p2)
				by[d] = int(by.get(d, 0)) + 1
	print("rule vs auto depth chart: agree %d, differ %d  %s" % [agree, off, str(by)])
	quit(0)
