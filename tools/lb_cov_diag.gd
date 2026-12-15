extends SceneTree
## For passes thrown at a linebacker's coverage rep: how often he won the rep, and what the completions cost him.
## godot --headless --path . --script res://tools/lb_cov_diag.gd -- <slot> [games per team]
## Prints, per outcome of the rep (won / lost): targets, completions, yards, yards after the catch, air yards.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var slot: String = args[0] if args.size() > 0 else "LB_M"
	var games: int = int(args[1]) if args.size() > 1 else 4
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var st: Dictionary = {"won": {}, "lost": {}}
	var snaps: int = 0
	var rep_kinds: Dictionary = {}
	for i in ids.size():
		var tid: String = ids[i]
		for g in games:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == tid:
				oid = ids[(i + 2 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[tid], teams[oid], pb)
			var role: PlayerRole = RoleRegistry.create("LB", teams[tid], slot)
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
				for rm in ctx.matchups:
					if rm.def_slot != slot or not rm.rolled or not (rm.role == "route" or rm.role == "route_rep"):
						continue
					snaps += 1
					if res.target_slot != rm.off_slot or rm.role != "route":
						continue
					var key: String = "lost" if rm.won else "won"
					var d: Dictionary = st[key]
					d["targets"] = int(d.get("targets", 0)) + 1
					if res.outcome == "complete":
						d["comp"] = int(d.get("comp", 0)) + 1
						d["yds"] = int(d.get("yds", 0)) + res.yards
						d["yac"] = int(d.get("yac", 0)) + res.yac_yards
					var gk: String = key + ":" + String(rm.grade)
					rep_kinds[gk] = int(rep_kinds.get(gk, 0)) + 1
	print("slot ", slot, " coverage snaps ", snaps)
	for k in ["won", "lost"]:
		var d: Dictionary = st[k]
		var t: int = int(d.get("targets", 0))
		var c: int = int(d.get("comp", 0))
		print("%s rep: targets %d, completions %d (%.0f%%), yards %d (%.1f per completion), yac %d" % [k, t, c, 100.0 * c / maxf(t, 1.0), int(d.get("yds", 0)), float(d.get("yds", 0)) / maxf(c, 1.0), int(d.get("yac", 0))])
	print("targets by rep grade: ", JSON.stringify(rep_kinds))
	quit()
