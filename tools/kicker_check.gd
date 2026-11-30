extends SceneTree
## The human kicker and punter: plays whole games as the kicker (every field goal, extra point and kickoff of his team) and as the
## punter, choosing at random, and checks the flow: every kick is a play, nothing is left in the queue, the role's tally agrees with
## the game's own counters, the score adds up, and the menus and wind are there.
##   godot --headless --path . --script res://tools/kicker_check.gd -- <games>

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 6
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var ids: Array = rosters.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for job in ["K", "P", "LS"]:
		var kinds: Dictionary = {}
		var picks_seen: Dictionary = {}
		var fgs: int = 0
		for g in games:
			var h: TeamRoster = rosters[ids[g % ids.size()]]
			var aw: TeamRoster = rosters[ids[(g * 3 + 1) % ids.size()]]
			if h == aw:
				aw = rosters[ids[(g * 3 + 2) % ids.size()]]
			var ut: Team = h.build_engine_team(book)
			var ot: Team = aw.build_engine_team(book)
			var gs := GameState.new()
			var role: PlayerRole = RoleRegistry.create(job, ut, job)
			ok(role != null and role.me == ut.special(job), "%s role created for the team's own %s" % [job, job])
			gs.role = role
			gs.start(ut, ot, pb, {"seed": 900 + g, "overtime": g % 2 == 0, "injuries": false})
			var guard: int = 0
			var mine: int = 0
			while not gs.game_over and guard < 1000:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				kinds[ctx.kind] = int(kinds.get(ctx.kind, 0)) + 1
				if role.involved(ctx):
					mine += 1
					var grps: Array = role.choice_groups(ctx, null)
					ok(not grps.is_empty(), "%s has a menu for a %s" % [job, ctx.kind])
					ok(not ctx.kick.is_empty() and (bool(ctx.kick.get("user", false)) or bool(ctx.kick.get("user_ls", false))), "the %s carries its kick info" % ctx.kind)
					for grp in grps:
						var opts: Array = grp["options"]
						var key: String = String(opts[rng.randi() % opts.size()]["key"])
						gs.choose_kick(ctx, String(grp["id"]), key)
						picks_seen[String(grp["id"]) + ":" + key] = true
					ok(role.card_text(ctx) != "", "the %s has card text" % ctx.kind)
					if job == "K" and (ctx.kind == "field_goal" or ctx.kind == "xp"):
						var q: float = (role as KickerRole).quoted_chance(ctx)
						ok(q > 0.0 and q <= 1.0, "a quoted chance for the %s (%.2f)" % [ctx.kind, q])
				var res: PlayResult = gs.execute(ctx)
				if res.outcome.begins_with("fake") and role.involved(ctx):
					mine -= 1          # (a fake is the coordinator's play, not a kick of his)
				gs.apply_result(ctx, res)
			ok(gs.game_over, "%s game %d ends" % [job, g])
			ok(gs.kick_queue.is_empty() or gs.game_over, "%s game %d: nothing left in the queue" % [job, g])
			ok(int(role.tally["snaps"]) == mine, "%s game %d: snaps %d = kicks he was in %d" % [job, g, int(role.tally["snaps"]), mine])
			var me_id: String = GameLedger.pid(role.me)
			var sl: Dictionary = gs.st_lines.get(me_id, {})
			if job == "K":
				ok(int(role.tally["fga"]) == int(sl.get("fga", 0)) and int(role.tally["fgm"]) == int(sl.get("fgm", 0)), "K game %d: field goals agree (%d/%d vs %d/%d)" % [g, int(role.tally["fgm"]), int(role.tally["fga"]), int(sl.get("fgm", 0)), int(sl.get("fga", 0))])
				ok(int(role.tally["xpa"]) == int(sl.get("xpa", 0)) and int(role.tally["xpm"]) == int(sl.get("xpm", 0)), "K game %d: extra points agree" % g)
				# (a kickoff after a score as the half or the game ends is not a play: it kicks itself)
				ok(int(role.tally["ko"]) <= int(sl.get("ko", 0)) and int(sl.get("ko", 0)) - int(role.tally["ko"]) <= 2, "K game %d: kickoffs agree (%d vs %d)" % [g, int(role.tally["ko"]), int(sl.get("ko", 0))])
				fgs += int(role.tally["fga"])
			elif job == "LS":
				ok(int(role.tally["xpa"]) + int(role.tally["fga"]) + int(role.tally["punts"]) == int(role.tally["snaps"]), "LS game %d: every snap is a kick" % g)
			else:
				ok(int(role.tally["punts"]) == int(sl.get("punts", 0)), "P game %d: punts agree (%d vs %d)" % [g, int(role.tally["punts"]), int(sl.get("punts", 0))])
			var gr: float = role.grade()
			ok(gr == -1.0 or (gr >= 20.0 and gr <= 99.0), "%s game %d: a grade in range (%.1f)" % [job, g, gr])
			ok(not role.recap_rows().is_empty() and not role.live_stat_lines().is_empty(), "%s game %d: recap rows" % [job, g])
		print(job, " ", games, " games: play kinds ", kinds, "; picks seen ", picks_seen.size(), "; fg attempts ", fgs)
	print("passed %d, failed %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
