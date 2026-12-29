extends SceneTree
## Controlled test of one stat: both starters of the given slots get +delta on the stat for the team being tested, the same seeded games
## are played with and without it, and the opponent offense's numbers against that team are compared.
## godot --headless --path . --script res://tools/stat_effect.gd -- <stat> <slot,slot,..> <delta> [games per team] [side defense|offense]
## PRESET=full plays the 32-team career rosters (tools/world_teams.gd) instead of the six Quick Game teams.
## Prints one line: EFFECT {stat, slots, delta, n, then per metric: control, treated, diff, se}.
const WorldTeams = preload("res://tools/world_teams.gd")
const METRICS: Array = ["points", "pass_ypa", "comp_pct", "int_pct", "sack_pct", "run_ypc", "explosive_pct", "yards_play", "tackles_slots", "missed_slots", "ints_slots", "pbu_slots"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var stat: String = args[0]
	var slots: PackedStringArray = args[1].split(",")
	var delta: float = float(args[2])
	var games: int = int(args[3]) if args.size() > 3 else 100
	var side: String = args[4] if args.size() > 4 else "defense"
	var teams: Dictionary = WorldTeams.load_teams()
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var ids: Array = teams.keys()
	ids.sort()
	var base: Dictionary = {}
	var treat: Dictionary = {}
	for arm in [0, 1]:
		var acc: Dictionary = {}
		var per_game: Array = []
		for i in ids.size():
			var tid: String = ids[i]
			var t: Team = teams[tid]
			var orig: Dictionary = {}
			if arm == 1:
				for sl in slots:
					var p: Player = t.player_at(String(sl))
					orig[sl] = float(p.stats.get(stat, 50.0))
					p.stats[stat] = clampf(float(orig[sl]) + delta, 1.0, 99.0)
			for g in games:
				var oid: String = ids[(i + 1 + g) % ids.size()]
				if oid == tid:
					oid = ids[(i + 2 + g) % ids.size()]
				var gs := GameState.new()
				var seed_v: int = 777 + i * 100003 + g * 131
				if side == "defense":
					gs.start(t, teams[oid], pb, {"seed": seed_v})
				else:
					gs.start(teams[oid], t, pb, {"seed": seed_v})
				var sums: Dictionary = {}
				var guard: int = 0
				while not gs.game_over and guard < 500:
					guard += 1
					var ctx: PlayContext = gs.prepare_play()
					var res: PlayResult = gs.execute(ctx)
					gs.apply_result(ctx, res)
					if ctx.kind != "scrimmage":
						continue
					var mine_on_def: bool = (ctx.def_team == t) if side == "defense" else (ctx.off_team == t)
					if not mine_on_def:
						continue
					var is_pass: bool = String(ctx.off_call["type"]) != "run"
					sums["plays"] = float(sums.get("plays", 0.0)) + 1.0
					sums["yards"] = float(sums.get("yards", 0.0)) + float(res.yards if res.outcome != "interception" and res.outcome != "penalty" else 0)
					if res.explosive:
						sums["expl"] = float(sums.get("expl", 0.0)) + 1.0
					if is_pass:
						if res.outcome == "sack":
							sums["sacks"] = float(sums.get("sacks", 0.0)) + 1.0
						elif res.outcome == "complete" or res.outcome == "incomplete" or res.outcome == "interception":
							sums["att"] = float(sums.get("att", 0.0)) + 1.0
							if res.outcome == "complete":
								sums["comp"] = float(sums.get("comp", 0.0)) + 1.0
								sums["pyds"] = float(sums.get("pyds", 0.0)) + float(res.yards)
							elif res.outcome == "interception":
								sums["ints"] = float(sums.get("ints", 0.0)) + 1.0
						sums["db"] = float(sums.get("db", 0.0)) + 1.0
					elif res.outcome == "run" or res.outcome == "fumble_lost":
						sums["runs"] = float(sums.get("runs", 0.0)) + 1.0
						sums["ryds"] = float(sums.get("ryds", 0.0)) + float(res.yards)
					for sl2 in slots:
						var rsl: String = ctx.real_d(String(sl2)) if side == "defense" else ctx.real_o(String(sl2))
						if res.tackler_slot == rsl and side == "defense":
							sums["tk"] = float(sums.get("tk", 0.0)) + 1.0
						if res.broken.has(rsl):
							sums["miss"] = float(sums.get("miss", 0.0)) + 1.0
						if res.int_by == rsl:
							sums["int_s"] = float(sums.get("int_s", 0.0)) + 1.0
						if res.defended_by == rsl:
							sums["pbu_s"] = float(sums.get("pbu_s", 0.0)) + 1.0
				var opp_pts: float = float(gs.score[teams[oid].id]) if side == "defense" else float(gs.score[t.id])
				var row: Dictionary = {"points": opp_pts}
				row["pass_ypa"] = float(sums.get("pyds", 0.0)) / maxf(float(sums.get("att", 0.0)), 1.0)
				row["comp_pct"] = 100.0 * float(sums.get("comp", 0.0)) / maxf(float(sums.get("att", 0.0)), 1.0)
				row["int_pct"] = 100.0 * float(sums.get("ints", 0.0)) / maxf(float(sums.get("att", 0.0)), 1.0)
				row["sack_pct"] = 100.0 * float(sums.get("sacks", 0.0)) / maxf(float(sums.get("db", 0.0)), 1.0)
				row["run_ypc"] = float(sums.get("ryds", 0.0)) / maxf(float(sums.get("runs", 0.0)), 1.0)
				row["explosive_pct"] = 100.0 * float(sums.get("expl", 0.0)) / maxf(float(sums.get("plays", 0.0)), 1.0)
				row["yards_play"] = float(sums.get("yards", 0.0)) / maxf(float(sums.get("plays", 0.0)), 1.0)
				row["tackles_slots"] = float(sums.get("tk", 0.0))
				row["missed_slots"] = float(sums.get("miss", 0.0))
				row["ints_slots"] = float(sums.get("int_s", 0.0))
				row["pbu_slots"] = float(sums.get("pbu_s", 0.0))
				per_game.append(row)
			if arm == 1:
				for sl3 in slots:
					(t.player_at(String(sl3)) as Player).stats[stat] = orig[sl3]
		acc["rows"] = per_game
		if arm == 0:
			base = acc
		else:
			treat = acc
	var out: Dictionary = {"stat": stat, "slots": Array(slots), "delta": delta, "n": (base["rows"] as Array).size(), "m": {}}
	for mk in METRICS:
		var a: Array = []
		var b: Array = []
		for r in base["rows"]:
			a.append(float(r[mk]))
		for r in treat["rows"]:
			b.append(float(r[mk]))
		var ma: float = _mean(a)
		var mb: float = _mean(b)
		var d: Array = []
		for k in a.size():
			d.append(float(b[k]) - float(a[k]))
		var se: float = sqrt(_var(d) / float(maxi(d.size(), 1)))
		out["m"][mk] = [snappedf(ma, 0.001), snappedf(mb, 0.001), snappedf(mb - ma, 0.001), snappedf(se, 0.001)]
	print("EFFECT " + JSON.stringify(out))
	quit()


func _mean(a: Array) -> float:
	var s: float = 0.0
	for v in a:
		s += float(v)
	return s / float(maxi(a.size(), 1))


func _var(a: Array) -> float:
	var m: float = _mean(a)
	var s: float = 0.0
	for v in a:
		s += (float(v) - m) * (float(v) - m)
	return s / float(maxi(a.size() - 1, 1))
