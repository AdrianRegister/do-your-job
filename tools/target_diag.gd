extends SceneTree
## League targets by receiver position: godot --headless --path . --script res://tools/target_diag.gd -- <games>
## NFL 2023-25 (nflverse): target share WR 59% / TE 23% / RB 18%; catch rate WR 62.6% / TE 71.6% / RB 78.1%; yards per target WR 7.9 / TE 7.3 / RB 5.8.
const WorldTeams = preload("res://tools/world_teams.gd")

func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 150
	var teams: Dictionary = WorldTeams.load_teams()   # (PRESET=full: the 32-team career rosters, tools/world_teams.gd)
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var ids: Array = teams.keys()
	ids.sort()
	var tg: Dictionary = {}
	var cm: Dictionary = {}
	var yd: Dictionary = {}
	var inc: Dictionary = {}
	var total_tg: int = 0
	var cb_tg: int = 0
	var cb_cm: int = 0
	var cb_yd: int = 0
	for g in n:
		var gs := GameState.new()
		var t1: Team = teams[ids[g % ids.size()]]
		var t2: Team = teams[ids[(g * 3 + 1) % ids.size()]]
		if t1 == t2:
			t2 = teams[ids[(g + 2) % ids.size()]]
		gs.start(t1, t2, pb, {"seed": 7000 + g})
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and res.target_slot != "" and ["complete", "incomplete", "interception"].has(res.outcome):
				var p: Player = ctx.off_team.player_at(res.target_slot)
				var pos: String = p.pos if p != null else "?"
				tg[pos] = int(tg.get(pos, 0)) + 1
				total_tg += 1
				if res.outcome == "complete":
					cm[pos] = int(cm.get(pos, 0)) + 1
					yd[pos] = int(yd.get(pos, 0)) + res.yards
				# the cornerbacks' share of the targets
				for m in res.matchups:
					if m.role == "route" and m.off_slot == res.target_slot and String(m.def_slot).begins_with("CB"):
						cb_tg += 1
						if res.outcome == "complete":
							cb_cm += 1
							cb_yd += res.yards
			gs.apply_result(ctx, res)
	for pos2 in ["WR", "TE", "RB", "FB"]:
		var t: int = int(tg.get(pos2, 0))
		if t == 0:
			continue
		print("%-2s: %4.1f%% of targets | catch rate %4.1f%% | %4.2f yards per target" % [pos2, 100.0 * t / total_tg, 100.0 * int(cm.get(pos2, 0)) / t, float(yd.get(pos2, 0)) / t])
	print("all: %d targets in %d games; throws covered by a cornerback: %d (%.1f%% caught, %.2f yds per target)" % [total_tg, n, cb_tg, 100.0 * cb_cm / maxi(cb_tg, 1), float(cb_yd) / maxi(cb_tg, 1)])
	quit(0)
