extends SceneTree
## Defensive line twists (drawn only, see PlayAnimator._stunt): builds pass animations and checks
##  - how often a stunt is drawn and the mix of kinds (T-E, E-T, T-T), by front,
##  - each stunting rusher meets HIS engine blocker at the meeting time (the pairs are the engine's),
##  - nobody on a stunt runs faster than he can (raw paths, before the speed limiter),
##  - a sack by a stunting rusher still lands on the quarterback at the sack time,
##  - a human defensive lineman is never in a stunt; a human blocker can face one.
## godot --headless --path . --script res://tools/stunt_anim_check.gd -- [tries]

var ok: bool = true


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var tries: int = int(cl[0]) if cl.size() > 0 else 600
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	_run(teams, pb, RoleRegistry.create("LB", teams["PHI"], "LB_M"), tries, "LB (defense, not on the line)")
	_run(teams, pb, RoleRegistry.create("DL", teams["PHI"], "DE_L"), tries, "DL DE_L (human rusher)")
	_run(teams, pb, RoleRegistry.create("OL", teams["KC"], "LG"), tries, "OL LG (human blocker)")
	print("OK" if ok else "FAIL")
	quit(0 if ok else 1)


func _run(teams: Dictionary, pb: Playbook, role: PlayerRole, tries: int, label: String) -> void:
	var n_pass: int = 0
	var n_stunt: int = 0
	var kinds: Dictionary = {}
	var by_front: Dictionary = {}
	var far_meet: int = 0
	var fast: int = 0
	var sack_n: int = 0
	var sack_off: int = 0
	var human_in: int = 0
	var human_faced: int = 0
	var beats_left: int = 0
	var ex: Array = []
	var gs: GameState = null
	var g: int = 0
	var guard: int = 0
	while n_pass < tries and guard < tries * 6:
		guard += 1
		if gs == null or gs.game_over:
			gs = GameState.new()
			gs.start(teams["KC"], teams["PHI"], pb, {"seed": 777 + g})
			gs.role = role
			g += 1
		var ctx: PlayContext = gs.prepare_play()
		var res: PlayResult = gs.execute(ctx)
		gs.apply_result(ctx, res)
		var o: String = String(ctx.off_call.get("id", ""))
		var d: String = String(ctx.def_call.get("id", ""))
		if ctx.kind != "scrimmage" or res.outcome == "penalty" or String(ctx.off_call["type"]) != "pass" or bool(ctx.off_call.get("screen", false)):
			continue
		n_pass += 1
		var fr: Array = by_front.get(ctx.front, [0, 0])
		fr[0] += 1
		PlayAnimator.dbg_limit = false
		var raw: Dictionary = PlayAnimator.build(ctx, res, role)
		PlayAnimator.dbg_limit = true
		var fin: Dictionary = PlayAnimator.build(ctx, res, role)
		if not raw.has("stunt"):
			by_front[ctx.front] = fr
			continue
		fr[1] += 1
		by_front[ctx.front] = fr
		n_stunt += 1
		var st: Dictionary = raw["stunt"]
		kinds[st["kind"]] = int(kinds.get(st["kind"], 0)) + 1
		if [String(st["crasher"]), String(st["looper"]), String(st["c_block"]), String(st["l_block"])].has(role.slot):
			if ctx.human_slot == role.slot:      # (set only when the human's own team has that side of the ball)
				if role.side == "defense":
					human_in += 1
				else:
					human_faced += 1
		var dur: float = float(raw["duration"])
		for pr in [["crasher", "c_block", "t_c"], ["looper", "l_block", "t_l"]]:
			var dk: String = "d:" + String(st[pr[0]])
			var okey: String = "o:" + String(st[pr[1]])
			var tm: float = float(st[pr[2]])
			for an in [raw, fin]:
				var dist: float = PlayAnimator.sample(an["tracks"][dk], tm).distance_to(PlayAnimator.sample(an["tracks"][okey], tm))
				if dist > 2.0:
					far_meet += 1
					if ex.size() < 6:
						ex.append("%s %s vs %s: %.1f yd apart at the meeting (%s, %s) raw=%s t=%.3f won=%s dbl=%s\n     D %s\n     O %s" % [st["kind"], dk, okey, dist, o, d, str(an == raw), tm, str(res.outcome), str(ctx.dbl), str(an["tracks"][dk].slice(0, 8)), str(an["tracks"][okey].slice(0, 8))])
			# raw speeds (the limiter would hide a jump): rusher and blocker, up to the meeting
			for kk in [dk, okey]:
				var pl: Player = ctx.def_team.player_at(String(kk).substr(2)) if String(kk).begins_with("d:") else ctx.off_team.player_at(String(kk).substr(2))
				var vmax: float = PlayAnimator.speed_of(pl) * 1.15
				var t0: float = float(raw.get("pre_frac", 0.0))      # (after the pre-snap motion stretch)
				var prev: Vector2 = PlayAnimator.sample(raw["tracks"][kk], t0)
				for s in range(1, 61):
					var t: float = t0 + (tm - t0) * float(s) / 60.0
					var p: Vector2 = PlayAnimator.sample(raw["tracks"][kk], t)
					if p.distance_to(prev) / ((tm - t0) / 60.0 * dur) > vmax:
						fast += 1
						if ex.size() < 6:
							ex.append("%s %s too fast before the meeting (%s, %s)" % [st["kind"], kk, o, d])
						break
					prev = p
		if (res.outcome == "sack" or res.outcome == "fumble_lost") and (res.blame_slot == String(st["c_block"]) or res.blame_slot == String(st["l_block"])):
			sack_n += 1
			var rk: String = "d:" + String(st["crasher"] if res.blame_slot == String(st["c_block"]) else st["looper"])
			var pf: float = float(fin.get("pre_frac", 0.0))
			var ts: float = pf + 0.72 * (1.0 - pf)      # the sack time, after the pre-snap motion stretch
			if PlayAnimator.sample(fin["tracks"][rk], ts).distance_to(PlayAnimator.sample(fin["tracks"]["o:QB"], ts)) > 2.5:
				sack_off += 1
		var lm_name: String = ""
		for m in ctx.matchups:
			if (m as Matchup).role == "rush" and String((m as Matchup).def_slot) == String(st["looper"]):
				lm_name = "%s beats %s" % [PlayAnimator._nm((m as Matchup).def_player), PlayAnimator._nm((m as Matchup).off_player)]
		for c in fin["callouts"]:
			if String(c[1]) == lm_name:
				beats_left += 1
	print("== %s ==" % label)
	print("dropbacks %d | stunts %d (%.1f%%) | kinds %s" % [n_pass, n_stunt, 100.0 * float(n_stunt) / maxf(float(n_pass), 1.0), str(kinds)])
	for f in by_front:
		print("  front %-10s %4d dropbacks, %3d stunts" % [f, by_front[f][0], by_front[f][1]])
	print("meetings more than 2 yd apart %d | too fast %d | stunt sacks %d (off the QB %d) | human DL in a stunt %d | human OL facing one %d | leftover 'beats' captions %d" % [far_meet, fast, sack_n, sack_off, human_in, human_faced, beats_left])
	for e in ex:
		print("  e.g. ", e)
	if far_meet > 0 or fast > 0 or sack_off > 0 or human_in > 0 or beats_left > 0:
		ok = false
	if role.slot != "DE_L" and n_stunt == 0:
		ok = false
