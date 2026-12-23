extends SceneTree
## Cornerback coverage calibration: godot --headless --path . --script res://tools/cb_calibration.gd -- <games per level> [levels...]
## Plays games with a left cornerback whose every rating is set to a level, and reports what offenses do against him:
## targets, completions, yards per target, breakups, interceptions (per 14 games, to compare with a season).
## NFL reference for a starting corner over 14 games: about 70-85 targets, 58-62% completions, about 6.5-7.5 yards per target,
## 8-15 passes defensed, 2-4 interceptions. A great corner sees fewer targets and gives up fewer completions.

const WorldTeams = preload("res://tools/world_teams.gd")

func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 60
	var levels: Array = []
	for i in range(1, a.size()):
		levels.append(float(a[i]))
	if levels.is_empty():
		levels = [55.0, 70.0, 80.0, 90.0, 99.0]
	var teams: Dictionary = WorldTeams.load_teams()   # (PRESET=full: the 32-team career rosters, tools/world_teams.gd)
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	print("games per level %d; per 14 games: targets | completion %% | yards per target | breakups | INT | TD allowed | team opp. completion %%" % n)
	for level in levels:
		var tg: float = 0.0
		var cmp: float = 0.0
		var yds: float = 0.0
		var pbu: float = 0.0
		var ints: float = 0.0
		var tds: float = 0.0
		var opp_att: float = 0.0
		var opp_cmp: float = 0.0
		var snaps: float = 0.0
		for g in n:
			var gs := GameState.new()
			var ut: Team = teams[ids[g % ids.size()]]
			var ot: Team = teams[ids[(g * 3 + 1) % ids.size()]]
			if ut == ot:
				ot = teams[ids[(g + 2) % ids.size()]]
			gs.start(ut, ot, pb, {"seed": 9000 + g})
			var cb: Player = ut.starters["CB_L"]
			for k in cb.stats:
				cb.stats[k] = level
			var role: PlayerRole = RoleRegistry.create("CB", ut, "CB_L")
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
			tg += float(role.tally["targets"])
			cmp += float(role.tally["completions"])
			yds += float(role.tally["cov_yards"])
			pbu += float(role.tally["pbu"])
			ints += float(role.tally["ints"])
			tds += float(role.tally["tds"])
			snaps += float(role.tally["snaps"])
			var tm: Dictionary = gs.tracker.teams[ot.id]
			opp_att += float(tm["pass_att"])
			opp_cmp += float(tm["pass_comp"])
		var s: float = 14.0 / float(n)
		print("level %2d: %5.1f targets | %4.1f%% | %4.2f yds/tgt | %4.1f PBU | %3.1f INT | %3.1f TD | opponent completion %4.1f%% (%d plays a game)" % [roundi(level), tg * s, 100.0 * cmp / maxf(tg, 1.0), yds / maxf(tg, 1.0), pbu * s, ints * s, tds * s, 100.0 * opp_cmp / maxf(opp_att, 1.0), roundi(snaps / float(n))])
	quit(0)
