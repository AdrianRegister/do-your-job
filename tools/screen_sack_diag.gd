extends SceneTree
## RB Screen sacks: how often, who is blamed, and whether the animation puts the sacker on the quarterback.
## godot --headless --path . --script res://tools/screen_sack_diag.gd [-- reps]

func _initialize() -> void:
	var reps: int = 200
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		reps = int(args[0])
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var role: PlayerRole = RoleRegistry.create("CB", teams["PHI"], "CB3")
	gs.role = role
	var n: int = 0
	var sacks: int = 0
	var by_call: Dictionary = {}
	var by_blame: Dictionary = {}
	var far: int = 0
	var far_ex: Array = []
	var double_booked: int = 0
	for d in pb.defense:
		for r in reps:
			gs.ball_on = 40
			var pkg: String = ["base", "nickel", "dime"][r % 3]
			var ftab: Array = Coordinator.formation_table(pb, pb.offense["screen"], "11", {}).keys()
			var form: String = String(ftab[randi() % ftab.size()])
			var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense["screen"], pb.defense[d], 0.0, "11", pkg, 0.0, form, "", "")
			ctx.ball_on = 40
			var res: PlayResult = gs.execute(ctx)
			n += 1
			var jobs: Dictionary = {}
			for jm in ctx.matchups:
				if jm.role == "screen" or (jm.role == "rush" and not bool(jm.meta.get("dropping", false))):
					jobs[jm.def_slot] = int(jobs.get(jm.def_slot, 0)) + 1
			for js in jobs:
				if int(jobs[js]) > 1:
					double_booked += 1
					break
			if res.outcome != "sack" and res.outcome != "fumble_lost":
				continue
			if res.outcome == "fumble_lost" and res.rec_fumble:
				continue
			sacks += 1
			by_call[d] = int(by_call.get(d, 0)) + 1
			by_blame[res.blame_slot] = int(by_blame.get(res.blame_slot, 0)) + 1
			var a: Dictionary = PlayAnimator.build(ctx, res, role)
			var qb_end: Vector2 = PlayAnimator.sample(a["tracks"]["o:QB"], 1.0)
			var best: float = 999.0
			for slot in res.sack_credits:
				var key: String = "d:" + String(slot)
				if a["tracks"].has(key):
					best = minf(best, PlayAnimator.sample(a["tracks"][key], 1.0).distance_to(qb_end))
			if best > 3.0:
				far += 1
				if far_ex.size() < 6:
					var kinds: Array = []
					for slot in res.sack_credits:
						for m in ctx.matchups:
							if String(m.def_slot) == String(slot):
								kinds.append("%s:%s/%s vs %s" % [slot, m.kind, m.role, m.off_slot])
					far_ex.append("%s %s blame=%s sacker->QB %.1f yd  reps=%s" % [d, pkg, res.blame_slot, best, str(kinds)])
	print("RB Screen: %d plays, %d sacks (%.1f%%)" % [n, sacks, 100.0 * sacks / maxf(n, 1)])
	print("plays with a defender both screen-blocked and rushing: %d" % double_booked)
	print("by call: ", by_call)
	print("by blame: ", by_blame)
	print("sacker drawn > 3 yd from the QB at the end: %d of %d" % [far, sacks])
	for e in far_ex:
		print("  e.g. ", e)
	quit()
