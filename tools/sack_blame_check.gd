extends SceneTree
## Every sack blamed on the human OL: was it also counted as a pass-block loss and a pressure?
##   godot --headless --path . --script res://tools/sack_blame_check.gd -- <games per slot>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 8
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for slot in ["LT", "LG", "C", "RG", "RT"]:
		var sacks: int = 0
		var uncounted: int = 0
		var on_dropper: int = 0
		for g in games:
			var gs := GameState.new()
			gs.start(teams[ids[g % ids.size()]], teams[ids[(g * 7 + 3) % ids.size()]], pb)
			var role: PlayerRole = RoleRegistry.create("OL", gs.user_team, slot)
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var p0: int = int(role.tally["pressures"])
				var r0: int = int(role.tally["pass_reps"])
				var res: PlayResult = gs.execute(ctx)
				var mine: bool = res.blame_slot == slot and ctx.off_team == gs.user_team
				var prim: Matchup = role.primary_matchup(ctx) if mine else null
				gs.apply_result(ctx, res)
				if mine:
					sacks += 1
					if bool(prim != null and prim.meta.get("dropping", false)):
						on_dropper += 1
					if int(role.tally["pressures"]) == p0 or int(role.tally["pass_reps"]) == r0:
						uncounted += 1
		print("%s: sacks blamed on him %d, of them on a rep against a dropping defender %d, NOT counted as a rep loss + pressure %d" % [slot, sacks, on_dropper, uncounted])
	quit(0)
