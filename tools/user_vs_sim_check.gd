extends SceneTree
## Same roster, same opponents: the user's own game path (role + bot with default choices) against the league's plain sim.
##   godot --headless --path . --script res://tools/user_vs_sim_check.gd -- <slot> <games per side>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var slot: String = a[0] if a.size() > 0 else "career_3"
	var n: int = int(a[1]) if a.size() > 1 else 60
	var res: Dictionary = CareerSave.load_slot(slot)
	var st: CareerState = res["state"]
	var user: PlayerRecord = st.user_player()
	user.injury = {}
	user.weeks_out = 0.0
	var team: String = user.team_id
	var home: TeamRoster = st.rosters[team]
	home.auto_depth(st.players)
	var pb: Playbook = CareerSeason.pb()
	var opps: Array = []
	for t in st.rosters:
		if t != team and opps.size() < 8:
			opps.append(t)
	var sim_w: int = 0
	var sim_d: int = 0
	var usr_w: int = 0
	var usr_d: int = 0
	for i in n:
		var opp: String = opps[i % opps.size()]
		var is_home: bool = i % 2 == 0
		var h: String = team if is_home else opp
		var aw: String = opp if is_home else team
		var r: Dictionary = GameRunner.play(st.players, st.rosters[h], st.rosters[aw], pb, 5000 + i, false)
		var us: int = int(r["home_score"]) if is_home else int(r["away_score"])
		var them: int = int(r["away_score"]) if is_home else int(r["home_score"])
		sim_w += 1 if us > them else 0
		sim_d += us - them
		var setup: Dictionary = CareerSeason.prepare_user_game(st, 1 + (i % 17), {"home": h, "away": aw, "opp": opp, "is_home": is_home})
		if setup.has("bye"):
			print("bye/inactive: ", setup)
			quit(1)
			return
		CareerSeason.bot_play(setup)
		var gs: GameState = setup["gs"]
		var us2: int = int(gs.score[gs.user_team.id])
		var them2: int = int(gs.score[gs.opp_team.id])
		usr_w += 1 if us2 > them2 else 0
		usr_d += us2 - them2
	print("plain sim    wins %d/%d  avg margin %+.2f" % [sim_w, n, float(sim_d) / n])
	print("user's game  wins %d/%d  avg margin %+.2f" % [usr_w, n, float(usr_d) / n])
	quit(0)
