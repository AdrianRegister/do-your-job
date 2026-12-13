extends SceneTree
## Tackles + assists per game by the REAL defender's slot (a nickel / dime back is a back), with his snaps on the field.
func ty0(ctx: PlayContext) -> String:
	return "run" if String(ctx.off_call["type"]) == "run" else "pass"


func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var n: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 40
	var tk: Dictionary = {}
	var snaps: Dictionary = {}
	var plays: int = 0
	var both: Dictionary = {}
	var roleh: Dictionary = {}
	var why: Dictionary = {}
	for g in n:
		var a: String = String(ids[rng.randi() % ids.size()])
		var b: String = a
		while b == a:
			b = String(ids[rng.randi() % ids.size()])
		var gs := GameState.new()
		gs.start(teams[a], teams[b], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage":
				plays += 1
				if ty0(ctx) == "pass":
					for sl in ["LB_M", "LB_L"]:
						var roles: Array = []
						for mz in ctx.matchups:
							if String(mz.def_slot) == sl:
								roles.append("%s%s" % [mz.role, "(drop)" if bool(mz.meta.get("dropping", false)) else ""])
						roles.sort()
						var rk: String = "%s %s" % [sl, ",".join(roles)]
						roleh[rk] = int(roleh.get(rk, 0)) + 1
				var rushers: Dictionary = {}
				var cov: Dictionary = {}
				for mm in ctx.matchups:
					if mm.role == "rush" and not bool(mm.meta.get("dropping", false)):
						rushers[String(mm.def_slot)] = true
					elif mm.role == "route" or mm.role == "route_rep":
						cov[String(mm.def_slot)] = true
				for rs in rushers:
					if cov.has(rs):
						both[rs] = int(both.get(rs, 0)) + 1
				for s in ["DE_L","DE_R","DT_L","DT_R","LB_L","LB_M","LB_R","CB_L","CB_R","CB3","CB4","S_F","S_S"]:
					if ctx.def_team.players.has(s) and ctx.active_def().has(s):
						snaps[s] = int(snaps.get(s, 0)) + 1
				if res.tackler_slot != "" and not res.touchdown:
					if ty0(ctx) == "pass" and res.tackler_slot in ["LB_L", "LB_M"]:
						var owner: String = "?"
						for mq in ctx.matchups:
							if mq.off_slot == res.target_slot and (mq.role == "route" or mq.role == "route_rep"):
								owner = "own" if mq.def_slot == res.tackler_slot else "other"
						var kk2: String = "%s tackler, target %s, route owner %s, pkg %s, %s" % [res.tackler_slot, ctx.base_o(res.target_slot), owner, ctx.package, String(ctx.def_call.get("coverage", ""))]
						why[kk2] = int(why.get(kk2, 0)) + 1
					var ty: String = "run" if String(ctx.off_call["type"]) == "run" else "pass"
					for s2 in [res.tackler_slot] + res.assist_slots:
						tk[s2] = int(tk.get(s2, 0)) + 1
						var kt: String = "%s|%s" % [s2, ty]
						tk[kt] = int(tk.get(kt, 0)) + 1
			gs.apply_result(ctx, res)
	var line: Array = []
	for k in tk:
		if String(k).contains("|"):
			continue
		line.append("%s %.1f/g (%d snaps/g)" % [k, float(tk[k]) / (2.0 * n), int(float(snaps.get(k, 0)) / (2.0 * n))])
	print("per team game: ", ", ".join(line))
	var grp: Dictionary = {"LB": 0, "S": 0, "CB": 0, "DL": 0}
	for k in tk:
		if String(k).contains("|"):
			continue
		var kk: String = String(k)
		var key: String = "LB" if kk.begins_with("LB") else ("S" if kk.begins_with("S_") else ("CB" if kk.begins_with("CB") else "DL"))
		grp[key] += int(tk[k])
	for k in grp:
		print("%s group %.1f per team game" % [k, float(grp[k]) / (2.0 * n)])
	for sl in ["LB_L", "LB_M", "LB_R", "S_F", "S_S", "CB_L", "CB_R", "CB3"]:
		print("%s run %.1f pass %.1f" % [sl, float(tk.get(sl + "|run", 0)) / (2.0 * n), float(tk.get(sl + "|pass", 0)) / (2.0 * n)])
	var keys: Array = why.keys()
	keys.sort_custom(func(a, b): return why[a] > why[b])
	for k in keys.slice(0, 14):
		print("WHY %s: %.2f/g" % [k, float(why[k]) / (2.0 * n)])
	var rk2: Array = roleh.keys()
	rk2.sort_custom(func(a, b): return roleh[a] > roleh[b])
	for k in rk2.slice(0, 12):
		print("ROLES %s: %.1f/g" % [k, float(roleh[k]) / (2.0 * n)])
	print("rushing AND covering a route: ", both)
	quit()
