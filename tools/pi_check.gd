extends SceneTree
## Pass interference rate: sims Quick Game style games (all AI) and prints accepted DPI a team a game (NFL 2023-25: 0.51), the average
## spot-foul yards, how many came on a rep the defender lost vs won, by throw depth and by defender position, declined flags on catches,
## plus points a team a game and the completion rate (to watch for drift).
## godot --headless --path . --script res://tools/pi_check.gd -- [games]


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 40
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var n_dpi: int = 0
	var yds: int = 0
	var max_y: int = 0
	var lost: int = 0
	var by_cls := {}
	var by_pos := {}
	var declined: int = 0
	var goal: int = 0
	var pts: int = 0
	var att: int = 0
	var comp: int = 0
	var incomp: int = 0
	var inc_by := {}
	var mismatch: int = 0
	var tot_pen: int = 0
	var tot_pen_y: int = 0
	var opi := {"n": 0, "lost": 0, "declined": 0, "wiped_catch": 0, "WR": 0, "TE": 0}
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 7100 + g})
		var mine := {a.id: [0, 0, 0, 0], b.id: [0, 0, 0, 0]}      # an independent count by the team that fouled: [flags, yards, dpi, opi]
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var ball: int = ctx.ball_on
			var off_before: Team = gs.offense
			var conv_try: bool = gs.conv_team != null
			gs.apply_result(ctx, res)
			if ctx.kind == "scrimmage" and res.outcome == "penalty" and not conv_try:
				var fid: String = ctx.def_team.id if res.penalty_on_defense() else ctx.off_team.id
				mine[fid][0] += 1
				mine[fid][1] += absi(gs.ball_on - ball) if gs.offense == off_before else 0
				if res.penalty_kind == "pi":
					mine[fid][2] += 1
				elif res.penalty_kind == "opi":
					mine[fid][3] += 1
			if ctx.kind != "scrimmage":
				continue
			for ln in res.lines:
				if String(ln).contains("the offense declines it"):
					declined += 1
				if String(ln).contains("offensive pass interference, but the defense declines"):
					opi["declined"] += 1
				if String(ln).contains("The catch is wiped out"):
					opi["wiped_catch"] += 1
			if res.outcome == "penalty" and res.penalty_kind == "opi":
				opi["n"] += 1
				var rp: Player = ctx.off_team.player_at(res.penalty_slot)
				opi[rp.pos] = int(opi.get(rp.pos, 0)) + 1
				for m in res.matchups:
					if m.role == "route" and m.off_slot == res.penalty_slot and not m.won:
						opi["lost"] += 1
			match res.outcome:
				"complete":
					att += 1
					comp += 1
					for m in res.matchups:
						if m.role == "route" and m.off_slot == res.target_slot:
							var k3: String = "C" + ("W" if m.won else "L") + ":" + (m.off_player.pos if m.off_player != null else "?")
							inc_by[k3] = int(inc_by.get(k3, 0)) + 1
				"incomplete", "interception":
					att += 1
					incomp += 1
					for m in res.matchups:
						if m.role == "route" and m.off_slot == res.target_slot:
							var k2: String = ("W" if m.won else "L") + ":" + String(m.meta.get("class", "?")) + ":" + (m.off_player.pos if m.off_player != null else "?")
							inc_by[k2] = int(inc_by.get(k2, 0)) + 1
			if res.outcome == "penalty" and res.penalty_kind == "pi":
				n_dpi += 1
				yds += res.yards
				max_y = maxi(max_y, res.yards)
				if ball + res.yards >= 99:
					goal += 1
				var tm: Matchup = null
				for m in res.matchups:
					if m.role == "route" and m.off_slot == res.target_slot:
						tm = m
				if tm != null:
					if tm.won:
						lost += 1
					var c: String = String(tm.meta.get("class", "?"))
					by_cls[c] = int(by_cls.get(c, 0)) + 1
				var dp: Player = ctx.def_team.player_at(res.penalty_def)
				var pos: String = dp.pos if dp != null else "?"
				if res.penalty_def.begins_with("S") or res.penalty_def.begins_with("FS") or res.penalty_def.begins_with("SS"):
					pos = "S"
				elif res.penalty_def.begins_with("CB") or res.penalty_def.begins_with("NB"):
					pos = "CB"
				by_pos[pos] = int(by_pos.get(pos, 0)) + 1
		for t in [a, b]:
			pts += int(gs.score[t.id])
			var ts: Dictionary = gs.tracker.teams[t.id]
			var got: Array = [int(ts["penalties"]), int(ts["pen_yds"]), int(ts["dpi"]), int(ts["opi"])]
			if got != mine[t.id]:
				mismatch += 1
				print("  MISMATCH game %d %s: tracker %s vs loop %s" % [g + 1, t.id, str(got), str(mine[t.id])])
			tot_pen += got[0]
			tot_pen_y += got[1]
	var tg: float = 2.0 * games
	print("games %d | DPI %d = %.2f a team a game (NFL 0.51, 15.1 yds) | avg %.1f yds, max %d | inside the 1-yard line %d" % [games, n_dpi, n_dpi / tg, float(yds) / maxf(n_dpi, 1), max_y, goal])
	print("  defender lost the rep %d (%.0f%%) | by depth %s | by defender %s | declined on catches %d (%.2f a team a game)" % [lost, 100.0 * lost / maxf(n_dpi, 1), str(by_cls), str(by_pos), declined, declined / tg])
	print("  DPI per incompletion %.1f%% | comp %.1f%% | points a team a game %.1f" % [100.0 * n_dpi / maxf(incomp + n_dpi, 1), 100.0 * comp / maxf(att, 1), pts / tg])
	print("  OPI %d = %.2f a team a game (NFL 0.12) | on lost routes %d (%.0f%%) | catches wiped %d | declined %d | %s" % [opi["n"], opi["n"] / tg, opi["lost"], 100.0 * opi["lost"] / maxf(opi["n"], 1), opi["wiped_catch"], opi["declined"], str(opi)])
	print("  bookkeeping: %d team-games mismatched | all penalties %.2f a team a game, %.1f yds (scrimmage only)" % [mismatch, tot_pen / tg, tot_pen_y / tg])
	print("  incompletions by target rep (W = receiver won) %s" % str(inc_by))
	quit(0)
