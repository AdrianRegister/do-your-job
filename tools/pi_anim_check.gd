extends "res://tools/anim_audit.gd"
## The animations of pass interference flags (rules.pi_model scaled way up so nearly every throw draws one): every pass play against
## every defensive call, first with defensive pass interference only, then offensive only. Each animation gets the full anim_audit
## checks on the pass it acts out (PlayAnimator._pi_shadow: speeds, captions, blocks, ball speed) plus these, against the log:
##  - it is the real pass play (a drop and a throw), not the short penalty stub, and the pass's own outcome lines are gone
##    (no "Incomplete", "breaks it up", "tackled by", "INTERCEPTED", "TOUCHDOWN");
##  - the call is told: the FLAG caption names the man the log flags, and the last caption is the right enforcement (DPI: the spot foul
##    and its yards or the 1; OPI: 10 yards, replay the down, and "wiped out" when he had caught it);
##  - the flag is thrown where the foul is (near the receiver) and when it happens (DPI: the ball in the air; OPI: at the break);
##  - DPI: the defender flagged is on the receiver when the ball arrives.
## godot --headless --path . --script res://tools/pi_anim_check.gd -- [reps per pairing, default 1]

var pi_issues: int = 0
## The regular audit's own warnings (anim_audit shows them on every kind of pass at about the same rate): listed, but not failures here.
const GENERIC: Array = ["receiver LOST the rep but is open", "receiver WON the rep but defender is on top of him", "tackler is NOT at the spot where the play ends",
		"defender is not sticky after the catch (gap mid-run)", "free defender runs THROUGH a lineman", "teleport: player moves > 12 yd/s"]


## The last caption of a pass interference snap is the call, not the pass's gain: that check of the regular audit does not apply.
func _flag(cat: String, ex: String) -> void:
	if cat == "final caption yardage != result":
		return
	super._flag(cat, ex)
var counts: Dictionary = {"dpi": 0, "opi": 0, "opi_caught": 0, "dpi_goal": 0}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var reps: int = int(args[0]) if args.size() > 0 else 1
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var pm: Dictionary = pb.rules["pi_model"]
	var om: Dictionary = pm["opi"]
	var role: PlayerRole = RoleRegistry.create("CB", teams["BAL"], "CB_L")
	var pkgs: Array = pb.packages.keys().filter(func(k): return not String(k).begins_with("_"))
	for mode in ["dpi", "opi"]:
		pm["scale"] = 12.0 if mode == "dpi" else 0.0
		om["scale"] = 12.0 if mode == "opi" else 0.0
		var gs := GameState.new()
		gs.start(teams["CIN"], teams["BAL"], pb)
		gs.role = role
		for o in pb.offense:
			var play: Dictionary = pb.offense[o]
			if String(play["type"]) != "pass":
				continue
			for d in pb.defense:
				var got: int = 0
				for r in reps * 10:
					if got >= reps:
						break
					var spot: int = 30 if r % 3 != 2 else 82      # (some snaps in the red zone: a DPI there goes to the 1)
					gs.ball_on = spot
					gs.down = 1 + r % 2
					var plist: Array = play.get("personnel", ["11"])
					var pers: String = String(plist[randi() % plist.size()])
					var pkg: String = String(pkgs[randi() % pkgs.size()])
					if pers == "13" or pers == "22":
						pkg = "base"
					var ftab: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
					var form: String = String(ftab[randi() % ftab.size()]) if not ftab.is_empty() else "ace"
					var ctx: PlayContext = gs.resolver.build_context(teams["CIN"], teams["BAL"], play, pb.defense[d], 0.0, pers, pkg, 0.0, form, "", "")
					ctx.ball_on = spot
					ctx.down = gs.down
					var res: PlayResult = gs.execute(ctx)
					var want: String = "pi" if mode == "dpi" else "opi"
					if res.outcome != "penalty" or res.penalty_kind != want:
						continue
					got += 1
					counts[mode] += 1
					if mode == "opi" and res.pi_caught:
						counts["opi_caught"] += 1
					if mode == "dpi" and ctx.ball_on + res.yards >= 99:
						counts["dpi_goal"] += 1
					var a: Dictionary = PlayAnimator.build(ctx, res, role)
					total_anims += 1
					_check(String(o), String(d), ctx, PlayAnimator._pi_shadow(ctx, res), a)
					_pi_check(String(o), String(d), ctx, res, a)
	print("audited %d pass interference animations: %s" % [total_anims, str(counts)])
	var real: int = 0
	for cat in issues:
		if GENERIC.has(cat):
			print("(generic, as in anim_audit) [%d] %s" % [issues[cat]["count"], cat])
			continue
		real += 1
		print("[%d] %s" % [issues[cat]["count"], cat])
		for ex in issues[cat]["examples"]:
			print("      e.g. ", String(ex).left(400))
	if real == 0:
		print("NO PASS INTERFERENCE ISSUES")
	quit(0 if real == 0 and total_anims > 0 else 1)


func _pi_check(o: String, d: String, ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var dpi: bool = res.penalty_kind == "pi"
	var tag: String = "%s vs %s [%s %d%s] %s/%s" % [o, d, res.penalty_kind, res.yards, " caught" if res.pi_caught else "", ctx.formation, ctx.personnel]
	var caps: Array = a["callouts"]
	var text: String = ""
	for c in caps:
		text += String(c[1]) + " | "
	if not a.has("t_throw"):
		_flag("drawn as the penalty stub, not the pass", "%s dur %.2f has t_throw %s target %s in align %s" % [tag, float(a["duration"]), str(a.has("t_throw")), res.target_slot, str(PlayAnimator.OFF_ALIGN.has(res.target_slot))])
		return
	for bad in ["Incomplete", "breaks it up", "tackled by", "INTERCEPTED", "TOUCHDOWN", "catches it in", "throws it away"]:
		if text.contains(bad):
			_flag("the pass's own outcome is still told (%s)" % bad, "%s %s" % [tag, text])
	var fslot: String = res.penalty_def if dpi else res.target_slot
	var fp: Player = ctx.def_team.player_at(fslot) if dpi else ctx.off_team.player_at(fslot)
	var want_flag: String = "FLAG! %s pass interference on #%d %s" % ["Defensive" if dpi else "Offensive", fp.number, PlayAnimator._nm(fp)]
	if not text.contains(want_flag):
		_flag("FLAG caption does not name the log's man", "%s want '%s': %s" % [tag, want_flag, text])
	var last: String = String(caps[caps.size() - 1][1]) if not caps.is_empty() else ""
	if dpi:
		var want_last: String = "ball on the 1" if ctx.ball_on + res.yards >= 99 else "%d yards and a first down" % res.yards
		if not last.contains(want_last):
			_flag("DPI enforcement caption wrong", "%s want '%s', got '%s'" % [tag, want_last, last])
	else:
		if not last.contains("10 yards, replay the down") or (res.pi_caught != last.contains("wiped out")):
			_flag("OPI enforcement caption wrong", "%s got '%s'" % [tag, last])
	var flag: Array = a["flag"]
	if flag.is_empty():
		_flag("no flag thrown", tag)
		return
	var rk: String = "o:" + res.target_slot
	var tf: float = float(flag[0])
	var t_c: float = float(a["t_catch"])
	var t_t: float = float(a["t_throw"])
	if dpi and (tf < t_t or tf > t_c + 0.01):
		_flag("DPI flag not thrown while the ball is in the air", "%s flag %.2f throw %.2f catch %.2f" % [tag, tf, t_t, t_c])
	if not dpi and absf(tf - t_t) > 0.12:
		_flag("OPI flag not thrown at the break", "%s flag %.2f throw %.2f" % [tag, tf, t_t])
	var fpos: Vector2 = flag[1]
	if fpos.distance_to(_pos(a, rk, tf)) > 2.5:
		_flag("flag not where the foul is", "%s dist %.1f" % [tag, fpos.distance_to(_pos(a, rk, tf))])
	if dpi:
		var dk: String = "d:" + res.penalty_def
		if not (a["tracks"] as Dictionary).has(dk):
			_flag("no track for the defender flagged", tag)
		elif _pos(a, dk, t_c).distance_to(_pos(a, rk, t_c)) > 2.5:
			var cov: String = ""
			for m in ctx.matchups:
				if m.role == "route" and m.off_slot == res.target_slot:
					cov = String(m.def_slot)
			_flag("DPI defender not on the receiver when the ball arrives", "%s %s (cover %s, target %s) dist %.1f t_c %.2f dpos %s rpos %s" % [tag, dk, cov, res.target_slot, _pos(a, dk, t_c).distance_to(_pos(a, rk, t_c)), t_c, str(_pos(a, dk, t_c)), str(_pos(a, rk, t_c))])
