extends SceneTree
## Motion audit for EVERY defender on a play: orbiting the ball carrier, rubber-banding (closing and falling back again and again),
## speed spikes, sharp direction reversals. Switches (a 0/1 string): limiter, trailing, smoothing, e.g. "101" = limiter on, trailing off, smoothing on.
## godot --headless --path . --script res://tools/anim_motion_audit.gd -- [switches] [games per team]

var issues: Dictionary = {}
var plays: int = 0


func _flag(cat: String, ex: String) -> void:
	if not issues.has(cat):
		issues[cat] = {"count": 0, "examples": []}
	issues[cat]["count"] += 1
	if (issues[cat]["examples"] as Array).size() < 3:
		issues[cat]["examples"].append(ex)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var sw: String = args[0] if args.size() > 0 else "111"
	var per: int = int(args[1]) if args.size() > 1 else 2
	PlayAnimator.dbg_limit = sw[0] == "1"
	PlayAnimator.dbg_smooth = sw[2] == "1"
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for i in ids.size():
		for g in per:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[ids[i]], teams[oid], pb)
			var role: PlayerRole = RoleRegistry.create("S", teams[ids[i]], "S_F")
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				if ctx.kind == "scrimmage" and res.outcome != "penalty" and not res.matchups.is_empty():
					var a: Dictionary = PlayAnimator.build(ctx, res, role)
					plays += 1
					_check(ctx, res, a)
				gs.apply_result(ctx, res)
	print("switches %s, plays %d" % [sw, plays])
	var cats: Array = issues.keys()
	cats.sort()
	for c in cats:
		print("[%d] %s" % [issues[c]["count"], c])
		for ex in issues[c]["examples"]:
			print("      e.g. ", ex)
	quit()


func _pos(a: Dictionary, key: String, t: float) -> Vector2:
	var pf: float = float(a.get("pre_frac", 0.0))
	return PlayAnimator.sample(a["tracks"][key], pf + t * (1.0 - pf))


func _check(ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var tracks: Dictionary = a["tracks"]
	var sec: float = float(a["duration"]) * (1.0 - float(a.get("pre_frac", 0.0)))
	var tag: String = "%s vs %s [%s %d]" % [String(ctx.off_call.get("name", "?")), String(ctx.def_call.get("name", "?")), res.outcome, res.yards]
	var ckey: String = ""
	var t_from: float = 0.0
	if res.outcome == "run":
		ckey = "o:" + (res.carrier_slot if res.carrier_slot != "" else "RB")
	elif res.outcome == "complete":
		ckey = "o:" + res.target_slot
		t_from = float(a.get("t_catch", 0.0))
	var steps: int = 60
	for k in tracks:
		var ks: String = String(k)
		if not ks.begins_with("d:"):
			continue
		var down_t: float = float((a["down"] as Dictionary).get(k, 9.0))
		# speed spikes and reversals over the whole play
		var prev: Vector2 = _pos(a, k, 0.0)
		var prev_dir: Vector2 = Vector2.ZERO
		var rev: int = 0
		var dt: float = sec / float(steps)
		for i in range(1, steps + 1):
			var t: float = float(i) / float(steps)
			if t > down_t:
				break
			var cur: Vector2 = _pos(a, k, t)
			var dv: Vector2 = cur - prev
			if dv.length() / dt > 13.0:
				_flag("speed spike above 13 yds/s", "%s %s: %.1f yds/s" % [tag, ks, dv.length() / dt])
			if dv.length() > 0.25:
				if prev_dir != Vector2.ZERO and dv.normalized().dot(prev_dir) < -0.3:
					rev += 1
				prev_dir = dv.normalized()
			prev = cur
		if rev >= 3:
			_flag("direction reversals (3+)", "%s %s: %d" % [tag, ks, rev])
		if ckey == "" or not tracks.has(ckey):
			continue
		# orbiting and rubber-banding relative to the ball carrier after the catch / handoff
		var swept: float = 0.0
		var near_len: float = 0.0
		var near_steps: int = 0
		var prev_v: Vector2 = Vector2.ZERO
		var ds: Array = []
		for i in range(0, steps + 1):
			var t2: float = t_from + (1.0 - t_from) * float(i) / float(steps)
			if t2 > down_t:
				break
			var v: Vector2 = _pos(a, k, t2) - _pos(a, ckey, t2)
			ds.append(v.length())
			if v.length() < 9.0 and v.length() > 0.4 and prev_v != Vector2.ZERO:
				swept += absf(prev_v.angle_to(v))
				near_len += (_pos(a, k, t2) - _pos(a, k, maxf(t2 - (1.0 - t_from) / float(steps), 0.0))).length()
				near_steps += 1
			prev_v = v if (v.length() < 9.0 and v.length() > 0.4) else Vector2.ZERO
		var near_speed: float = near_len / maxf(float(near_steps) * (1.0 - t_from) / float(steps) * sec, 0.01)
		if swept > deg_to_rad(240.0) and near_speed > 4.0:
			var trace: String = ""
			for i in range(0, steps + 1, 4):
				var t3: float = t_from + (1.0 - t_from) * float(i) / float(steps)
				var dp: Vector2 = _pos(a, k, t3)
				var cp: Vector2 = _pos(a, ckey, t3)
				trace += " d(%.1f,%.1f)c(%.1f,%.1f)" % [dp.x, dp.y, cp.x, cp.y]
			_flag("orbits the ball carrier (240+ degrees)", "%s %s: %.0f degrees tackler=%s assists=%s%s" % [tag, ks, rad_to_deg(swept), res.tackler_slot, str(res.assist_slots), trace])
		var ext: int = 0
		var last_ext: float = ds[0] if not ds.is_empty() else 0.0
		var dirn: int = 0
		for i in range(1, ds.size()):
			var dd: float = float(ds[i]) - last_ext
			if dirn >= 0 and dd < -2.0:
				if dirn == 1:
					ext += 1
				dirn = -1
				last_ext = float(ds[i])
			elif dirn <= 0 and dd > 2.0:
				if dirn == -1:
					ext += 1
				dirn = 1
				last_ext = float(ds[i])
			elif (dirn == 1 and dd > 0.0) or (dirn == -1 and dd < 0.0):
				last_ext = float(ds[i])
		if ext >= 3:
			_flag("rubber-bands on the carrier (closes and falls back 3+ times)", "%s %s: %d swings" % [tag, ks, ext])
