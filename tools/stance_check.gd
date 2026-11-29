extends SceneTree
## Stances: every group of every playable role gets a valid pick for each stance, and the coach's call follows the read / the opponent's style.
## godot --headless --path . --script res://tools/stance_check.gd
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var book: ChoiceBook = ChoiceBook.shared()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var gs := GameState.new()
	gs.start(teams[ids[0]], teams[ids[1]], pb)
	gs.resolver.rng = rng
	var plays: Array = pb.offense.keys()
	plays.sort()
	var calls: Array = pb.defense.keys()
	calls.sort()
	var roles: Array = [["OL", "LT"], ["OL", "C"], ["TE", "TE"], ["WR", "WR1"], ["RB", "RB"], ["DL", "DE_L"], ["LB", "LB_M"], ["CB", "CB_L"], ["S", "S_F"]]
	var groups_seen: int = 0
	var bad: int = 0
	var diff: Dictionary = {}
	var coach_read_ok: int = 0
	var coach_read_n: int = 0
	for rl in roles:
		var role: PlayerRole = RoleRegistry.create(String(rl[0]), teams[ids[0]] if String(rl[0]) in ["OL", "TE", "WR", "RB"] else teams[ids[1]], String(rl[1]))
		for i in 120:
			var o: String = String(plays[rng.randi() % plays.size()])
			var d: String = String(calls[rng.randi() % calls.size()])
			var pers: String = String((pb.offense[o].get("personnel", ["11"]) as Array)[0])
			var forms: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
			var form: String = String(forms[0]) if not forms.is_empty() else "ace"
			var ctx: PlayContext = gs.resolver.build_context(teams[ids[0]], teams[ids[1]], pb.offense[o], pb.defense[d], 0.0, pers, "base", 0.0, form)
			ctx.down = 2
			ctx.to_go = 6
			ctx.ball_on = 40
			ctx.human_slot = role.slot
			if role.side == "offense" and String(rl[0]) == "OL" and String(rl[1]) == "C":
				gs.resolver.read_defense(ctx, role.me, true)
			for rid in role.read_ids(ctx):
				if String(rid) != "defense_look":
					ctx.reads[rid] = book.make_look(String(rid), ctx, role.me, rng, true)
			var m: Matchup = role.primary_matchup(ctx)
			if m == null:
				continue
			for g in role.presnap_groups(ctx, m):
				groups_seen += 1
				var keys: Array = []
				for oo in g["options"]:
					keys.append(String(oo["key"]))
				var picks: Dictionary = {}
				for st in ["coach", "conservative", "balanced", "aggressive"]:
					var k: String = book.stance_pick(g, st, ctx)
					picks[st] = k
					if not keys.has(k):
						bad += 1
				diff[String(g["id"])] = picks
				var rid2: String = String(g.get("read", ""))
				if rid2 != "" and ctx.reads.has(rid2):
					coach_read_n += 1
					if String(picks["coach"]) == book.best_option(rid2, String(ctx.reads[rid2]["shown"])):
						coach_read_ok += 1
	print("groups checked %d, invalid picks %d | coach follows the read in %d of %d read groups" % [groups_seen, bad, coach_read_ok, coach_read_n])
	var ks: Array = diff.keys()
	ks.sort()
	for k in ks:
		print("  %-20s %s" % [k, str(diff[k])])
	quit(0)
