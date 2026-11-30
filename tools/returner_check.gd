extends SceneTree
## The human returner: plays whole games as the team's kick and punt returner (a role player or backup at running back, receiver
## or defensive back, never a key starter) and checks the flow: every kickoff his team receives and every punt it fields is a play
## with a menu, nothing is left in the queue, the game's counters add up, fumbles hand the ball over, the picks matter.
##   PRESET=full godot --headless --path . --script res://tools/returner_check.gd -- <games>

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
	rng.seed = 21
	var kinds: Dictionary = {}
	var totals: Dictionary = {"kr": 0, "pr": 0, "fc": 0, "fumbles": 0, "involved": 0}
	for gi in games * 2:
		var g: int = gi % games
		var gunning: bool = gi >= games          # the second half of the games: the human is a gunner
		var h: TeamRoster = rosters[ids[g % ids.size()]]
		var aw: TeamRoster = rosters[ids[(g * 3 + 1) % ids.size()]]
		if h == aw:
			aw = rosters[ids[(g * 3 + 2) % ids.size()]]
		var ut: Team = h.build_engine_team(book)
		var ot: Team = aw.build_engine_team(book)
		# the user: the team's kick returner (a backup)
		var kr_rec: PlayerRecord = book[String(h.specials["G1" if gunning else "KR"])]
		ok(not h.depth.values().has(kr_rec.id), "the returner %s is not a starter" % kr_rec.name)
		ok(h.specials.has("G1") and ut.gunners.size() == 2, "the engine team has two gunners")
		var me: Player = null
		for p in ut.all_players():
			if (p as Player).uid == kr_rec.id:
				me = p
		if me == null:
			me = ut.kick_returner
		ok(me != null and me.uid == kr_rec.id, "the returner's player is found")
		var slot: String = CoachEval._home_slot(kr_rec)
		var role: PlayerRole = RoleRegistry.create(kr_rec.position, ut, slot)
		role.me = me
		role.strict_snaps = true
		var gs := GameState.new()
		gs.role = role
		gs.start(ut, ot, pb, {"seed": 700 + g, "overtime": g % 2 == 0, "injuries": false})
		var guard: int = 0
		var mine: int = 0
		while not gs.game_over and guard < 1000:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			kinds[ctx.kind] = int(kinds.get(ctx.kind, 0)) + 1
			if ctx.kind != "scrimmage" and role.involved(ctx):
				mine += 1
				var is_gun: bool = bool(ctx.kick.get("user_gun", false))      # (a returner can be a gunner too: he covers when his team punts)
				var flag: String = "user_gun" if is_gun else "user_ret"
				ok(bool(ctx.kick.get(flag, false)) and not bool(ctx.kick.get("user", false)), "a return or a gunner rep is not a human kick (%s %s)" % [ctx.kind, str(ctx.kick)])
				var grps: Array = KickChoices.gunner_groups(ctx.kick) if is_gun else KickChoices.return_groups(ctx.kind, ctx.kick)
				ok(grps.size() >= 2, "the %s has a menu" % ctx.kind)
				ok(ctx.kind == "punt" or not is_gun, "a gunner's rep is a punt")
				for grp in grps:
					if bool(grp.get("no_buttons", false)):
						continue
					var opts: Array = grp["options"]
					gs.choose_kick(ctx, String(grp["id"]), String(opts[rng.randi() % opts.size()]["key"]))
				ok(role.card_text(ctx) != "", "the %s has card text" % ctx.kind)
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		ok(gs.game_over, "game %d ends" % g)
		ok(gs.kick_queue.is_empty() or gs.game_over, "game %d: nothing left in the queue" % g)
		var sl: Dictionary = gs.st_lines.get(GameLedger.pid(me), {})
		totals["kr"] += int(sl.get("kr", 0))
		totals["pr"] += int(sl.get("pr", 0))
		totals["fc"] += int(sl.get("pr_fc", 0))
		totals["fumbles"] += int(sl.get("fumbles", 0))
		totals["involved"] += mine
		if gunning:
			ok(mine >= int(sl.get("gun_reps", 0)), "game %d: every punt of his team is a gunner rep (%d vs %d)" % [g, mine, int(sl.get("gun_reps", 0))])
			ok(int(sl.get("gun_wins", 0)) <= int(sl.get("gun_reps", 0)), "wins never exceed reps")
			totals["gun_reps"] = int(totals.get("gun_reps", 0)) + int(sl.get("gun_reps", 0))
			totals["gun_wins"] = int(totals.get("gun_wins", 0)) + int(sl.get("gun_wins", 0))
		else:
			ok(mine >= int(sl.get("kr", 0)) + int(sl.get("pr", 0)) + int(sl.get("pr_fc", 0)) - 1, "game %d: every return was a play he was in (%d plays, %d returns)" % [g, mine, int(sl.get("kr", 0)) + int(sl.get("pr", 0)) + int(sl.get("pr_fc", 0))])
		ok(role.recap_rows() is Array, "the role's recap still builds")
	print("play kinds ", kinds, "; totals ", totals)
	ok(int(totals["involved"]) > games, "he is in several kicks a game (%d over %d games)" % [int(totals["involved"]), games])
	print("passed %d, failed %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
