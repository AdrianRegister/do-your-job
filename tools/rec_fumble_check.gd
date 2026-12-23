extends SceneTree
## Fumbles after the catch (rules.rec_fumble): sims Quick Game style games and prints the rate per completion that ended in a tackle,
## the share the defense recovered, the share from big hits over the middle, and the rate by receiver position (NFL 2023-25: 1.0%
## of catches fumbled, 0.52% lost). Also checks the shape of every fumble result, and the books: team completions and yards (a
## catch fumbled away still counts), the QB is never "sacked" on one, and the players' scrimmage fumbles (fum / fum_lost).
## Then plays games as a human WR, TE, RB, LB and S (the grade, notes and recap rows run for real) and checks that the role's own
## fumble count agrees with his box score, and that a fumble note shows up.
## godot --headless --path . --script res://tools/rec_fumble_check.gd -- [games] [seed base, default 7100] [noroles]

var ok: bool = true


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 40
	var seed0: int = int(cl[1]) if cl.size() > 1 else 7100
	var roles: bool = not (cl.size() > 2 and cl[2] == "noroles")
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var n_comp: int = 0
	var n_fum: int = 0
	var n_lost: int = 0
	var n_big: int = 0
	var n_forced: int = 0
	var by_pos: Dictionary = {}      # pos -> [catches, fumbles]
	var run_att: int = 0
	var run_fum: int = 0
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": seed0 + g})
		var mine := {}      # team id -> [completions, pass yards, fumbles, fumbles lost, sacks (QB "sacked")], counted here from the results
		for t in [a, b]:
			mine[t.id] = [0, 0, 0, 0, 0]
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var off: Team = gs.offense
			var conv_try: bool = gs.conv_team != null
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage":
				continue
			if not conv_try:
				var mt: Array = mine[off.id]
				if res.pass_outcome() == "complete":
					mt[0] += 1
					mt[1] += res.yards
				if res.fumbler_slot() != "":
					mt[2] += 1
					if res.outcome == "fumble_lost":
						mt[3] += 1
				if String(ctx.off_call["type"]) == "pass" and (res.outcome == "sack" or (res.outcome == "fumble_lost" and not res.rec_fumble)):
					mt[4] += 1
			if String(ctx.off_call["type"]) == "run" and (res.outcome == "run" or res.outcome == "fumble_lost"):
				run_att += 1
				if res.lines.has("FUMBLE!"):
					run_fum += 1
			var caught: bool = res.outcome == "complete" or res.rec_fumble
			if not caught or String(ctx.off_call["type"]) != "pass" or res.scramble:
				continue
			if res.touchdown or res.tackler_slot == "":
				continue
			var pos: String = off.player_at(res.target_slot).pos if res.target_slot != "" else "?"
			if not by_pos.has(pos):
				by_pos[pos] = [0, 0]
			by_pos[pos][0] += 1
			n_comp += 1
			if res.rec_fumble:
				n_fum += 1
				by_pos[pos][1] += 1
				if not res.lines.has("FUMBLE!"):
					ok = false
					print("  BAD: rec_fumble without a FUMBLE! line")
				if res.outcome == "fumble_lost":
					n_lost += 1
					if res.recovered_by == "":
						ok = false
						print("  BAD: lost with no recoverer")
				elif res.outcome != "complete":
					ok = false
					print("  BAD: outcome %s" % res.outcome)
				if res.forced_by != "":
					n_forced += 1
				for l in res.lines:
					if String(l).contains("after the catch and the ball comes out"):
						n_big += 1
				if n_fum <= 6 and OS.get_environment("SAMPLES") != "0":
					print("  sample: " + " | ".join(res.lines))
			elif res.lines.has("FUMBLE!"):
				ok = false
				print("  BAD: a FUMBLE! line on a completion without rec_fumble")
		for t in [a, b]:
			var ts: Dictionary = gs.tracker.teams[t.id]
			var pl: Array = [0, 0, 0]      # players' fum, fum_lost, sacked
			for k in gs.tracker.players:
				var d: Dictionary = gs.tracker.players[k]
				if String(d["team"]) == t.id:
					pl[0] += int(d["fum"])
					pl[1] += int(d["fum_lost"])
					pl[2] += int(d["sacked"])
			var got: Array = [int(ts["pass_comp"]), int(ts["pass_yds"]), pl[0], pl[1], pl[2]]
			if got != mine[t.id] or int(ts["fumbles_lost"]) != pl[1] or int(ts["sacks_taken"]) != pl[2]:      # (a strip sack is a team sack too)
				ok = false
				print("  BOOKS %s game %d: tracker %s (team fumbles lost %d, sacks %d) vs loop %s" % [t.id, g + 1, str(got), int(ts["fumbles_lost"]), int(ts["sacks_taken"]), str(mine[t.id])])
	print("completions tackled %d  fumbled %d (%.2f%%)  lost %d (%.0f%% of fumbles)  forced %d  big hits %d" % [n_comp, n_fum,
			100.0 * n_fum / maxf(n_comp, 1), n_lost, 100.0 * n_lost / maxf(n_fum, 1), n_forced, n_big])
	for p in by_pos:
		print("  %-3s catches %5d  fumbles %3d (%.2f%%)" % [p, by_pos[p][0], by_pos[p][1], 100.0 * by_pos[p][1] / maxf(by_pos[p][0], 1)])
	print("runs %d  fumbles %d (%.2f%%)  (for comparison)" % [run_att, run_fum, 100.0 * run_fum / maxf(run_att, 1)])
	print("RAW comp=%d fum=%d lost=%d big=%d forced=%d runs=%d runfum=%d games=%d" % [n_comp, n_fum, n_lost, n_big, n_forced, run_att, run_fum, games])
	if n_comp == 0 or n_fum == 0:
		ok = false
	if roles:
		_role_pass(teams, pb, games)
	print("OK" if ok else "FAILED")
	quit(0 if ok else 1)


func _role_pass(teams: Dictionary, pb: Playbook, games: int) -> void:
	var rf: Dictionary = pb.rules["rec_fumble"]
	var keep: float = float(rf["p"])
	rf["p"] = 0.05      # (many more of them, so every role sees some)
	var ids: Array = teams.keys()
	for spec in [["WR", "WR1"], ["TE", "TE"], ["RB", "RB"], ["LB", "LB_M"], ["S", "S_F"]]:
		var tot := {"fum": 0, "box": 0, "notes": 0, "ff": 0}
		for g in maxi(games / 4, 4):
			var a: Team = teams[ids[(3 * g) % ids.size()]]
			var b: Team = teams[ids[(3 * g + 1) % ids.size()]]
			var gs := GameState.new()
			gs.start(a, b, pb, {"seed": 9100 + g})
			var role: PlayerRole = RoleRegistry.create(String(spec[0]), a, String(spec[1]))
			gs.role = role
			var seen: Dictionary = {}
			var guard: int = 0
			while not gs.game_over and guard < 400:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				var at_slot: Player = a.player_at(String(spec[1]))
				if at_slot != null and not role.on_bench():
					seen["%s:%s" % [at_slot.team_id, at_slot.full_name]] = true      # (an injury or a rest puts someone else in his slot)
				gs.apply_result(ctx, res)
				if res.rec_fumble and (res.target_slot == String(spec[1]) or res.forced_by == String(spec[1])):
					var mres: Dictionary = role.momentum_delta(ctx, res)
					if String(mres.get("note", "")).contains("fumble") or String(mres.get("note", "")).contains("ball"):
						tot["notes"] += 1
			for k in seen:      # everyone who lined up in his slot (the role counts the slot, the box score the man)
				var line: Dictionary = gs.tracker.players.get(String(k), {})
				tot["box"] += int(line.get("fum", 0)) if spec[0] != "LB" and spec[0] != "S" else int(line.get("ff", 0))
			tot["fum"] += int(role.tally.get("fumbles", 0)) if spec[0] != "LB" and spec[0] != "S" else int(role.tally.get("ff", 0))
			role.recap_rows()
			role.live_stat_lines()
			role.grade()
		print("  role %-2s %-5s fumbles (tally %d / box %d)  fumble notes %d" % [spec[0], spec[1], tot["fum"], tot["box"], tot["notes"]])
		if tot["fum"] != tot["box"] or tot["fum"] == 0:
			ok = false
			print("  BAD: role %s tally and box score disagree (or none seen)" % spec[0])
	rf["p"] = keep
