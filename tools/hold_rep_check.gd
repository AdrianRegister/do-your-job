extends SceneTree
## Does a rusher whose blocker is flagged for holding get the rep as a win in his tally?
## godot --headless --path . --script res://tools/hold_rep_check.gd -- <games per team>
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 6
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var seen: int = 0
	var counted: int = 0
	var won_rep: int = 0
	for i in ids.size():
		for g in games:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == ids[i]:
				oid = ids[(i + 2 + g) % ids.size()]
			for slot in ["DE_L", "DE_R", "DT_L", "DT_R"]:
				var gs := GameState.new()
				gs.start(teams[ids[i]], teams[oid], pb, {"seed": 99 + g * 7 + i})
				var role: PlayerRole = RoleRegistry.create("DL", teams[ids[i]], slot)
				gs.role = role
				var guard: int = 0
				while not gs.game_over and guard < 500:
					guard += 1
					var ctx: PlayContext = gs.prepare_play()
					var res: PlayResult = gs.execute(ctx)
					var before_reps: int = int(role.tally["rush_reps"]) + int(role.tally["run_reps"])
					var before_wins: int = int(role.tally["rush_wins"]) + int(role.tally["run_wins"])
					gs.apply_result(ctx, res)
					if ctx.kind == "scrimmage" and res.outcome == "penalty" and res.penalty_slot != "":
						for m in ctx.matchups:
							if m.off_slot == res.penalty_slot and m.def_slot == slot:
								seen += 1
								var dr: int = int(role.tally["rush_reps"]) + int(role.tally["run_reps"]) - before_reps
								var dw: int = int(role.tally["rush_wins"]) + int(role.tally["run_wins"]) - before_wins
								if dr == 0:
									print("not counted: role=", m.role, " rolled=", m.rolled, " kind=", m.kind, " grade=", m.grade, " play=", ctx.off_call.get("id", ""), " pm=", (role.primary_matchup(ctx) != null), " active=", ctx.slot_active(false, slot), " bench=", role.on_bench())
								if dr > 0 and dw == 0:
									print("counted but not a win: ", m.role, m.kind, m.grade, " won=", m.won)
								counted += dr
								won_rep += dw
	print("holding flags on a blocker facing the audited rusher: ", seen, "  rep counted: ", counted, "  counted as a win: ", won_rep)
	quit()
