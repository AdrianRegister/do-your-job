class_name NickelRole
extends PlayerRole
## The nickel corner (CB3; CB4 in dime): a hybrid of a slot corner, a linebacker and a strong safety. In the nickel and dime packages
## he takes a linebacker's place (data/playbook.json packages: CB3 for LB_R, CB4 for LB_L), so he covers the slot in man or zone,
## fits the run against a tight end's block, tackles in space and blitzes off the slot.
## Graded like a strong safety who blitzes: coverage (per coverage snap), run defense (fits, receiver blocks, tackles and misses) and
## the blitz (pressure rate and sacks), with his plays on the ball counted in full (data/baselines.json "NB", model).
## Choices: a corner's coverage technique, route read and risk dial in coverage; a linebacker's run fit, tackle and blitz moves; the
## corner's support technique against a receiver's block. Momentum: the defense meter; flavored channel: QB HESITATION.

const SLOTS: Array = ["CB3", "CB4"]
const SAMPLE: float = 10.0
const TARGET_SAMPLE: float = 5.0     # targets at which the completion % allowed counts half (about one game's targets)
## Grade weights per rep (a strong safety's 1.2 a coverage snap and 1.0 a run rep, plus the blitz).
const W_COVER: float = 1.2
const W_RUN: float = 1.0
const W_BLITZ: float = 0.9


var _missed_now: bool = false
var _last_yards: int = 0
var _last_outcome: String = ""


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "defense"
	group_label = "Nickel corner"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"cov_snaps": 0, "cov_wins": 0, "targets": 0, "completions": 0, "cov_yards": 0, "tds": 0,
		"ints": 0, "pbu": 0, "pi": 0, "qb_miss": 0, "dropped": 0, "explosive": 0,
		"blitz_reps": 0, "blitz_wins": 0, "sacks": 0.0, "hurries": 0,
		"fit_reps": 0, "fit_wins": 0, "support_reps": 0, "support_wins": 0, "stops": 0,
		"tackles": 0, "solo": 0, "assists": 0, "tfl": 0.0, "missed": 0, "ff": 0, "fr": 0, "forced_fumbles": 0, "big_hits": 0,
		"team_pass_att": 0, "team_pass_yds": 0, "team_run_att": 0, "team_run_yds": 0, "team_explosive": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"hes_net": 0.0, "hes_peak": 0.0, "hes_low": 0.0,
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


## His baselines (data/baselines.json "NB"); a missing one falls back to the corners' value.
func _base(stat: String, field: String, fallback: float) -> float:
	var b: Baselines = Baselines.shared()
	return b.value("NB", stat, field, b.value("CB", stat, field, fallback))


func _is_cover(m: Matchup) -> bool:
	return m.role == "route" or m.role == "route_rep"


## A "rush" rep where the call has him dropping into a zone (the linebacker's built-in drop rep he inherits in the nickel): for him it
## is a coverage drop, not a blitz.
func _is_drop(ctx: PlayContext, m: Matchup) -> bool:
	if m.role != "rush":
		return false
	var pr: Dictionary = ctx.def_call.get("pass_pairs", {}).get(ctx.base_o(m.off_slot), {})
	return float(pr.get("mod", 0.0)) < 0.0 and not ctx.def_call.get("extra_pairs", {}).has(ctx.base_d(slot))


## His main rep skips the nominal zone-drop rush rep (as a linebacker's does).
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


func style_for(gid: String, foe: Player) -> String:
	if gid == "cb_support":
		return "fast" if foe.stat("speed") - foe.stat("strength") >= 8.0 else "balanced"
	if gid == "lb_blitz" or gid == "lb_engage":
		return ChoiceBook.shared().style_of(foe)
	return _receiver_style(foe)


func _receiver_style(r: Player) -> String:
	var route: float = (r.stat("route_man") + r.stat("route_zone")) / 2.0
	var gap: float = r.stat("speed") - route
	if gap >= 6.0:
		return "fast"
	if gap <= -6.0:
		return "tech"
	return "balanced"


func assignment_text(ctx: PlayContext) -> String:
	var m: Matchup = primary_matchup(ctx)
	if m == null:
		return ""
	var foe: String = their_player(m).full_name
	if _is_cover(m):
		var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
		if zone:
			return "Zone coverage from the slot: carry %s through your area and break on the ball." % foe
		return "Man coverage on %s in the slot: stay in his hip pocket wherever he goes." % foe
	if m.role == "rush":
		if _is_drop(ctx, m):
			return "Drop into your zone and read the quarterback; %s will try to wall you off." % foe
		return "NICKEL BLITZ: come off the slot. Beat %s, who is staying in to pick you up, and get to the quarterback." % foe
	if m.role == "block":
		return "%s is coming to block you: take him on, keep your gap and find the ball carrier." % foe
	if m.role == "wr_block":
		return "%s is coming to block you on the run: fight him off, set the edge and make the tackle." % foe
	if m.role == "carry":
		return "Read the blocks, come downhill and tackle %s." % foe
	if m.role == "pursuit":
		return "Nobody is on you: flow to the ball."
	return "Win your rep against %s." % foe


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	var g: String = grade_text(m)
	var gained: bool = _last_outcome == "run" and _last_yards >= 4
	if _is_cover(m):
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
				return "%s burns you in the slot!" % foe
	elif m.role == "rush":
		match g:
			"DOMINANT WIN":
				return "You come free off the slot and hit the quarterback!"
			"WIN":
				return "You get a push on %s." % foe
			"LOSS":
				return "%s picks you up." % foe
			"BEATEN BADLY":
				return "%s stones you." % foe
	elif m.role == "block" or m.role == "wr_block":
		match g:
			"DOMINANT WIN":
				if gained:
					return "You shed %s, but the run still finds %d yards elsewhere." % [foe, _last_yards]
				return "You shed %s and blow up the play!" % foe
			"WIN":
				if gained:
					return "You beat %s's block, but the run still goes for %d." % [foe, _last_yards]
				return "You fight off %s and keep your gap." % foe
			"LOSS":
				return "%s gets a hat on you." % foe
			"BEATEN BADLY":
				return "%s walls you off!" % foe
	elif m.role == "carry":
		match g:
			"DOMINANT WIN":
				return carry_win_text(foe, true)
			"WIN":
				return carry_win_text(foe, false)
			"LOSS":
				return "%s slips past you." % foe
			"BEATEN BADLY":
				return "%s makes you miss!" % foe
	elif m.role == "pursuit":
		if _missed_now:
			return "You get there, but %s makes you miss." % foe
		return "You %s." % ("flow to the ball" if you_won(m) else "are a step late")
	return ""


# ---------------------------------------------------------------- record

func record(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage" or ctx.def_team != team:
		return
	note_cover_result(res)
	_last_yards = res.yards
	_last_outcome = res.outcome
	if on_bench() or not is_on_field(ctx):      # (his spot is only on the field in the nickel and dime packages)
		tally["bench_snaps"] += 1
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
			if rid != "" and ctx.reads.has(rid):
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
	_missed_now = false
	for rm in ctx.matchups:
		if rm.def_slot != slot or not rm.rolled:
			continue
		var won: bool = you_won(rm)
		if rm.role == "rush" and _is_drop(ctx, rm):
			continue   # nominal zone-drop rep: not counted
		if _is_cover(rm):
			tally["cov_snaps"] += 1
			tally["cov_wins"] += 1 if won else 0
			if res.target_slot == rm.off_slot and rm.role == "route":
				tally["targets"] += 1
				match res.pass_outcome():      # (a catch fumbled away is still a completion allowed)
					"complete":
						tally["completions"] += 1
						tally["cov_yards"] += res.yards
						if res.touchdown:
							tally["tds"] += 1
						if res.explosive:
							tally["explosive"] += 1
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
			if won and res.outcome != "sack":
				tally["hurries"] += 1
		elif rm.role == "block":
			tally["fit_reps"] += 1
			tally["fit_wins"] += 1 if won else 0
			if won and res.yards <= 3 and res.outcome == "run":
				tally["stops"] += 1
		elif rm.role == "wr_block":
			tally["support_reps"] += 1
			tally["support_wins"] += 1 if won else 0
			if won and res.yards <= 3 and res.outcome == "run":
				tally["stops"] += 1
	if res.broken.has(slot):
		tally["missed"] += res.broken.count(slot)      # the carrier / receiver broke his tackle
		_missed_now = true
	if res.penalty_kind == "pi" and res.penalty_def == slot:
		tally["pi"] += 1
	if _window_int(res):
		tally["ints"] += 1
	if res.big_hit == slot:
		tally["big_hits"] += 1
		if not _hit_by_route_owner(res):
			tally["pbu"] += 1
	apply_defense_credit(ctx, res)   # tackles, assists, sacks, forced fumbles, recoveries (NFL-style)
	if res.fumble_hit == slot or (res.lines.has("FUMBLE!") and res.forced_by == slot and ctx.run_fx.has("lb_tackle") and float(ctx.run_fx["lb_tackle"].get("fumble", 0.0)) > 0.0):
		tally["forced_fumbles"] += 1
	if res.explosive:
		tally["team_explosive"] += 1
	if ["complete", "incomplete", "interception"].has(res.pass_outcome()):
		tally["team_pass_att"] += 1
		tally["team_pass_yds"] += res.yards if res.pass_outcome() == "complete" else 0
	elif is_run and (res.outcome == "run" or res.outcome == "fumble_lost"):
		tally["team_run_att"] += 1
		tally["team_run_yds"] += res.yards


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
## Model baselines (data/baselines.json "NB", measured with tools/baseline_measure.gd on CB3 / CB4): yards per coverage snap,
## completion % allowed, the coverage rep win rate, run reps won, missed tackle rate and the blitz pressure rate.

## The coverage grade without the plays on the ball (they are added in full on the overall grade, as a safety's are).
func coverage_base() -> float:
	var n: int = int(tally["cov_snaps"])
	if n == 0:
		return -1.0
	var ypcs: float = float(tally["cov_yards"]) / float(n)
	var avg: float = _base("yards_per_coverage_snap", "average", 1.0)
	var elite: float = _base("yards_per_coverage_snap", "elite", 0.45)
	var g: float = 65.0 + clampf((avg - ypcs) * (25.0 / (avg - elite)), -30.0, 30.0)
	var t: int = int(tally["targets"])
	if t > 0:
		var cavg: float = _base("completion_pct_allowed", "average", 0.66)
		var celite: float = _base("completion_pct_allowed", "elite", 0.52)
		var g_cmp: float = (cavg - float(tally["completions"]) / float(t)) * (25.0 / (cavg - celite))
		g = 0.6 * g + 0.4 * (65.0 + g_cmp * float(t) / (float(t) + TARGET_SAMPLE))
	g = coverage_blend(g, _base("cov_win_rate", "average", 0.5))
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return g


## The coverage grade as the recap shows it (with the plays on the ball).
func coverage_grade() -> float:
	var b: float = coverage_base()
	return clampf(b + event_points(), 20.0, 99.0) if b >= 0.0 else -1.0


## His plays on the ball in grade points, against what an average nickel's are worth over the same coverage snaps (an average one nets zero).
func event_points() -> float:
	return float(tally["ints"]) * 5.0 + float(tally["pbu"]) * 2.0 - float(tally["pi"]) * 3.0 - float(tally["tds"]) * 2.0 \
			- float(tally["cov_snaps"]) * _base("event_points_per_cov_snap", "average", 0.0)


func _run_n() -> int:
	return int(tally["fit_reps"]) + int(tally["support_reps"]) + int(tally["tackles"]) + int(tally["missed"])


## Run defense: the block reps he won (a tight end's or a receiver's), the tackles he made and missed, and the plays he stopped.
func run_grade() -> float:
	var n: int = _run_n()
	if n == 0:
		return -1.0
	var g: float = 65.0
	var rr: int = int(tally["fit_reps"]) + int(tally["support_reps"])
	if rr > 0:
		var win: float = float(int(tally["fit_wins"]) + int(tally["support_wins"])) / float(rr)
		g += clampf((win - _base("run_stop_win_rate", "average", 0.45)) * 60.0, -25.0, 28.0)
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	if att > 0:
		var avg: float = _base("missed_tackle_rate", "average", 0.15)
		var elite: float = _base("missed_tackle_rate", "elite", 0.06)
		# capped, and scaled by the attempts: with a handful of attempts "no misses" is the usual outcome, not elite play
		g += clampf((avg - float(tally["missed"]) / float(att)) * (25.0 / (avg - elite)), -30.0, 30.0) * float(att) / (float(att) + 10.0)
	g += minf(float(tally["tfl"]) * 1.5, 8.0) + minf(float(tally["stops"]) * 0.5, 5.0)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


## The blitz: how often he got home (a pressure: the blocker or the quarterback lost the rep) against an average nickel, and his sacks.
func blitz_grade() -> float:
	var n: int = int(tally["blitz_reps"])
	if n == 0:
		return -1.0
	var rate: float = float(tally["blitz_wins"]) / float(n)
	var avg: float = _base("blitz_pressure_rate", "average", 0.35)
	var elite: float = _base("blitz_pressure_rate", "elite", 0.5)
	var g: float = 65.0 + clampf((rate - avg) * (25.0 / (elite - avg)), -30.0, 30.0) + float(tally["sacks"]) * 2.5
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + 6.0)
	return clampf(g, 20.0, 99.0)


static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func grade() -> float:
	var parts: Array = [[coverage_base(), W_COVER * float(tally["cov_snaps"])], [run_grade(), W_RUN * float(_run_n())],
			[blitz_grade(), W_BLITZ * float(tally["blitz_reps"])]]
	var total: float = 0.0
	var wsum: float = 0.0
	for p in parts:
		if float(p[0]) >= 0.0:
			total += float(p[0]) * float(p[1])
			wsum += float(p[1])
	if wsum <= 0.0:
		return -1.0
	return clampf(total / wsum + event_points(), 20.0, 99.0)


## {coverage, run, blitz}: each part's grade (-1 = none) and its share of the overall grade's weight (for the hub and the recap).
func part_grades() -> Dictionary:
	var w: Dictionary = {"coverage": W_COVER * float(tally["cov_snaps"]), "run": W_RUN * float(_run_n()), "blitz": W_BLITZ * float(tally["blitz_reps"])}
	var tot: float = maxf(float(w["coverage"]) + float(w["run"]) + float(w["blitz"]), 0.001)
	return {"coverage": [coverage_grade(), float(w["coverage"]) / tot], "run": [run_grade(), float(w["run"]) / tot], "blitz": [blitz_grade(), float(w["blitz"]) / tot]}


func live_stat_lines() -> Array:
	var out: Array = []
	out.append("Coverage: %d/%d tgt, %d yds, %d PBU, %d INT" % [int(tally["completions"]), int(tally["targets"]), int(tally["cov_yards"]), int(tally["pbu"]), int(tally["ints"])])
	out.append("%s, %.1f for loss, missed %d" % [tackle_line(), float(tally["tfl"]), int(tally["missed"])])
	out.append("Run reps won: %d/%d" % [int(tally["fit_wins"]) + int(tally["support_wins"]), int(tally["fit_reps"]) + int(tally["support_reps"])])
	# (a defensive back's pass rush is always on his line, at zero too)
	out.append("Blitz: %d pressures on %d rushes, %.1f sack%s" % [int(tally["blitz_wins"]), int(tally["blitz_reps"]), float(tally["sacks"]), "" if float(tally["sacks"]) == 1.0 else "s"])
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var t: int = int(tally["targets"])
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	var cg: float = coverage_grade()
	var rg: float = run_grade()
	var bg: float = blitz_grade()
	var rows: Array = []
	rows.append(["Coverage grade", "n/a" if cg < 0.0 else "%d  (%s)" % [roundi(cg), grade_word(cg)]])
	rows.append(["Run-defense grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Blitz grade", "n/a" if bg < 0.0 else "%d  (%s)" % [roundi(bg), grade_word(bg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (base defense or rest)", str(tally["bench_snaps"])])
	rows.append(["Coverage snaps / targets", "%d / %d" % [int(tally["cov_snaps"]), t]])
	rows.append(["Completions / yards allowed", "%d / %d  (%d TD)" % [int(tally["completions"]), int(tally["cov_yards"]), int(tally["tds"])]])
	rows.append(["Completion % allowed", "n/a" if t == 0 else "%.0f%%" % (100.0 * float(tally["completions"]) / float(t))])
	rows.append(["Yards per coverage snap", "n/a" if int(tally["cov_snaps"]) == 0 else "%.2f" % (float(tally["cov_yards"]) / float(tally["cov_snaps"]))])
	rows.append(["Passes defended / interceptions", "%d / %d" % [int(tally["pbu"]), int(tally["ints"])]])
	rows.append(["Incomplete: QB missed / dropped", "%d / %d" % [int(tally["qb_miss"]), int(tally["dropped"])]])
	rows.append(["Pass interference flags", str(tally["pi"])])
	rows.append(["Coverage reps won", _pct(int(tally["cov_wins"]), int(tally["cov_snaps"]))])
	rows.append(["Blitzes / pressures / sacks", "%d / %d / %.1f" % [int(tally["blitz_reps"]), int(tally["blitz_wins"]), float(tally["sacks"])]])
	rows.append(["Pressure rate (blitz reps won)", _pct(int(tally["blitz_wins"]), int(tally["blitz_reps"]))])
	rows.append(["Run-fit reps won (blockers in the box)", _pct(int(tally["fit_wins"]), int(tally["fit_reps"]))])
	rows.append(["Run-support reps won (receiver blocks)", _pct(int(tally["support_wins"]), int(tally["support_reps"]))])
	rows.append(["Run stops (3 yards or less after your rep)", str(tally["stops"])])
	rows.append(["Tackles", "%d  (%d solo, %d assists)" % [int(tally["tackles"]), int(tally["solo"]), int(tally["assists"])]])
	rows.append(["Tackles for loss", "%.1f" % float(tally["tfl"])])
	rows.append(["Missed tackles", "n/a" if att == 0 else "%d of %d  (%.0f%%)" % [int(tally["missed"]), att, 100.0 * float(tally["missed"]) / float(att)]])
	rows.append(["Forced fumbles / recoveries", "%d / %d" % [int(tally["ff"]), int(tally["fr"])]])
	rows.append(["Big hits (ball knocked loose)", str(tally["big_hits"])])
	rows.append(["Opponent passing while on field", "%d att, %d yds" % [int(tally["team_pass_att"]), int(tally["team_pass_yds"])]])
	rows.append(["Opponent rushing while on field", "%d-%d (%.1f ypc)" % [int(tally["team_run_att"]), int(tally["team_run_yds"]),
			float(tally["team_run_yds"]) / float(maxi(int(tally["team_run_att"]), 1))]])
	rows.append(["Reads: best chosen (read right)", "%d of %d  (%d)" % [int(tally["calls_best"]), int(tally["calls_made"]), int(tally["reads_right"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["QB hesitation from your play", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["hes_net"]), float(tally["hes_peak"]), float(tally["hes_low"])]])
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

func read_ids(ctx: PlayContext) -> Array:
	match call_job(ctx):
		"cover":
			return ["route_look"]
		"rush":
			return []
	return ["lb_key"]


## Before the snap he does not know run from pass: the technique for his call on a pass (the blitz move, or the coverage technique
## with the route read and the risk dial; in a drop, the linebacker's key read and coverage), then the run fit and the tackle.
func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
	match call_job(ctx):
		"rush":
			out.append(plain_group("lb_blitz", "pass", ctx))
		"cover":
			out.append(plain_group("cb_zone" if zone else "cb_man", "pass", ctx))
			out.append(read_group("cb_route", "route_look", ctx, "better awareness", "pass"))
			out.append(plain_group("cb_gamble", "pass", ctx))
		_:
			out.append(read_group("lb_key", "lb_key", ctx, "better linebackers", ""))
			out.append(plain_group("lb_cover", "pass", ctx))
	out.append(plain_group("lb_engage", "run", ctx))
	out.append(plain_group("lb_tackle", "run", ctx))
	return out


func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage" or m.role == "pursuit" or m.role == "yac" or m.role == "screen":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	if m.role == "rush":
		if not _is_drop(ctx, m):
			out.append(book.build_group("lb_blitz", apply_style(ctx, "lb_blitz")))
		else:
			out.append(book.build_group("lb_cover", apply_style(ctx, "lb_cover")))
	elif _is_cover(m):
		if call_job(ctx) == "cover":
			var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
			out.append(book.build_group("cb_zone" if zone else "cb_man", apply_style(ctx, "cb_zone" if zone else "cb_man")))
			var g: Dictionary = book.build_group("cb_route", "", book.truth_key("route_look", ctx))
			var rd: Dictionary = ctx.reads.get("route_look", {})
			if not rd.is_empty():
				g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; better awareness reads it right more often)[/color]" % [
						String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
			out.append(g)
			out.append(book.build_group("cb_gamble", ""))
		else:
			out.append(book.build_group("lb_cover", apply_style(ctx, "lb_cover")))
	elif m.role == "block":
		out.append(book.build_group("lb_engage", apply_style(ctx, "lb_engage")))
	elif m.role == "wr_block":
		out.append(book.build_group("cb_support", apply_style(ctx, "cb_support")))
	elif m.role == "carry":
		out.append(book.build_group("lb_tackle", ""))
	return out


func choice_caption(ctx: PlayContext) -> String:
	var tech: String = String(ctx.choices.get("cb_man", ctx.choices.get("cb_zone", "")))
	var names: Dictionary = {"press": "You jam him in the slot", "bail": "You bail and run with him", "trail": "You trail from behind",
			"squat": "You squat on the short routes", "sink": "You sink over the top", "click": "You click and close"}
	if String(ctx.choices.get("cb_route", "")) == "jump":
		return "You jump the short route"
	if tech != "":
		return String(names.get(tech, ""))
	var k: String = String(ctx.choices.get("lb_key", ""))
	var keys: Dictionary = {"attack": "You attack downhill", "scrape": "You scrape and flow", "drop": "You drop with discipline"}
	return String(keys.get(k, ""))


func matchup_label(m: Matchup) -> String:
	return m.label


func momentum_label() -> String:
	return "Defense momentum from your play"


func flavor_label() -> String:
	return "QB hesitation"


func note_flavor(d: float, level: float) -> void:
	tally["hes_net"] += d
	tally["hes_peak"] = maxf(float(tally["hes_peak"]), level)
	tally["hes_low"] = minf(float(tally["hes_low"]), level)


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)


## Coverage wins, breakups, blitz pressure and run stops build defense momentum and the quarterback's hesitation; being burned,
## giving up big plays and drawing flags does the opposite.
func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.def_team != team or not is_on_field(ctx):
		return {"delta": 0.0, "note": "", "flavor": 0.0}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var hes: float = 0.0
	var note: String = ""
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	if m != null and m.rolled:
		match grade_text(m):
			"DOMINANT WIN":
				delta = 0.5
				hes = 0.35 if not is_run else 0.0
			"WIN":
				delta = 0.18
				hes = 0.15 if not is_run else 0.0
			"LOSS":
				delta = -0.15
				hes = -0.2 if not is_run else 0.0
			"BEATEN BADLY":
				delta = -0.45
				hes = -0.4 if not is_run else 0.0
				note = "You get beaten and the offense takes advantage."
	if note.begins_with("You get beaten") and not (res.touchdown or res.yards >= 8 or (res.outcome == "complete" and m != null and res.target_slot == m.off_slot)):
		note = ""      # beaten on the rep, but the offense gained nothing from it
	if res.outcome == "sack" and m != null and m.role == "rush" and res.blame_slot == m.off_slot:
		delta += 0.9
		hes += 0.4
		note = "Your nickel blitz gets home: the sack swings the momentum!"
	if is_run and res.outcome == "run" and res.yards < 0 and res.tackler_slot == slot:
		delta += 0.5
		note = "Your tackle for loss fires up the defense!"
	if res.penalty_kind == "pi" and res.penalty_def == slot:
		delta -= 0.8
		hes -= 0.3
		note = "Your pass interference flag gives the offense a gift."
	if res.big_hit == slot:
		delta += 0.9
		hes += 0.5
		note = "Your big hit knocks the ball loose!"
	if _window_int(res):
		delta += 1.4
		hes += 0.7
		note = "Your interception swings the game!"
	elif m != null and _is_cover(m) and m.role == "route" and res.target_slot == m.off_slot:
		match res.outcome:
			"interception":
				if _int_is_his(res):
					delta += 1.4
					hes += 0.7
					note = "Your interception swings the game!"
			"incomplete":
				delta += 0.3
				hes += 0.3
			"complete":
				if res.yards >= 15 or res.explosive:
					delta -= 0.6
					hes -= 0.4
	if res.rec_fumble and res.forced_by == slot:      # he took the ball off a receiver after the catch
		delta += 1.0 if res.outcome == "fumble_lost" else 0.4
		note = ("Your big hit after the catch knocks the ball loose!" if res.fumble_hit == slot else "You punch the ball out after the catch!") \
				+ (" The defense has it!" if res.outcome == "fumble_lost" else "")
	return {"delta": delta, "note": note, "flavor": hes}
