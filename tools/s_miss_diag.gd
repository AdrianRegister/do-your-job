extends SceneTree
## Where a safety's / corner's missed tackles come from (same test as the role's tally).
## godot --headless --path . --script res://tools/s_miss_diag.gd -- <group S|CB> <slot> [games per team]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var group: String = args[0] if args.size() > 0 else "S"
	var slot: String = args[1] if args.size() > 1 else "S_S"
	var games: int = int(args[2]) if args.size() > 2 else 3
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var cnt: Dictionary = {}
	var n_games: int = 0
	for i in ids.size():
		for g in games:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == ids[i]:
				oid = ids[(i + 2 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[ids[i]], teams[oid], pb)
			var role: PlayerRole = RoleRegistry.create(group, teams[ids[i]], slot)
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
				if ctx.kind != "scrimmage":
					continue
				var is_run: bool = String(ctx.off_call["type"]) == "run"
				var carries: Array = ctx.matchups.filter(func(x): return x.role == "carry")
				var support_m: Matchup = carries[1] if carries.size() > 1 else null
				var tied: bool = false
				for tx in ctx.matchups:
					if tx.def_slot == slot and (tx.role == "block" or (tx.role == "wr_block" and tx.won)):
						tied = true
				var tackler: bool = res.tackler_slot == slot
				if tackler:
					cnt["tackle " + ("run" if is_run else "pass")] = int(cnt.get("tackle " + ("run" if is_run else "pass"), 0)) + 1
				for rm in ctx.matchups:
					if rm.def_slot != slot or not rm.rolled:
						continue
					if rm.role == "carry" or rm.role == "yac":
						var after: bool = rm.role == "yac"
						var gain: bool = res.touchdown or (res.yac_yards >= 3 if after else res.yards >= 4)
						var dom: bool = rm.grade == "DOMINANT WIN"
						var sup: bool = rm == support_m and not rm.won
						var key: String = "%s %s" % ["yac" if after else ("carry-support" if rm == support_m else "carry-first"), "run" if is_run else "pass"]
						cnt["reps " + key] = int(cnt.get("reps " + key, 0)) + 1
						if (dom or sup) and not tied and gain:
							var why: String = "dominant" if dom else "support lost"
							cnt["MISS " + key + " (" + why + ")"] = int(cnt.get("MISS " + key + " (" + why + ")", 0)) + 1
			n_games += 1
	var keys: Array = cnt.keys()
	keys.sort()
	print("slot ", slot, " games ", n_games)
	for k in keys:
		print("%-44s %d" % [k, cnt[k]])
	quit()
