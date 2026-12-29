extends SceneTree
## Designed quarterback runs (QB Sneak / Draw / Power / Counter, plus Zone Read keeps; rules.qb_run_calls): sims Quick Game style games
## and prints
##  - the share of snaps that are designed QB runs by the quarterback's mobility band (NFL 2023-25: the five most run-heavy
##    starters 11.4% of their plays, the median starter 2.7%, mostly sneaks), and how many carries a quarterback gets a game,
##  - per play: calls, yards per carry, explosive rate; the sneak's conversion rate at 2 yards or less to go (NFL 2023-25: 81% at 1),
##  - the league's run / pass mix and yards per carry (to compare with "off"),
## and checks that every QB carry is in his box score line (fumbles included) and that its animation builds with the ball and the
## quarterback ending at the reported spot.
## godot --headless --path . --script res://tools/qb_run_check.gd -- [games] [off]   ("off": the new plays and the mobility curve removed)

const NEW_PLAYS: Array = ["qb_sneak", "qb_draw", "qb_power", "qb_counter"]

var ok: bool = true


const WorldTeams = preload("res://tools/world_teams.gd")

func _band(mob: float) -> String:
	if mob >= 85.0:
		return "85+"
	if mob >= 72.0:
		return "72-84"
	if mob >= 62.0:
		return "62-71"
	return "<62"


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 40
	var off: bool = cl.size() > 1 and cl[1] == "off"
	var teams: Dictionary = WorldTeams.load_teams()   # (PRESET=full: the 32-team career rosters, tools/world_teams.gd)
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	if off:
		for pid in NEW_PLAYS:
			pb.offense.erase(pid)
		pb.rules.erase("qb_run_calls")
	var bands := {}      # band -> [snaps, designed QB runs (incl. keeps), sneaks, games-ish QB carry count]
	var per := {}        # play id -> [calls, QB carries, yards, explosive]
	var sneak := {"att": 0, "conv": 0, "att1": 0, "conv1": 0}
	var lg := {"runs": 0, "run_yds": 0, "snaps": 0, "qb_runs": 0}
	var anim_n: int = 0
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 9100 + g})
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var qb: Player = ctx.off_team.player_at("QB")
			var qkey: String = "%s:%s" % [qb.team_id, qb.full_name]
			var before: Dictionary = (gs.tracker.players.get(qkey, {}) as Dictionary).duplicate()
			var conv_try: bool = gs.conv_team != null
			var pre_to_go: int = ctx.to_go
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage" or res.outcome == "penalty" or conv_try:
				continue
			var pid: String = String(ctx.off_call.get("id", ""))
			var is_run: bool = String(ctx.off_call["type"]) == "run"
			var qb_carry: bool = is_run and res.carrier_slot == ctx.real_o("QB")
			lg["snaps"] += 1
			if is_run and (res.outcome == "run" or res.outcome == "fumble_lost"):
				lg["runs"] += 1
				lg["run_yds"] += res.yards
			var bd: String = _band(qb.stat("mobility"))
			if not bands.has(bd):
				bands[bd] = [0, 0, 0]
			bands[bd][0] += 1
			if not per.has(pid):
				per[pid] = [0, 0, 0, 0]
			if NEW_PLAYS.has(pid) or pid == "read_option":
				per[pid][0] += 1
			if not qb_carry:
				continue
			lg["qb_runs"] += 1
			bands[bd][1] += 1
			per[pid][1] += 1
			per[pid][2] += res.yards
			if res.explosive:
				per[pid][3] += 1
			if pid == "qb_sneak":
				bands[bd][2] += 1
				sneak["by_%s" % ("3+" if pre_to_go >= 3 else str(pre_to_go))] = int(sneak.get("by_%s" % ("3+" if pre_to_go >= 3 else str(pre_to_go)), 0)) + 1
				if pre_to_go <= 2:
					sneak["att"] += 1
					if res.yards >= pre_to_go or res.touchdown:
						sneak["conv"] += 1
					if pre_to_go == 1:
						sneak["att1"] += 1
						if res.yards >= 1 or res.touchdown:
							sneak["conv1"] += 1
			# booking: the carry is his
			var after: Dictionary = gs.tracker.players.get(qkey, {})
			if int(after.get("rush_att", 0)) != int(before.get("rush_att", 0)) + 1:
				ok = false
				print("  BAD STATS (%s, %s): rush_att %s -> %s  %s" % [pid, res.outcome, before.get("rush_att"), after.get("rush_att"), " ".join(res.lines)])
			if res.outcome != "fumble_lost":
				var an: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("LB", ctx.def_team, "LB_M"))      # (the animator needs a viewer)
				anim_n += 1
				var ball: Array = an["ball"]
				var bend: Vector2 = ball[ball.size() - 1][1]
				var qend: Vector2 = PlayAnimator.sample(an["tracks"]["o:QB"], 1.0)
				if absf(bend.x - float(res.yards)) > 1.6 or qend.distance_to(bend) > 2.0:
					ok = false
					print("  BAD ANIM (%s): %d yds, ball ends %s, QB ends %s" % [pid, res.yards, str(bend), str(qend)])
				if anim_n <= 4:
					print("  e.g. [%s] %s" % [pid, " ".join(res.lines)])
	print("snaps %d   runs %d (%.1f%% of snaps) at %.2f yds   QB designed carries %d (%.1f%% of snaps)" % [lg["snaps"], lg["runs"],
			100.0 * lg["runs"] / maxi(lg["snaps"], 1), float(lg["run_yds"]) / maxi(lg["runs"], 1), lg["qb_runs"], 100.0 * lg["qb_runs"] / maxi(lg["snaps"], 1)])
	for bd in ["<62", "62-71", "72-84", "85+"]:
		if bands.has(bd):
			var r: Array = bands[bd]
			print("  mobility %-6s snaps %5d  QB designed carries %4d = %4.1f%% of snaps (%.1f a game)  sneaks %d" % [bd, r[0], r[1],
					100.0 * r[1] / maxi(r[0], 1), 62.0 * r[1] / maxi(r[0], 1), r[2]])
	for pid in ["read_option"] + NEW_PLAYS:
		if per.has(pid):
			var q: Array = per[pid]
			print("  %-12s calls %4d  QB carries %4d at %4.1f yds  explosive %4.1f%%" % [pid, q[0], q[1], float(q[2]) / maxi(q[1], 1), 100.0 * q[3] / maxi(q[1], 1)])
	print("  sneak at 2 or less to go: %d/%d = %.0f%%   at 1: %d/%d = %.0f%%" % [sneak["conv"], sneak["att"], 100.0 * sneak["conv"] / maxi(sneak["att"], 1),
			sneak["conv1"], sneak["att1"], 100.0 * sneak["conv1"] / maxi(sneak["att1"], 1)])
	print("  sneaks by yards to go: 1: %d  2: %d  3+: %d" % [int(sneak.get("by_1", 0)), int(sneak.get("by_2", 0)), int(sneak.get("by_3+", 0))])
	if lg["qb_runs"] == 0:
		ok = false
	print("OK" if ok else "FAILED")
	quit(0 if ok else 1)
