extends SceneTree
## Quarterback scrambles (PlayResolver._resolve_scramble, rules.scramble): sims Quick Game style games and prints
##  - the scramble rate per dropback (NFL 2023-25: 5.2% league-wide, 9.3% for the five most mobile starters) and the mix of triggers,
##  - the same by the quarterback's mobility band,
##  - yards per scramble (NFL 2023-25: 7.5), slides, sideline exits, breakaways and touchdowns,
##  - the league's sack rate, run and pass yards (to see nothing else moved),
## and checks every scramble is booked as a quarterback run (rush stats, no pass attempt), has no fumble, and that its
## animation builds with the quarterback carrying the ball to the end spot. The stats (Phase 3): each scramble adds one to the team's
## and the quarterback's scrambles (with its yards), a 10+ one is a pass-side explosive play, the recap's team rows show the game's
## scrambles, and the ledger takes the quarterback's scrambles at the end of the game.
## godot --headless --path . --script res://tools/scramble_check.gd -- [games] [off]   ("off": scrambles switched off, to compare the league lines)

var ok: bool = true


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
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var off: bool = cl.size() > 1 and cl[1] == "off"
	if off:
		pb.rules["scramble"]["enabled"] = false
	var t := {"drop": 0, "scr": 0, "yds": 0, "slide": 0, "side": 0, "exp": 0, "td": 0, "sack": 0, "runs": 0, "run_yds": 0, "comp": 0, "att": 0, "pass_yds": 0}
	var kinds := {"pressure": 0, "covered": 0, "escape": 0}
	var bands := {}      # band -> [dropbacks, scrambles, yards]
	var anim_n: int = 0
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 7100 + g})
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var qb: Player = ctx.off_team.player_at("QB")
			var qkey: String = "%s:%s" % [qb.team_id, qb.full_name] if qb != null else ""
			var before: Dictionary = (gs.tracker.players.get(qkey, {}) as Dictionary).duplicate()
			var oid: String = ctx.off_team.id
			var tb: Dictionary = (gs.tracker.teams[oid] as Dictionary).duplicate()
			var conv_try: bool = gs.conv_team != null      # (a two-point try is not in the box score)
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage" or res.outcome == "penalty" or conv_try:
				continue
			if String(ctx.off_call["type"]) == "run":
				if res.outcome == "run":
					t["runs"] += 1
					t["run_yds"] += res.yards
				continue
			t["drop"] += 1
			var bd: String = _band(qb.stat("mobility"))
			if not bands.has(bd):
				bands[bd] = [0, 0, 0]
			bands[bd][0] += 1
			match res.outcome:
				"sack":
					t["sack"] += 1
				"complete":
					t["comp"] += 1
					t["att"] += 1
					t["pass_yds"] += res.yards
				"incomplete", "interception":
					t["att"] += 1
			if not res.scramble:
				continue
			t["scr"] += 1
			t["yds"] += res.yards
			bands[bd][1] += 1
			bands[bd][2] += res.yards
			kinds[res.scramble_kind] = int(kinds.get(res.scramble_kind, 0)) + 1
			if res.lines.has("He slides before the hit."):
				t["slide"] += 1
			if res.lines.has("He gets out of bounds."):
				t["side"] += 1
			if res.explosive:
				t["exp"] += 1
			if res.touchdown:
				t["td"] += 1
			if res.outcome != "run" or res.carrier_slot != ctx.real_o("QB") or res.lines.has("FUMBLE!"):
				ok = false
				print("  BAD BOOKING: outcome %s carrier %s  %s" % [res.outcome, res.carrier_slot, " ".join(res.lines)])
			if true:
				var after: Dictionary = gs.tracker.players.get(qkey, {})
				if int(after.get("rush_att", 0)) != int(before.get("rush_att", 0)) + 1 or int(after.get("pass_att", 0)) != int(before.get("pass_att", 0)):
					ok = false
					print("  BAD STATS: rush_att %s -> %s, pass_att %s -> %s" % [before.get("rush_att"), after.get("rush_att"), before.get("pass_att"), after.get("pass_att")])
				if int(after.get("scrambles", 0)) != int(before.get("scrambles", 0)) + 1 or int(after.get("scr_yds", 0)) != int(before.get("scr_yds", 0)) + res.yards:
					ok = false
					print("  BAD QB SCRAMBLES: %s -> %s, yds %s -> %s (%d)" % [before.get("scrambles"), after.get("scrambles"), before.get("scr_yds"), after.get("scr_yds"), res.yards])
				var ta: Dictionary = gs.tracker.teams[oid]
				var xp_want: int = 1 if res.yards >= 10 else 0
				if int(ta["scrambles"]) != int(tb["scrambles"]) + 1 or int(ta["scramble_yds"]) != int(tb["scramble_yds"]) + res.yards \
						or int(ta["explosive_pass"]) != int(tb["explosive_pass"]) + xp_want or int(ta["explosive_run"]) != int(tb["explosive_run"]) \
						or int(ta["n_pass"]) != int(tb["n_pass"]) + 1 or int(ta["n_rush"]) != int(tb["n_rush"]):
					ok = false
					print("  BAD TEAM STATS: scrambles %d -> %d, expl pass %d -> %d, expl run %d -> %d, n_pass %d -> %d, n_rush %d -> %d (%d yds)" % [tb["scrambles"], ta["scrambles"],
							tb["explosive_pass"], ta["explosive_pass"], tb["explosive_run"], ta["explosive_run"], tb["n_pass"], ta["n_pass"], tb["n_rush"], ta["n_rush"], res.yards])
			# the animation: the quarterback ends at the spot with the ball
			var an: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("LB", ctx.def_team, "LB_M"))      # (the animator needs a viewer)
			anim_n += 1
			var qtr: Array = an["tracks"]["o:QB"]
			var endp: Vector2 = qtr[qtr.size() - 1][1]
			var ball: Array = an["ball"]
			var bend: Vector2 = ball[ball.size() - 1][1]
			if absf(endp.x - float(res.yards)) > 1.5 or bend.distance_to(endp) > 1.5:
				ok = false
				print("  BAD ANIM: %d yds, QB ends %s, ball ends %s" % [res.yards, str(endp), str(bend)])
			var dur: float = float(an["duration"])
			for key in an["tracks"]:      # nobody on the field moves faster than a player can (the audit's 12 yd/s)
				var tr: Array = an["tracks"][key]
				var mine: bool = key == "o:QB" or key == String(an.get("tackler", ""))      # the tracks the scramble draws; others are only noted
				for i in range(1, tr.size()):
					var dt: float = (float(tr[i][0]) - float(tr[i - 1][0])) * dur
					if dt > 0.0 and (tr[i][1] as Vector2).distance_to(tr[i - 1][1]) / dt > 12.0:
						if mine:
							ok = false
						print("  %s: " % ("TOO FAST" if mine else "note, fast") + "%s %s %.0f yd/s at t %.2f-%.2f (%d yds, %s, dur %.1f, tackler %s)" % [ctx.off_call["id"], key, (tr[i][1] as Vector2).distance_to(tr[i - 1][1]) / dt, float(tr[i - 1][0]), float(tr[i][0]), res.yards, res.scramble_kind, dur, String(an.get("tackler", ""))])
						break
			var tkey: String = String(an.get("tackler", ""))
			if not res.touchdown:
				if tkey == "" or res.tackler_slot == "":
					ok = false
					print("  NO TACKLER: %s" % " ".join(res.lines))
				elif PlayAnimator.sample(an["tracks"][tkey], 1.0).distance_to(bend) > 2.2:
					ok = false
					print("  TACKLER NOT THERE: %s %.1f yds off (%d yds)" % [tkey, PlayAnimator.sample(an["tracks"][tkey], 1.0).distance_to(bend), res.yards])
			if anim_n <= 4:
				print("  e.g. [%s] %s" % [res.scramble_kind, " ".join(res.lines)])
		# the end of the game: the recap row and the ledger
		for side in [a, b]:
			var st: Dictionary = gs.tracker.teams[(side as Team).id]
			var want: String = "%d for %d yds" % [st["scrambles"], st["scramble_yds"]]
			var row_ok: bool = false
			for r in gs.tracker.team_rows(a, b, gs.score):
				if String(r[0]) == "QB scrambles":
					row_ok = String(r[1 if side == a else 2]) == want
			if not row_ok:
				ok = false
				print("  BAD RECAP ROW: want %s" % want)
		var led := GameLedger.new()
		led.absorb_box(gs)
		for k in gs.tracker.players:
			var box: Dictionary = gs.tracker.players[k]
			if int(box["scrambles"]) > 0:
				var line: Dictionary = led.lines.get(k, {})
				if int(line.get("scrambles", 0.0)) != int(box["scrambles"]):
					ok = false
					print("  BAD LEDGER: %s scrambles %s vs box %d" % [k, line.get("scrambles"), box["scrambles"]])
	var drop: int = maxi(t["drop"], 1)
	var scr: int = maxi(t["scr"], 1)
	print("dropbacks %d  scrambles %d = %.1f%%   (pressure %d, covered %d, escape %d)" % [t["drop"], t["scr"], 100.0 * t["scr"] / drop, kinds["pressure"], kinds["covered"], kinds["escape"]])
	print("yards/scramble %.1f   slides %d  sideline %d  breakaways %d  TDs %d" % [float(t["yds"]) / scr, t["slide"], t["side"], t["exp"], t["td"]])
	for bd in ["<62", "62-71", "72-84", "85+"]:
		if bands.has(bd):
			var r: Array = bands[bd]
			print("  mobility %-6s dropbacks %5d  scrambles %4d = %4.1f%%  %.1f yds" % [bd, r[0], r[1], 100.0 * r[1] / maxi(r[0], 1), float(r[2]) / maxi(r[1], 1)])
	print("sack rate %.1f%%   comp %.1f%%  yds/att %.2f   runs %d at %.2f yds" % [100.0 * t["sack"] / drop, 100.0 * t["comp"] / maxi(t["att"], 1), float(t["pass_yds"]) / maxi(t["att"], 1), t["runs"], float(t["run_yds"]) / maxi(t["runs"], 1)])
	if t["scr"] == 0 and not off:
		ok = false
	print("OK" if ok else "FAILED")
	quit(0 if ok else 1)
