class_name LinebackerRole
extends PlayerRole
## The linebacker: fits the run (a block rep or the tackle contest), covers a back / tight end / slot
## in man or zone, and sometimes blitzes. Choices: a read of the play (run / pass / play-action) that
## picks how he plays his keys, a block or coverage duel, the tackle style (wrap up vs big hit) and a
## blitz move. Momentum: the defense meter; flavored channel: RUN-STUFF (lifts the whole front).

const SLOTS: Array = ["LB_L", "LB_M", "LB_R"]
const SAMPLE: float = 12.0


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "defense"
	group_label = "Linebacker"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"fit_reps": 0, "fit_wins": 0,
		"tackles": 0, "solo": 0, "assists": 0, "tfl": 0.0, "missed": 0, "stops": 0, "ff": 0, "fr": 0,
		"cov_snaps": 0, "cov_wins": 0, "targets": 0, "completions": 0, "cov_yards": 0, "ints": 0, "pbu": 0, "pi": 0, "qb_miss": 0, "dropped": 0,
		"blitz_reps": 0, "blitz_wins": 0, "sacks": 0.0,
		"free_reps": 0, "forced_fumbles": 0, "big_hits": 0,
		"team_run_att": 0, "team_run_yds": 0, "team_pass_att": 0, "team_pass_yds": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"stuff_net": 0.0, "stuff_peak": 0.0, "stuff_low": 0.0,
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("LB", stat, field, fallback)


func _is_cover(m: Matchup) -> bool:
	return m.role == "route" or m.role == "route_rep"


## A "rush" rep where the call has the linebacker dropping into a zone (the offense's bonus is built
## in): for him it is a coverage-drop rep, not a blitz.
func _is_drop(ctx: PlayContext, m: Matchup) -> bool:
	if m.role != "rush":
		return false
	var pr: Dictionary = ctx.def_call.get("pass_pairs", {}).get(ctx.base_o(m.off_slot), {})
	return float(pr.get("mod", 0.0)) < 0.0 and not ctx.def_call.get("extra_pairs", {}).has(ctx.base_d(slot))


## His main rep skips the built-in "drop" rush rep (the call's zone drop vs a blocker): that one is
## nominal and always favours the offense, so it should not be the rep he is shown.
func primary_matchup(ctx: PlayContext) -> Matchup:
	if not is_on_field(ctx):
		return null
	var fallback: Matchup = null
	for m in ctx.matchups:
		if m.def_slot != slot:
			continue
		if _is_drop(ctx, m):
			fallback = m if fallback == null else fallback
			continue
		return m
	return fallback


## The matchup text is written for the offense; a defender gets his own assignment.
func assignment_text(ctx: PlayContext) -> String:
	var m: Matchup = primary_matchup(ctx)
	if m == null:
		return ""
	var foe: String = their_player(m).full_name
	if m.role == "block":
		if bool(m.meta.get("pull", false)):
			return "%s is PULLING to lead through the hole: meet him in the gap, do not let him wash you out, then find the ball carrier." % foe
		return "Fit your gap against %s: take him on or slip him, then find the ball carrier." % foe
	if m.role == "carry":
		return "Read the blocks, fill the hole and tackle %s before he gets past you." % foe
	if _is_cover(m):
		var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
		return "%s coverage on %s: %s" % ["Zone" if zone else "Man",
				foe, "carry him through your zone and break on the ball." if zone else "stay on him wherever he goes."]
	if m.role == "rush":
		if _is_drop(ctx, m):
			return "Drop into your hook zone and read the quarterback; %s will try to wall you off." % foe
		return "BLITZ: beat %s and get to the quarterback." % foe
	if m.role == "pursuit":
		return "Nobody is on you: flow to the ball."
	if m.role == "screen":
		return "The offense is setting up a screen: do not bite on the rush, shed %s and run down the back." % foe
	return "Win your rep against %s." % foe


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	var g: String = grade_text(m)
	if m.role == "block":
		# the text must agree with what the play actually did
		var gained: bool = _last_outcome == "run" and _last_yards >= 4
		match g:
			"DOMINANT WIN":
				if gained:
					return "You shed %s, but the run still finds %d yards elsewhere." % [foe, _last_yards]
				return "You shed %s and blow up the play!" % foe
			"WIN":
				if gained:
					return "You win your gap against %s, but the play goes for %d." % [foe, _last_yards]
				return "You fit the gap against %s." % foe
			"LOSS":
				return "%s gets a hat on you." % foe
			"BEATEN BADLY":
				return "%s buries you and the hole is wide open!" % foe
	elif m.role == "carry":
		match g:
			"DOMINANT WIN":
				return carry_win_text(foe, true)
			"WIN":
				return carry_win_text(foe, false)
			"LOSS":
				return "%s slips past you." % foe
			"BEATEN BADLY":
				return "%s makes you miss badly!" % foe
	elif _is_cover(m):
		match g:
			"DOMINANT WIN":
				return cover_win_text(m, foe, true)
			"WIN":
				return cover_win_text(m, foe, false)
			"LOSS":
				if cv_outcome == "incomplete" and cv_defended == slot:
					return "%s gets a step on you, but you recover and get a hand on the ball." % foe
				return "%s gets a step on you." % foe
			"BEATEN BADLY":
				return "%s leaves you in the dust." % foe
	elif m.role == "rush":
		match g:
			"DOMINANT WIN":
				return "You come free and hit the quarterback!"
			"WIN":
				return "You get a push on %s." % foe
			"LOSS":
				return "%s stones you." % foe
			"BEATEN BADLY":
				return "%s picks you up cleanly." % foe
	elif m.role == "pursuit":
		return "You %s." % ("flow to the ball" if you_won(m) else "are a step late")
	return ""


# ---------------------------------------------------------------- record

var _last_yards: int = 0
var _last_outcome: String = ""


func record(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage" or ctx.def_team != team:
		return
	note_cover_result(res)
	_last_yards = res.yards
	_last_outcome = res.outcome
	if on_bench() or (strict_snaps and not is_on_field(ctx)):
		tally["bench_snaps"] += 1
		return
	if not ctx.slot_active(false, slot):
		return
	tally["snaps"] += 1
	var m: Matchup = primary_matchup(ctx)
	if m != null and not light:      # (light: a ledger shadow role skips the choice bookkeeping, which never reaches the grade)
		var counts: Dictionary = tally["choices"]
		for g in choice_groups(ctx, m):
			var gid: String = String(g["id"])
			var per: Dictionary = counts.get(gid, {})
			var k: String = selected_option(ctx, g)
			per[k] = int(per.get(k, 0)) + 1
			counts[gid] = per
			var rid: String = String(g.get("read", ""))
			if rid != "" and ctx.reads.has(rid):      # (only a read he was actually shown: the group the play turned out to need may not have been offered)
				var book: ChoiceBook = ChoiceBook.shared()
				var truth: String = book.truth_key(rid, ctx)
				tally["calls_made"] += 1
				if book.option_value(rid, truth, k) >= book.option_value(rid, truth, book.best_option(rid, truth)) - 0.01:
					tally["calls_best"] += 1
				if bool(ctx.reads.get(rid, {}).get("correct", false)):
					tally["reads_right"] += 1
	tally["energy_sum"] += me.energy
	tally["energy_min"] = minf(float(tally["energy_min"]), me.energy)
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	# every rep of his on this snap
	var carry_seen: int = 0
	for rm in ctx.matchups:
		if rm.def_slot != slot or not rm.rolled:
			continue
		var won: bool = you_won(rm)
		if rm.role == "rush" and _is_drop(ctx, rm):
			continue   # nominal zone-drop rep: not counted
		elif rm.role == "block":
			tally["fit_reps"] += 1
			tally["fit_wins"] += 1 if won else 0
			if won and res.yards <= 3 and res.outcome == "run":
				tally["stops"] += 1
		elif _is_cover(rm):
			tally["cov_snaps"] += 1
			tally["cov_wins"] += 1 if won else 0
			# only the man the quarterback actually threw against (the target's real coverage matchup) is
			# credited; a hook-zone or decoy rep on the same receiver is not
			if res.target_slot == rm.off_slot and rm.role == "route":
				tally["targets"] += 1
				match res.pass_outcome():      # (a catch fumbled away is still a completion allowed)
					"complete":
						tally["completions"] += 1
						tally["cov_yards"] += res.yards
					"interception":
						if _int_is_his(res):
							tally["ints"] += 1
					"incomplete":
						if res.defended_by == slot:
							tally["pbu"] += 1
						elif res.miss_reason == "dropped":
							tally["dropped"] += 1
						else:
							tally["qb_miss"] += 1
		elif rm.role == "rush":
			tally["blitz_reps"] += 1
			tally["blitz_wins"] += 1 if won else 0
		elif rm.role == "pursuit":
			tally["free_reps"] += 1
	if res.penalty_kind == "pi" and res.penalty_def == slot:
		tally["pi"] += 1
	if _window_int(res):
		tally["ints"] += 1
	if res.big_hit == slot:
		tally["big_hits"] += 1
		if not _hit_by_route_owner(res):
			tally["pbu"] += 1
	apply_defense_credit(ctx, res)   # tackles, assists, sacks, forced fumbles, recoveries (NFL-style)
	if res.broken.has(slot):
		tally["missed"] += res.broken.count(slot)      # the carrier / receiver broke his tackle (tackling against elusiveness)
	if res.fumble_hit == slot or (res.lines.has("FUMBLE!") and res.forced_by == slot and ctx.run_fx.has("lb_tackle") and float(ctx.run_fx["lb_tackle"].get("fumble", 0.0)) > 0.0):      # (a big hit after the catch too)
		tally["forced_fumbles"] += 1
	if res.outcome == "sack":
		pass
	elif is_run and (res.outcome == "run" or res.outcome == "fumble_lost"):
		tally["team_run_att"] += 1
		tally["team_run_yds"] += res.yards
	elif ["complete", "incomplete", "interception"].has(res.pass_outcome()):
		tally["team_pass_att"] += 1
		tally["team_pass_yds"] += res.yards if res.pass_outcome() == "complete" else 0



## A missed tackle only counts against a defender when it actually led to yards or a score.
func _led_to_gain(res: PlayResult, after_catch: bool) -> bool:
	if res.touchdown:
		return true
	return res.yac_yards >= 3 if after_catch else res.yards >= 4

func _pct(n: int, d: int) -> String:
	if d == 0:
		return "n/a"
	return "%d/%d  (%d%%)" % [n, d, roundi(100.0 * float(n) / float(d))]


# ---------------------------------------------------------------- grades
## Fixed baselines: missed tackle rate (typical ~12%, best ~5%, estimates), yards per coverage snap
## (typical ~0.9, best ~0.4, estimates) and this game's run-stop win rate.

func run_grade() -> float:
	var reps: int = int(tally["fit_reps"]) + int(tally["tackles"]) + int(tally["missed"])
	if reps == 0:
		return -1.0
	var g: float = 65.0
	var fr: int = int(tally["fit_reps"])
	if fr > 0:
		# a gentler slope with a cap: winning half your fits is good, not elite (the old slope of 100 put 53% at +23 and >80% at the ceiling)
		g += clampf((float(tally["fit_wins"]) / float(fr) - _base("run_stop_win_rate_" + slot, "average", _base("run_stop_win_rate", "average", 0.39))) * 60.0, -25.0, 28.0)
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	if att > 0:
		var avg: float = _base("missed_tackle_rate_" + slot, "average", _base("missed_tackle_rate", "average", 0.2))
		var elite: float = _base("missed_tackle_rate_" + slot, "elite", _base("missed_tackle_rate", "elite", 0.08))
		# capped, and scaled by the number of attempts: with a handful of attempts "no misses" is the usual outcome, not elite play
		g += clampf((avg - float(tally["missed"]) / float(att)) * (25.0 / (avg - elite)), -30.0, 30.0) * float(att) / (float(att) + 10.0)
	g += minf(float(tally["tfl"]) * 1.5, 8.0) + minf(float(tally["stops"]) * 0.5, 5.0)      # plays he actually stopped count
	g = 65.0 + (g - 65.0) * float(reps) / (float(reps) + SAMPLE)
	return clampf(g, 20.0, 99.0)


## The coverage grade as the recap shows it (with the plays on the ball).
func coverage_grade() -> float:
	var b: float = coverage_base()
	return clampf(b + event_points(), 20.0, 99.0) if b >= 0.0 else -1.0


func coverage_base() -> float:
	var n: int = int(tally["cov_snaps"])
	if n == 0:
		return -1.0
	var ypcs: float = float(tally["cov_yards"]) / float(n)
	var avg: float = _base("yards_per_coverage_snap_" + slot, "average", _base("yards_per_coverage_snap", "average", 0.9))
	var elite: float = _base("yards_per_coverage_snap_" + slot, "elite", _base("yards_per_coverage_snap", "elite", 0.4))
	var g: float = coverage_blend(65.0 + clampf((avg - ypcs) * (25.0 / (avg - elite)), -30.0, 30.0), 0.568)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + 10.0)
	return g


## His plays on the ball in grade points: they count in full on the overall grade (not diluted by the run and blitz parts).
func event_points() -> float:
	return float(tally["ints"]) * 5.0 + float(tally["pbu"]) * 2.0 - float(tally["pi"]) * 3.0


func blitz_grade() -> float:
	var n: int = int(tally["blitz_reps"])
	if n == 0:
		return -1.0
	var rate: float = float(tally["blitz_wins"]) / float(n)
	var g: float = 65.0 + (rate - 0.103) * (25.0 / (0.17 - 0.103)) + float(tally["sacks"]) * 2.5
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + 10.0)
	return clampf(g, 20.0, 99.0)


static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func grade() -> float:
	var parts: Array = [
			[run_grade(), 1.3 * float(int(tally["fit_reps"]) + int(tally["tackles"]) + int(tally["missed"]))],
			[coverage_base(), 0.9 * (0.2 * float(tally["cov_snaps"]) + 5.0 * float(tally["targets"]))],   # a coverage snap nobody threw at tells little
			[blitz_grade(), 0.7 * float(tally["blitz_reps"])]]
	var total: float = 0.0
	var wsum: float = 0.0
	for p in parts:
		if float(p[0]) >= 0.0:
			total += float(p[0]) * float(p[1])
			wsum += float(p[1])
	if wsum <= 0.0:
		return -1.0
	return clampf(total / wsum + event_points(), 20.0, 99.0)


func live_stat_lines() -> Array:
	var out: Array = []
	out.append("%s, %.1f for loss, missed %d" % [tackle_line(), float(tally["tfl"]), int(tally["missed"])])
	out.append("Run fits won: %d/%d" % [int(tally["fit_wins"]), int(tally["fit_reps"])])
	out.append("Coverage: %d/%d tgt, %d yds, %d PBU, %d INT" % [int(tally["completions"]), int(tally["targets"]), int(tally["cov_yards"]), int(tally["pbu"]), int(tally["ints"])])
	if int(tally["blitz_reps"]) > 0:
		out.append("QB pressures: %d of %d rushes, %.1f sack%s" % [int(tally["blitz_wins"]), int(tally["blitz_reps"]), float(tally["sacks"]), "" if float(tally["sacks"]) == 1.0 else "s"])
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	var rg: float = run_grade()
	var cg: float = coverage_grade()
	var bg: float = blitz_grade()
	var rows: Array = []
	rows.append(["Run-defense grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Coverage grade", "n/a" if cg < 0.0 else "%d  (%s)" % [roundi(cg), grade_word(cg)]])
	rows.append(["Blitz grade", "n/a" if bg < 0.0 else "%d  (%s)" % [roundi(bg), grade_word(bg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Tackles", "%d  (%d solo, %d assists)" % [int(tally["tackles"]), int(tally["solo"]), int(tally["assists"])]])
	rows.append(["Tackles for loss", "%.1f" % float(tally["tfl"])])
	rows.append(["Forced fumbles / recoveries", "%d / %d" % [int(tally["ff"]), int(tally["fr"])]])
	rows.append(["Missed tackles", "n/a" if att == 0 else "%d of %d attempts  (%.0f%%; NFL: typical ~12%%, best ~5%%)" % [
			int(tally["missed"]), att, 100.0 * float(tally["missed"]) / float(att)]])
	rows.append(["Run-fit wins (gap reps)", _pct(int(tally["fit_wins"]), int(tally["fit_reps"]))])
	rows.append(["Run stops (3 yards or less after your fit)", str(tally["stops"])])
	rows.append(["Coverage snaps / targets", "%d / %d" % [int(tally["cov_snaps"]), int(tally["targets"])]])
	rows.append(["Completions / yards allowed", "%d / %d" % [int(tally["completions"]), int(tally["cov_yards"])]])
	rows.append(["Yards per coverage snap", "n/a" if int(tally["cov_snaps"]) == 0 else "%.2f  (NFL: typical ~0.9, best ~0.4)" % (float(tally["cov_yards"]) / float(tally["cov_snaps"]))])
	rows.append(["Passes defended / interceptions", "%d / %d" % [int(tally["pbu"]), int(tally["ints"])]])
	rows.append(["Incomplete: QB missed / dropped", "%d / %d" % [int(tally["qb_miss"]), int(tally["dropped"])]])
	rows.append(["Pass interference flags", str(tally["pi"])])
	rows.append(["QB pressures / sacks", "%d / %.1f" % [int(tally["blitz_wins"]), float(tally["sacks"])]])
	rows.append(["Pressure rate (blitz reps won)", _pct(int(tally["blitz_wins"]), int(tally["blitz_reps"]))])
	rows.append(["Forced fumbles from big hits", str(tally["forced_fumbles"])])
	rows.append(["Big hits (ball knocked loose)", str(tally["big_hits"])])
	rows.append(["Opponent rushing while on field", "%d-%d (%.1f ypc)" % [int(tally["team_run_att"]), int(tally["team_run_yds"]),
			float(tally["team_run_yds"]) / float(maxi(int(tally["team_run_att"]), 1))]])
	rows.append(["Key reads: best chosen (read right)", "%d of %d  (%d)" % [int(tally["calls_best"]), int(tally["calls_made"]), int(tally["reads_right"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["Run-stuff meter from your play", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["stuff_net"]), float(tally["stuff_peak"]), float(tally["stuff_low"])]])
	rows.append(["Defense momentum from your play", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["momentum_net"]), float(tally["momentum_peak"]), float(tally["momentum_low"])]])
	rows.append(["Average stamina", "%d%%" % roundi(float(tally["energy_sum"]) / float(maxi(snaps, 1)))])
	rows.append(["Lowest stamina", "%d%%" % roundi(float(tally["energy_min"]))])
	return rows


func _choice_summary() -> String:
	var d: Dictionary = tally["choices"]
	var parts: Array = []
	for gid in d:
		var per: Dictionary = d[gid]
		for k in per:
			parts.append("%s %d" % [String(k), int(per[k])])
	return ", ".join(parts) if not parts.is_empty() else "n/a"


# ------------------------------------------------------ decisions & momentum

func read_ids(_ctx: PlayContext) -> Array:
	return ["lb_key"]


## Before the snap: the key read, the technique for a pass given his call, and the run techniques.
func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	out.append(read_group("lb_key", "lb_key", ctx, "better linebackers", ""))
	out.append(plain_group("lb_blitz" if call_job(ctx) == "rush" else "lb_cover", "pass", ctx))
	out.append(plain_group("lb_engage", "run", ctx))
	out.append(plain_group("lb_tackle", "run", ctx))
	return out


func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage" or m.role == "pursuit" or m.role == "yac" or m.role == "screen":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	var g: Dictionary = book.build_group("lb_key", "", book.truth_key("lb_key", ctx))
	var rd: Dictionary = ctx.reads.get("lb_key", {})
	if not rd.is_empty():
		g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; better linebackers read it right more often)[/color]" % [
				String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
	out.append(g)
	if m.role == "block":
		out.append(book.build_group("lb_engage", apply_style(ctx, "lb_engage")))
	elif m.role == "carry":
		out.append(book.build_group("lb_tackle", ""))
	elif _is_cover(m):
		out.append(book.build_group("lb_cover", apply_style(ctx, "lb_cover")))
	elif m.role == "rush" and not _is_drop(ctx, m):
		out.append(book.build_group("lb_blitz", apply_style(ctx, "lb_blitz")))
	return out


func choice_caption(ctx: PlayContext) -> String:
	var k: String = String(ctx.choices.get("lb_key", ""))
	var names: Dictionary = {"attack": "You attack downhill", "scrape": "You scrape and flow", "drop": "You drop with discipline"}
	return String(names.get(k, ""))


func momentum_label() -> String:
	return "Defense momentum from your play"


func flavor_label() -> String:
	return "Run-stuff across the front"


func note_flavor(d: float, level: float) -> void:
	tally["stuff_net"] += d
	tally["stuff_peak"] = maxf(float(tally["stuff_peak"]), level)
	tally["stuff_low"] = minf(float(tally["stuff_low"]), level)


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)


func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.def_team != team or on_bench() or not ctx.slot_active(false, slot):
		return {"delta": 0.0, "note": "", "flavor": 0.0}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var stuff: float = 0.0
	var note: String = ""
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	if m != null and m.rolled:
		var g: String = grade_text(m)
		match g:
			"DOMINANT WIN":
				delta = 0.55
				stuff = 0.4 if is_run else 0.1
			"WIN":
				delta = 0.2
				stuff = 0.2 if is_run else 0.05
			"LOSS":
				delta = -0.15
				stuff = -0.15 if is_run else 0.0
			"BEATEN BADLY":
				delta = -0.5
				stuff = -0.35 if is_run else 0.0
				note = "You get beaten and the offense moves the ball."
	if note.begins_with("You get beaten") and not ((res.outcome == "run" or res.outcome == "complete") and res.yards >= 4):
		note = ""      # beaten on the rep, but the offense did not move the ball
	if is_run and res.outcome == "run" and res.yards < 0 and res.tackler_slot == slot:       # only when HE made the tackle for loss
		delta += 0.5
		stuff += 0.4
		note = "Your tackle for loss fires up the defense!"
	if res.penalty_kind == "pi" and res.penalty_def == slot:
		delta -= 0.8
		note = "Your pass interference flag gives the offense a gift."
	if res.big_hit == slot:
		delta += 0.9
		note = "Your big hit knocks the ball loose!"
	if _window_int(res):
		delta += 1.4
		note = "Your interception swings the game!"
	if res.target_slot != "" and m != null and m.off_slot == res.target_slot and m.role == "route":
		if res.outcome == "interception" and _int_is_his(res):
			delta += 1.4
			note = "Your interception swings the game!"
		elif res.outcome == "incomplete":
			delta += 0.25
		elif res.outcome == "complete" and res.yards >= 15:
			delta -= 0.5
	if res.outcome == "sack" and m != null and res.blame_slot == m.off_slot and m.role == "rush":
		delta += 0.9
		note = "Your sack swings the momentum to the defense!"
	if res.outcome == "fumble_lost":
		delta += 0.8
	if res.rec_fumble and res.forced_by == slot:      # he took the ball off a receiver after the catch
		delta += 0.2 if res.outcome == "fumble_lost" else 0.4
		note = ("Your big hit after the catch knocks the ball loose!" if res.fumble_hit == slot else "You punch the ball out after the catch!") \
				+ (" The defense has it!" if res.outcome == "fumble_lost" else "")
	return {"delta": delta, "note": note, "flavor": stuff}
