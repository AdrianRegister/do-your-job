extends SceneTree
## Reads built from cues, and the no-leak rule for defenders: what a defender's card shows before the snap (assignment text, read ids,
## group ids) must be the same for a run and a pass against the same defensive call.
## godot --headless --path . --script res://tools/cue_check.gd -- [snaps per read, default 1500]

const ROLES: Array = [["DL", "DE_L"], ["DL", "DT_L"], ["LB", "LB_L"], ["LB", "LB_M"], ["CB", "CB_L"], ["CB", "CB_R"], ["S", "S_F"], ["S", "S_S"]]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var snaps: int = int(args[0]) if args.size() > 0 else 1500
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var book: ChoiceBook = ChoiceBook.shared()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var gs := GameState.new()
	gs.start(teams[ids[0]], teams[ids[1]], pb)
	gs.resolver.rng = rng
	var runs: Array = []
	var passes: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "run":
			runs.append(String(o))
		elif not bool(pb.offense[o].get("screen", false)):
			passes.append(String(o))
	runs.sort()
	passes.sort()
	var calls: Array = pb.defense.keys()
	calls.sort()

	# --- 1. accuracy by awareness for every read
	print("--- read accuracy (correct %) by awareness 55 / 75 / 95")
	var read_ids: Array = book.reads.keys()
	read_ids.sort()
	var sample: Dictionary = {}
	for rid in read_ids:
		var row: Array = []
		for aw in [55, 75, 95]:
			var player: Player = teams[ids[0]].player_at("LB_M")
			var saved: float = player.stats.get("awareness", 70.0)
			player.stats["awareness"] = float(aw)
			player.stats["vision"] = float(aw)
			var ok: int = 0
			var n: int = 0
			for i in snaps:
				var is_run: bool = rng.randf() < 0.45
				var o: String = (runs if is_run else passes)[rng.randi() % (runs if is_run else passes).size()]
				var d: String = String(calls[rng.randi() % calls.size()])
				var pers: String = String((pb.offense[o].get("personnel", ["11"]) as Array)[0])
				var forms: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
				var form: String = String(forms[rng.randi() % forms.size()]) if not forms.is_empty() else "ace"
				var ctx: PlayContext = gs.resolver.build_context(teams[ids[0]], teams[ids[1]], pb.offense[o], pb.defense[d], 0.0, pers, "base", 0.0, form)
				ctx.down = 1 + rng.randi() % 4
				ctx.to_go = 1 + rng.randi() % 12
				ctx.ball_on = 20 + rng.randi() % 70
				ctx.human_slot = "LB_M"
				var look: Dictionary = book.make_look(String(rid), ctx, player, rng, true)
				n += 1
				ok += 1 if bool(look["correct"]) else 0
				if aw == 75 and not sample.has(rid):
					sample[rid] = String(look["hint"])
			player.stats["awareness"] = saved
			row.append("%.0f%%" % (100.0 * ok / maxi(n, 1)))
		print("%-18s %s" % [rid, "  ".join(row)])
	for rid in sample:
		print("  e.g. ", rid, ": ", String(sample[rid]).replace("\n", " ").substr(0, 230))

	# --- 2. no leak: the same call against a run and against a pass
	print("--- pre-snap card of a defender, run vs pass against the same call")
	var leaks: int = 0
	var checked: int = 0
	for rl in ROLES:
		var role: PlayerRole = RoleRegistry.create(String(rl[0]), teams[ids[1]], String(rl[1]))
		for d in calls:
			for k in 6:
				var po: String = String(passes[rng.randi() % passes.size()])
				var ro: String = String(runs[rng.randi() % runs.size()])
				var seen: Array = []
				for o in [po, ro]:
					var pers: String = String((pb.offense[o].get("personnel", ["11"]) as Array)[0])
					var forms: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
					var form: String = String(forms[0]) if not forms.is_empty() else "ace"
					var ctx: PlayContext = gs.resolver.build_context(teams[ids[0]], teams[ids[1]], pb.offense[o], pb.defense[d], 0.0, pers, "base", 0.0, form)
					ctx.human_slot = role.slot
					for rid in role.read_ids(ctx):
						ctx.reads[rid] = book.make_look(String(rid), ctx, role.me, rng, true)
					var m: Matchup = role.primary_matchup(ctx)
					var gids: Array = []
					for g in role.presnap_groups(ctx, m):
						gids.append(String(g["id"]))
					seen.append([role.presnap_text(ctx), role.read_ids(ctx), gids, m != null])
				checked += 1
				if seen[0][0] != seen[1][0] or str(seen[0][1]) != str(seen[1][1]) or str(seen[0][2]) != str(seen[1][2]):
					leaks += 1
					if leaks <= 5:
						print("  LEAK ", rl[1], " vs ", d, " ", seen[0][1], seen[0][2], " | ", seen[1][1], seen[1][2])
	print("checked %d role/call/play combinations, %d differ between a run and a pass" % [checked, leaks])

	# --- 3. what the card shows is what applies: for a man call on a pass the shown technique bonuses equal the applied ones
	var cmp: int = 0
	var bad: int = 0
	var shown_known: int = 0
	var no_foe: int = 0
	for rl in ROLES:
		var role2: PlayerRole = RoleRegistry.create(String(rl[0]), teams[ids[1]], String(rl[1]))
		for d in calls:
			for k in 4:
				var o2: String = String(passes[rng.randi() % passes.size()])
				var ctx2: PlayContext = gs.resolver.build_context(teams[ids[0]], teams[ids[1]], pb.offense[o2], pb.defense[d], 0.0, "11", "base", 0.0, "doubles")
				ctx2.human_slot = role2.slot
				var m2: Matchup = role2.primary_matchup(ctx2)
				if m2 == null:
					continue
				if role2.call_foe(ctx2) == null:
					no_foe += 1
				var applied: Dictionary = {}
				for g in role2.choice_groups(ctx2, m2):
					applied[String(g["id"])] = g
				for g in role2.presnap_groups(ctx2, m2):
					if not applied.has(String(g["id"])) or not bool(g.get("style_known", false)):
						continue
					if String(g["handler"]) != "matchup":
						continue
					shown_known += 1
					var a: Array = []
					var b: Array = []
					for o in g["options"]:
						a.append(snappedf(float(o["bonus"]), 0.01))
					for o in applied[String(g["id"])]["options"]:
						b.append(snappedf(float(o["bonus"]), 0.01))
					cmp += 1
					if a != b:
						bad += 1
						if bad <= 4:
							print("  MISMATCH ", rl[1], " ", d, " ", g["id"], " shown ", a, " applied ", b)
	print("technique bonuses with a known man: %d compared, %d differ (%d snaps had no set man)" % [cmp, bad, no_foe])
	quit(0)
