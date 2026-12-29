class_name CornerbackRole
extends PlayerRole
## The cornerback: covers a receiver on every pass (man or zone, set by the DC's call) and fights a
## receiver's block on runs. Choices: his technique (press / off-bail / trail in man; squat / sink /
## click-and-close in zone), a read of his receiver's route that picks how he breaks, a risk dial
## (gamble / disciplined / safe) and, on runs, his support technique. Momentum: the defense meter;
## flavored channel: TARGET AVOIDANCE (the QB stops looking his way after wins).

const SLOTS: Array = ["CB_L", "CB_R"]
const SAMPLE: float = 10.0
const TARGET_SAMPLE: float = 5.0     # targets at which the completion % allowed counts half (about one game's targets)


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "defense"
	group_label = "Cornerback"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"cov_snaps": 0, "cov_wins": 0, "targets": 0, "completions": 0, "cov_yards": 0, "tds": 0,
		"ints": 0, "pbu": 0, "pi": 0, "qb_miss": 0, "dropped": 0, "explosive": 0,
		"tackles": 0, "solo": 0, "assists": 0, "tfl": 0.0, "missed": 0, "sacks": 0.0, "ff": 0, "fr": 0,
		"support_reps": 0, "support_wins": 0, "blitz_reps": 0, "blitz_wins": 0,
		"team_pass_att": 0, "team_pass_yds": 0, "team_run_att": 0, "team_run_yds": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"avoid_net": 0.0, "avoid_peak": 0.0, "avoid_low": 0.0,
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("CB", stat, field, fallback)


func _is_cover(m: Matchup) -> bool:
	return m.role == "route" or m.role == "route_rep"


## A burner ("fast") or a technician ("tech") for the coverage techniques; "fast" or "balanced" for the run-support block.
func style_for(gid: String, foe: Player) -> String:
	if gid == "cb_support":
		return "fast" if foe.stat("speed") - foe.stat("strength") >= 8.0 else "balanced"
	if gid == "lb_blitz":
		return ChoiceBook.shared().style_of(foe)
	return _receiver_style(foe)


## Style of the receiver for technique edges: a burner ("fast") or a technician ("tech").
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
			return "Zone coverage: carry %s through your area and break on the ball." % foe
		return "Man coverage on %s: stay in his hip pocket wherever he goes." % foe
	if m.role == "rush":
		return "BLITZ: the call sends you off the edge. Beat %s, who is staying in to pick you up, and get to the quarterback." % foe
	if m.role == "wr_block":
		return "%s is coming to block you on the run: fight him off, set the edge and make the tackle." % foe
	if m.role == "pursuit":
		return "Nobody is on you: flow to the ball."
	return "Win your rep against %s." % foe


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	var g: String = grade_text(m)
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
				return "%s burns you!" % foe
	elif m.role == "rush":
		match g:
			"DOMINANT WIN":
				return "You come free off the edge and hit the quarterback!"
			"WIN":
				return "You get a push on %s." % foe
			"LOSS":
				return "%s picks you up." % foe
			"BEATEN BADLY":
				return "%s stones you at the line." % foe
	elif m.role == "wr_block":
		var gained: bool = _last_outcome == "run" and _last_yards >= 4
		match g:
			"DOMINANT WIN":
				return "You throw %s off and turn the run back inside!" % foe
			"WIN":
				if gained:
					return "You beat %s's block, but the run still goes for %d." % [foe, _last_yards]
				return "You fight off %s." % foe
			"LOSS":
				return "%s gets a hat on you." % foe
			"BEATEN BADLY":
				return "%s walls you off completely." % foe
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
	for rm in ctx.matchups:
		if rm.def_slot != slot or not rm.rolled:
			continue
		var won: bool = you_won(rm)
		if _is_cover(rm):
			tally["cov_snaps"] += 1
			tally["cov_wins"] += 1 if won else 0
			# only the defender the quarterback actually threw against is credited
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
		elif rm.role == "wr_block":
			tally["support_reps"] += 1
			tally["support_wins"] += 1 if won else 0
	if res.broken.has(slot):
		tally["missed"] += res.broken.count(slot)      # the carrier / receiver broke his tackle (tackling against elusiveness)
	if res.penalty_kind == "pi" and res.penalty_def == slot:      # (only the defender flagged: it may be the help safety, not the man on him)
		tally["pi"] += 1
	if _window_int(res):
		tally["ints"] += 1
	apply_defense_credit(ctx, res)   # tackles, assists, sacks, forced fumbles, recoveries (NFL-style)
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
## Fixed baselines: completion % allowed and yards per coverage snap (data/baselines.json: model
## start values; NFL references ~60-65% and ~0.9 are estimates), plus breakups, picks and flags.

func coverage_grade() -> float:
	var n: int = int(tally["cov_snaps"])
	if n == 0:
		return -1.0
	var ypcs: float = float(tally["cov_yards"]) / float(n)
	var avg: float = _base("yards_per_coverage_snap", "average", 1.0)
	var elite: float = _base("yards_per_coverage_snap", "elite", 0.4)
	var g: float = 65.0 + (avg - ypcs) * (25.0 / (avg - elite))
	var t: int = int(tally["targets"])
	if t > 0:
		var cavg: float = _base("completion_pct_allowed", "average", 0.7)
		var celite: float = _base("completion_pct_allowed", "elite", 0.55)
		# a catch rate on a handful of throws is mostly noise (2/2 is 100%): its distance from average counts in proportion
		# to the targets, half at TARGET_SAMPLE throws (about a game's worth), so a quiet game is graded on yards and reps
		var g_cmp: float = (cavg - float(tally["completions"]) / float(t)) * (25.0 / (cavg - celite))
		g = 0.6 * g + 0.4 * (65.0 + g_cmp * float(t) / (float(t) + TARGET_SAMPLE))
	g = coverage_blend(g, 0.506)      # and the route reps he won or lost on every coverage snap
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	# turnovers and flags are events, not a small sample of a rate: they count in full (a pick is a pick after 10 snaps or 60),
	# measured against what an average corner's events are worth over the same coverage snaps (data/baselines.json, model), so
	# an average corner nets zero and a quiet game is not a penalty
	g += float(tally["ints"]) * 5.0 + float(tally["pbu"]) * 2.0 - float(tally["pi"]) * 3.0 - float(tally["tds"]) * 2.0
	g -= float(n) * _base("event_points_per_cov_snap", "average", 0.0)
	return clampf(g, 20.0, 99.0)


func support_grade() -> float:
	var n: int = int(tally["support_reps"])
	if n == 0:
		return -1.0
	var win: float = float(tally["support_wins"]) / float(n)
	var g: float = 65.0 + clampf((win - _base("wr_block_win_rate", "average", 0.5)) * 60.0, -25.0, 25.0) + minf(float(tally["tackles"]) * 1.0, 6.0) - float(tally["missed"]) * 2.0
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func grade() -> float:
	var parts: Array = [[coverage_grade(), 1.2 * float(tally["cov_snaps"])], [support_grade(), 0.15 * float(tally["support_reps"])]]
	var total: float = 0.0
	var wsum: float = 0.0
	for p in parts:
		if float(p[0]) >= 0.0:
			total += float(p[0]) * float(p[1])
			wsum += float(p[1])
	if wsum <= 0.0:
		return -1.0
	return clampf(total / wsum, 20.0, 99.0)


func live_stat_lines() -> Array:
	var out: Array = []
	out.append("Targets %d: %d catches allowed, %d yds%s" % [int(tally["targets"]), int(tally["completions"]), int(tally["cov_yards"]),
			(", %d TD" % int(tally["tds"])) if int(tally["tds"]) > 0 else ""])
	out.append("Passes defended %d, interceptions %d" % [int(tally["pbu"]), int(tally["ints"])])
	if int(tally["pi"]) > 0:
		out.append("Pass interference flags: %d" % int(tally["pi"]))
	# (a defensive back's pass rush is always on his line, at zero too)
	out.append("QB pressures: %d of %d rushes, %.1f sack%s" % [int(tally["blitz_wins"]), int(tally["blitz_reps"]), float(tally["sacks"]), "" if float(tally["sacks"]) == 1.0 else "s"])
	out.append("Run support: %d/%d reps won; %s, %.1f for loss" % [int(tally["support_wins"]), int(tally["support_reps"]), tackle_line(), float(tally["tfl"])])
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var t: int = int(tally["targets"])
	var cg: float = coverage_grade()
	var sg: float = support_grade()
	var rows: Array = []
	rows.append(["Coverage grade", "n/a" if cg < 0.0 else "%d  (%s)" % [roundi(cg), grade_word(cg)]])
	rows.append(["Run-support grade", "n/a" if sg < 0.0 else "%d  (%s)" % [roundi(sg), grade_word(sg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Coverage snaps / targets", "%d / %d" % [int(tally["cov_snaps"]), t]])
	rows.append(["Completions allowed", "%d of %d targets" % [int(tally["completions"]), t]])
	rows.append(["Completion % allowed", "n/a" if t == 0 else "%.0f%%  (NFL: typical ~60-65%%, best ~50%%)" % (100.0 * float(tally["completions"]) / float(t))])
	rows.append(["Yards allowed", "%d  (%d TD)" % [int(tally["cov_yards"]), int(tally["tds"])]])
	rows.append(["Yards per coverage snap", "n/a" if int(tally["cov_snaps"]) == 0 else "%.2f  (NFL: typical ~0.9)" % (float(tally["cov_yards"]) / float(tally["cov_snaps"]))])
	rows.append(["Passes defended / interceptions", "%d / %d" % [int(tally["pbu"]), int(tally["ints"])]])
	rows.append(["Incomplete: QB missed / dropped", "%d / %d" % [int(tally["qb_miss"]), int(tally["dropped"])]])
	rows.append(["Explosive plays allowed", str(tally["explosive"])])
	rows.append(["Pass interference flags", str(tally["pi"])])
	rows.append(["Coverage reps won", _pct(int(tally["cov_wins"]), int(tally["cov_snaps"]))])
	rows.append(["Run-support reps won", _pct(int(tally["support_wins"]), int(tally["support_reps"]))])
	rows.append(["QB pressures / sacks", "%d / %.1f" % [int(tally["blitz_wins"]), float(tally["sacks"])]])
	rows.append(["Pressure rate (blitz reps won)", _pct(int(tally["blitz_wins"]), int(tally["blitz_reps"]))])
	rows.append(["Tackles", "%d  (%d solo, %d assists)" % [int(tally["tackles"]), int(tally["solo"]), int(tally["assists"])]])
	rows.append(["Tackles for loss", "%.1f" % float(tally["tfl"])])
	rows.append(["Missed tackles", str(tally["missed"])])
	rows.append(["Forced fumbles / recoveries", "%d / %d" % [int(tally["ff"]), int(tally["fr"])]])
	rows.append(["Opponent passing while on field", "%d att, %d yds" % [int(tally["team_pass_att"]), int(tally["team_pass_yds"])]])
	rows.append(["Route reads: best break chosen (read right)", "%d of %d  (%d)" % [int(tally["calls_best"]), int(tally["calls_made"]), int(tally["reads_right"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["Target avoidance from your play", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["avoid_net"]), float(tally["avoid_peak"]), float(tally["avoid_low"])]])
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
	return ["route_look"] if call_job(ctx) == "cover" else []


## Before the snap: the technique for a pass given his call (a rush, or a man / zone with the route read) and the run support block.
func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
	if call_job(ctx) == "rush":
		out.append(plain_group("lb_blitz", "pass", ctx))
	else:
		out.append(plain_group("cb_zone" if zone else "cb_man", "pass", ctx))
		out.append(read_group("cb_route", "route_look", ctx, "better awareness", "pass"))
		out.append(plain_group("cb_gamble", "pass", ctx))
	out.append(plain_group("cb_support", "run", ctx))
	return out


func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	if m.role == "rush":
		out.append(book.build_group("lb_blitz", apply_style(ctx, "lb_blitz")))   # the same rush moves a linebacker has
	elif _is_cover(m):
		var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
		out.append(book.build_group("cb_zone" if zone else "cb_man", apply_style(ctx, "cb_zone" if zone else "cb_man")))
		var g: Dictionary = book.build_group("cb_route", "", book.truth_key("route_look", ctx))
		var rd: Dictionary = ctx.reads.get("route_look", {})
		if not rd.is_empty():
			g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; better awareness reads it right more often)[/color]" % [
					String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
		out.append(g)
		out.append(book.build_group("cb_gamble", ""))
	elif m.role == "wr_block":
		out.append(book.build_group("cb_support", apply_style(ctx, "cb_support")))
	return out


func choice_caption(ctx: PlayContext) -> String:
	var tech: String = String(ctx.choices.get("cb_man", ctx.choices.get("cb_zone", "")))
	var names: Dictionary = {"press": "You jam him at the line", "bail": "You bail and run with him", "trail": "You trail from behind",
			"squat": "You squat on the short routes", "sink": "You sink over the top", "click": "You click and close"}
	var rt: String = String(ctx.choices.get("cb_route", ""))
	if rt == "jump":
		return "You jump the short route"
	return String(names.get(tech, ""))


func matchup_label(m: Matchup) -> String:
	return m.label


func momentum_label() -> String:
	return "Defense momentum from your play"


func flavor_label() -> String:
	return "Target avoidance"


func note_flavor(d: float, level: float) -> void:
	tally["avoid_net"] += d
	tally["avoid_peak"] = maxf(float(tally["avoid_peak"]), level)
	tally["avoid_low"] = minf(float(tally["avoid_low"]), level)


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)


## Shutting a receiver down and breaking up passes builds target avoidance and defense momentum;
## being burned, giving up big plays and drawing flags does the opposite.
func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.def_team != team or on_bench() or not ctx.slot_active(false, slot):
		return {"delta": 0.0, "note": "", "flavor": 0.0}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var avoid: float = 0.0
	var note: String = ""
	if m != null and m.rolled:
		match grade_text(m):
			"DOMINANT WIN":
				delta = 0.45
				avoid = 0.4
			"WIN":
				delta = 0.15
				avoid = 0.2
			"LOSS":
				delta = -0.15
				avoid = -0.25
			"BEATEN BADLY":
				delta = -0.45
				avoid = -0.5
				note = "You get burned for the catch."
	if note.begins_with("You get burned") and not (res.outcome == "complete" and m != null and res.target_slot == m.off_slot):
		note = ""      # burned, but the quarterback did not go to him and complete it: nothing to say
	if res.outcome == "sack" and m != null and m.role == "rush" and res.blame_slot == m.off_slot:
		delta += 0.9
		note = "Your sack swings the momentum to the defense!"
	if _window_int(res):
		delta += 1.4
		note = "Your interception swings the game!"
	if m != null and _is_cover(m) and m.role == "route" and res.target_slot == m.off_slot:
		match res.outcome:
			"interception":
				if _int_is_his(res):
					delta += 1.4
					avoid += 0.6
					note = "Your interception swings the game!"
			"incomplete":
				delta += 0.35
				avoid += 0.3
			"complete":
				if res.yards >= 15 or res.explosive:
					delta -= 0.6
					avoid -= 0.4
	if res.penalty_kind == "pi" and res.penalty_def == slot:
		delta -= 0.8
		note = "Your pass interference flag gives the offense a gift."
	if res.rec_fumble and res.forced_by == slot:      # he took the ball off a receiver after the catch
		delta += 1.0 if res.outcome == "fumble_lost" else 0.4
		note = ("Your big hit after the catch knocks the ball loose!" if res.fumble_hit == slot else "You punch the ball out after the catch!") \
				+ (" The defense has it!" if res.outcome == "fumble_lost" else "")
	return {"delta": delta, "note": note, "flavor": avoid}
