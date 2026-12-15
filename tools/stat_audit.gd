extends SceneTree
## Stat audit: how often, and through which contests, each stat of a position matters in a game.
## Plays full AI games and, for every rep of the audited slots, records the matchup kind and the normalised weight of each stat on that
## player's side of it (weighted() divides by the weight sum, so a stat's share of a rep is weight / sum of weights).
## godot --headless --path . --script res://tools/stat_audit.gd -- <side offense|defense> <slot,slot,..> [games per team]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var side: String = args[0] if args.size() > 0 else "defense"
	var slots: PackedStringArray = (args[1] if args.size() > 1 else "S_F,S_S").split(",")
	var games: int = int(args[2]) if args.size() > 2 else 3
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var reps: Dictionary = {}       # "kind|role" -> count
	var share: Dictionary = {}      # "kind|role" -> {stat: summed normalised weight}
	var won: Dictionary = {}        # "kind|role" -> defender/offense wins
	var n_games: int = 0
	var snaps: int = 0
	for i in ids.size():
		for g in games:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == ids[i]:
				oid = ids[(i + 2 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[ids[i]] if side == "defense" else teams[oid], teams[oid] if side == "defense" else teams[ids[i]], pb)
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
				if ctx.kind != "scrimmage":
					continue
				snaps += 1
				for m in ctx.matchups:
					if not m.rolled:
						continue
					var mine: String = String(m.def_slot) if side == "defense" else String(m.off_slot)
					if not slots.has(mine):
						continue
					var w: Dictionary = m.def_weights if side == "defense" else m.off_weights
					var tot: float = 0.0
					for k in w:
						tot += float(w[k])
					var key: String = "%s|%s" % [m.kind, m.role]
					reps[key] = int(reps.get(key, 0)) + 1
					var sh: Dictionary = share.get(key, {})
					for k2 in w:
						sh[k2] = float(sh.get(k2, 0.0)) + float(w[k2]) / maxf(tot, 0.0001)
					share[key] = sh
					var mine_won: bool = (not m.won) if side == "defense" else m.won
					won[key] = int(won.get(key, 0)) + (1 if mine_won else 0)
			n_games += 1
	var per_slot_games: float = float(n_games) * float(slots.size())
	print("games ", n_games, " slots ", slots, " scrimmage snaps ", snaps)
	var total_reps: float = 0.0
	for k in reps:
		total_reps += float(reps[k])
	var by_stat: Dictionary = {}
	var rows: Array = []
	for k in reps:
		rows.append(k)
	rows.sort_custom(func(a, b): return int(reps[a]) > int(reps[b]))
	print("%-34s %9s %6s  stat shares" % ["kind|role", "reps/game", "win%"])
	for k in rows:
		var sh2: Dictionary = share[k]
		var parts: Array = []
		var keys: Array = sh2.keys()
		keys.sort_custom(func(a, b): return float(sh2[a]) > float(sh2[b]))
		for s in keys:
			var frac: float = float(sh2[s]) / float(reps[k])
			parts.append("%s %.0f%%" % [s, frac * 100.0])
			by_stat[s] = float(by_stat.get(s, 0.0)) + float(sh2[s])
		print("%-34s %9.2f %5.0f%%  %s" % [k, float(reps[k]) / per_slot_games, 100.0 * float(won[k]) / float(reps[k]), ", ".join(parts)])
	print("\nsum over all reps (a stat's share of this player's contest rating, per game):")
	var sk: Array = by_stat.keys()
	sk.sort_custom(func(a, b): return float(by_stat[a]) > float(by_stat[b]))
	for s in sk:
		print("  %-14s %6.2f rep-equivalents per game   %4.1f%% of all rating" % [s, float(by_stat[s]) / per_slot_games, 100.0 * float(by_stat[s]) / total_reps])
	quit()
