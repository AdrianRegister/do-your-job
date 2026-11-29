extends SceneTree
## "Jump the snap" (the DL get-off choice) is picked only by the aggressive preset. Plays DL games and asks every preset what it would pick.
##   godot --headless --path . --script res://tools/jump_snap_check.gd -- <games>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 6
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var book: ChoiceBook = ChoiceBook.shared()
	var counts: Dictionary = {}
	var seen: int = 0
	for g in games:
		var gs := GameState.new()
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g * 7 + 3) % ids.size()]], pb)
		var role: PlayerRole = RoleRegistry.create("DL", gs.user_team, ["DE_L", "DT_L", "DE_R", "DT_R"][g % 4])
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var m: Matchup = role.primary_matchup(ctx)
			if m != null:
				for grp in role.choice_groups(ctx, m):
					if String(grp["id"]) != "dl_jump":
						continue
					seen += 1
					for stance in ["coach", "conservative", "balanced", "aggressive"]:
						var k: String = book.stance_pick(grp, stance, ctx)
						var key: String = "%s -> %s" % [stance, k]
						counts[key] = int(counts.get(key, 0)) + 1
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
	print("snaps with the get-off choice: ", seen)
	var keys: Array = counts.keys()
	keys.sort()
	for k2 in keys:
		print("  ", k2, ": ", counts[k2])
	var bad: int = 0
	for k3 in keys:
		var s: String = String(k3)
		if s.ends_with("-> jump") and not s.begins_with("aggressive"):
			bad += 1
	var agg_jump: int = int(counts.get("aggressive -> jump", 0))
	print("RESULT: other presets that picked jump: %d; aggressive picked jump on %d of %d snaps" % [bad, agg_jump, seen])
	quit(0 if bad == 0 and agg_jump == seen and seen > 0 else 1)
