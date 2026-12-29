class_name SafetyRole
extends PlayerRole
## The safety: deep help over the top on passes (the free safety), man or zone coverage when the call
## assigns him a receiver (the strong safety), and the last line of defense against the run.
## Choices: a read of the play that picks how he triggers, his help role, run support, the tackle
## style, and the same technique / route read / risk dial a corner gets when he is in coverage.
## Momentum: the defense meter; flavored channel: QB HESITATION (fewer deep completions, more picks).

const SLOTS: Array = ["S_F", "S_S"]
const SAMPLE: float = 10.0


var _missed_now: bool = false   # he lost a tackle contest on the last snap (the result text should say so)


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "defense"
	group_label = "Safety"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"cov_snaps": 0, "cov_wins": 0, "targets": 0, "completions": 0, "cov_yards": 0, "tds": 0,
		"ints": 0, "pbu": 0, "pi": 0, "qb_miss": 0, "dropped": 0, "explosive": 0,
		"blitz_reps": 0, "blitz_wins": 0, "help_reps": 0, "help_wins": 0, "help_targets": 0, "help_big_stopped": 0,
		"run_reps": 0, "run_wins": 0, "tackles": 0, "solo": 0, "assists": 0, "tfl": 0.0, "missed": 0, "forced_fumbles": 0, "big_hits": 0, "sacks": 0.0, "ff": 0, "fr": 0,
		"team_pass_att": 0, "team_pass_yds": 0, "team_run_att": 0, "team_run_yds": 0, "team_explosive": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"hes_net": 0.0, "hes_peak": 0.0, "hes_low": 0.0,
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("S", stat, field, fallback)


func _is_cover(m: Matchup) -> bool:
	return m.role == "route" or m.role == "route_rep"


func style_for(gid: String, foe: Player) -> String:
	if gid == "lb_blitz":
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
	if m.role == "rush":
		return "BLITZ: the call sends you at the quarterback. Beat %s, who is staying in to pick you up, before the throw." % foe
	if m.role == "help":
		return "Deep help: stay over the top of %s so he cannot get behind the defense, and break on the ball when the quarterback commits." % foe
	if _is_cover(m):
		var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
		if zone:
			return "Zone coverage: carry %s through your area and break on the ball." % foe
		return "Man coverage on %s: stay in his hip pocket wherever he goes." % foe
	if m.role == "block":
		return "%s is coming to block you on the run: shed him, fill the alley and be the last line of defense." % foe
	if m.role == "carry":
		return "You are the last line of defense: read the blocks, fill and tackle %s." % foe
	if m.role == "pursuit":
		return "Fill the alley: read the run, keep leverage and be the last line of defense."
	return "Win your rep against %s." % foe


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	var g: String = grade_text(m)
	if m.role == "help":
		match g:
			"DOMINANT WIN", "WIN":
				# winning the help rep means nothing got BEHIND you; the ball can still be caught in front of you
				if cv_outcome == "complete" and cv_target != "" and cv_target == their_slot(m):
					if cv_td:
						return "You stay on top of %s, so nothing gets behind you, but he catches it in front of you and takes it all the way." % foe
					if cv_yards >= 15:
						return "You stay on top of %s, so nothing gets behind you, but he catches it in front of you and takes it %s." % [foe, _yards_text(cv_yards)]
					return "You stay on top of %s and the catch is held to %s." % [foe, _yards_text(cv_yards)]
				return "You stay on top of %s: nothing gets behind you." % foe
			"LOSS":
				return "%s works the gap: you are late over the top." % foe
			"BEATEN BADLY":
				return "%s gets behind you!" % foe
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
				return "%s burns you!" % foe
	elif m.role == "rush":
		match g:
			"DOMINANT WIN":
				return "You come free and hit the quarterback!"
			"WIN":
				return "You get a push on %s." % foe
			"LOSS":
				return "%s picks you up." % foe
			"BEATEN BADLY":
				return "%s stones you at the line." % foe
	elif m.role == "block":
		match g:
			"DOMINANT WIN", "WIN":
				return "You get off %s's block and fill." % foe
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
			return "You fill the alley, but %s makes you miss." % foe
		return "You %s." % ("fill the alley" if you_won(m) else "are late to the ball")
	return ""


# ---------------------------------------------------------------- record

func record(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage" or ctx.def_team != team:
		return
	note_cover_result(res)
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
	_missed_now = false
	for rm in ctx.matchups:
		if rm.def_slot != slot or not rm.rolled:
			continue
		var won: bool = you_won(rm)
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
		elif rm.role == "help":
			tally["help_reps"] += 1
			tally["help_wins"] += 1 if won else 0
			if res.target_slot == rm.off_slot:
				if res.outcome == "incomplete" and res.defended_by == slot and res.big_hit != slot:
					tally["pbu"] += 1      # he closed over the top and broke it up
				tally["help_targets"] += 1
				if won and not res.explosive:
					tally["help_big_stopped"] += 1
		elif rm.role == "block" or rm.role == "pursuit":
			tally["run_reps"] += 1
			tally["run_wins"] += 1 if won else 0
	if res.broken.has(slot):
		tally["missed"] += res.broken.count(slot)      # the carrier / receiver broke his tackle (tackling against elusiveness)
		_missed_now = true
	if res.penalty_kind == "pi" and res.penalty_def == slot:      # (the man on the receiver, or the help safety who crashed into him)
		tally["pi"] += 1
	if _window_int(res):
		tally["ints"] += 1
	if res.big_hit == slot:
		tally["big_hits"] += 1
		if not _hit_by_route_owner(res):
			tally["pbu"] += 1
	apply_defense_credit(ctx, res)   # tackles, assists, sacks, forced fumbles, recoveries (NFL-style)
	if res.fumble_hit == slot or (res.lines.has("FUMBLE!") and res.forced_by == slot and ctx.run_fx.has("s_tackle") and float(ctx.run_fx["s_tackle"].get("fumble", 0.0)) > 0.0):      # (a big hit after the catch too)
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

## The coverage grade as the recap shows it (with the plays on the ball).
func coverage_grade() -> float:
	var b: float = coverage_base()
	return clampf(b + event_points(), 20.0, 99.0) if b >= 0.0 else -1.0


func coverage_base() -> float:
	var n: int = int(tally["cov_snaps"])
	if n == 0:
		return -1.0
	var ypcs: float = float(tally["cov_yards"]) / float(n)
	var avg: float = _base("yards_per_coverage_snap", "average", 1.6)
	var elite: float = _base("yards_per_coverage_snap", "elite", 0.7)
	var g: float = coverage_blend(65.0 + (avg - ypcs) * (25.0 / (avg - elite)), 0.478)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return g


## What his plays on the ball are worth, in grade points: they count in full on the overall grade (a safety has few coverage snaps, so a
## bonus inside the coverage part would be diluted to almost nothing).
## Measured against what an average safety's events are worth over the same coverage snaps (data/baselines.json, model): an average
## safety nets zero.
func event_points() -> float:
	return float(tally["ints"]) * 5.0 + float(tally["pbu"]) * 2.0 - float(tally["pi"]) * 3.0 - float(tally["tds"]) * 2.0 \
			- float(tally["cov_snaps"]) * _base("event_points_per_cov_snap", "average", 0.0)


func help_grade() -> float:
	var n: int = int(tally["help_reps"])
	if n == 0:
		return -1.0
	var win: float = float(tally["help_wins"]) / float(n)
	var g: float = 65.0 + (win - _base("help_win_rate", "average", 0.5)) * 110.0 - float(tally["team_explosive"]) * 0.5
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


func run_grade() -> float:
	var n: int = int(tally["run_reps"]) + int(tally["tackles"]) + int(tally["missed"])
	if n == 0:
		return -1.0
	var g: float = 65.0
	var rr: int = int(tally["run_reps"])
	if rr > 0:
		g += (float(tally["run_wins"]) / float(rr) - _base("run_stop_win_rate", "average", 0.45)) * 100.0
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	if att > 0:
		var avg: float = _base("missed_tackle_rate_" + slot, "average", _base("missed_tackle_rate", "average", 0.2))
		var elite: float = _base("missed_tackle_rate_" + slot, "elite", _base("missed_tackle_rate", "elite", 0.08))
		# capped, and scaled by the number of attempts: with a handful of attempts "no misses" is the usual outcome, not elite play
		g += clampf((avg - float(tally["missed"]) / float(att)) * (25.0 / (avg - elite)), -30.0, 30.0) * float(att) / (float(att) + 10.0)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func grade() -> float:
	var parts: Array = [[coverage_base(), 1.2 * float(tally["cov_snaps"])], [help_grade(), 0.9 * float(tally["help_reps"])],
			[run_grade(), 1.0 * float(int(tally["run_reps"]) + int(tally["tackles"]) + int(tally["missed"]))]]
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
	out.append("Deep help: won %d of %d" % [int(tally["help_wins"]), int(tally["help_reps"])])
	out.append("Coverage: %d/%d tgt, %d yds, %d PBU, %d INT" % [int(tally["completions"]), int(tally["targets"]), int(tally["cov_yards"]), int(tally["pbu"]), int(tally["ints"])])
	# (a defensive back's pass rush is always on his line, at zero too)
	out.append("QB pressures: %d of %d rushes, %.1f sack%s" % [int(tally["blitz_wins"]), int(tally["blitz_reps"]), float(tally["sacks"]), "" if float(tally["sacks"]) == 1.0 else "s"])
	out.append("Explosive passes allowed (team): %d" % int(tally["team_explosive"]))
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	var cg: float = coverage_grade()
	var hg: float = help_grade()
	var rg: float = run_grade()
	var rows: Array = []
	rows.append(["Coverage grade", "n/a" if cg < 0.0 else "%d  (%s)" % [roundi(cg), grade_word(cg)]])
	rows.append(["Deep-help grade", "n/a" if hg < 0.0 else "%d  (%s)" % [roundi(hg), grade_word(hg)]])
	rows.append(["Run-defense grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Deep-help reps won", _pct(int(tally["help_wins"]), int(tally["help_reps"]))])
	rows.append(["Coverage snaps / targets", "%d / %d" % [int(tally["cov_snaps"]), int(tally["targets"])]])
	rows.append(["Completions / yards allowed", "%d / %d" % [int(tally["completions"]), int(tally["cov_yards"])]])
	rows.append(["Passes defended / interceptions", "%d / %d" % [int(tally["pbu"]), int(tally["ints"])]])
	rows.append(["Incomplete: QB missed / dropped", "%d / %d" % [int(tally["qb_miss"]), int(tally["dropped"])]])
	rows.append(["Pass interference flags", str(tally["pi"])])
	rows.append(["Explosive plays allowed in coverage", str(tally["explosive"])])
	rows.append(["Explosive plays by the offense while on field", str(tally["team_explosive"])])
	rows.append(["Run-support reps won", _pct(int(tally["run_wins"]), int(tally["run_reps"]))])
	rows.append(["QB pressures / sacks", "%d / %.1f" % [int(tally["blitz_wins"]), float(tally["sacks"])]])
	rows.append(["Pressure rate (blitz reps won)", _pct(int(tally["blitz_wins"]), int(tally["blitz_reps"]))])
	rows.append(["Tackles", "%d  (%d solo, %d assists)" % [int(tally["tackles"]), int(tally["solo"]), int(tally["assists"])]])
	rows.append(["Tackles for loss", "%.1f" % float(tally["tfl"])])
	rows.append(["Forced fumbles / recoveries", "%d / %d" % [int(tally["ff"]), int(tally["fr"])]])
	rows.append(["Missed tackles", "n/a" if att == 0 else "%d of %d  (%.0f%%)" % [int(tally["missed"]), att, 100.0 * float(tally["missed"]) / float(att)]])
	rows.append(["Forced fumbles from big hits", str(tally["forced_fumbles"])])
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
		"rush":
			return []
		"cover":
			return ["route_look"]
	return ["s_key"]


## Before the snap he does not know run from pass: the key read, the technique for a pass given his call, and the run technique.
func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
	var job: String = call_job(ctx)
	if job == "cover":
		out.append(read_group("cb_route", "route_look", ctx, "better awareness", "pass"))
	elif job != "rush":
		out.append(read_group("s_key", "s_key", ctx, "better safeties", ""))
	match job:
		"rush":
			out.append(plain_group("lb_blitz", "pass", ctx))
		"cover":
			out.append(plain_group("cb_zone" if zone else "cb_man", "pass", ctx))
			out.append(plain_group("cb_gamble", "pass", ctx))
		_:
			out.append(plain_group("s_help", "pass", ctx))
	out.append(plain_group("s_run", "run", ctx))
	out.append(plain_group("s_tackle", "run", ctx))
	return out


func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	if m.role == "rush":
		out.append(book.build_group("lb_blitz", apply_style(ctx, "lb_blitz")))   # the same rush moves a linebacker has
		return out
	if _is_cover(m):
		var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
		out.append(book.build_group("cb_zone" if zone else "cb_man", apply_style(ctx, "cb_zone" if zone else "cb_man")))
		var g: Dictionary = book.build_group("cb_route", "", book.truth_key("route_look", ctx))
		var rd: Dictionary = ctx.reads.get("route_look", {})
		if not rd.is_empty():
			g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; better awareness reads it right more often)[/color]" % [
					String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
		out.append(g)
		out.append(book.build_group("cb_gamble", ""))
		return out
	var key: Dictionary = book.build_group("s_key", "", book.truth_key("s_key", ctx))
	var rd2: Dictionary = ctx.reads.get("s_key", {})
	if not rd2.is_empty():
		key["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; better safeties read it right more often)[/color]" % [
				String(rd2.get("intro", "Your read")), String(rd2.get("hint", ""))]
	out.append(key)
	if m.role == "help":
		out.append(book.build_group("s_help", ""))
	elif m.role == "block" or m.role == "pursuit" or m.role == "carry":
		out.append(book.build_group("s_run", ""))
		out.append(book.build_group("s_tackle", ""))
	return out


func choice_caption(ctx: PlayContext) -> String:
	var k: String = String(ctx.choices.get("s_key", ""))
	var names: Dictionary = {"break_early": "You break early on the ball", "stay_deep": "You stay deep", "rotate": "You rotate to the strong side"}
	var h: String = String(ctx.choices.get("s_help", ""))
	if h == "bracket":
		return "You bracket the top receiver"
	if h == "rob":
		return "You rob the intermediate routes"
	return String(names.get(k, ""))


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


func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.def_team != team or on_bench() or not ctx.slot_active(false, slot):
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
				delta = 0.45
				hes = 0.4
			"WIN":
				delta = 0.15
				hes = 0.2
			"LOSS":
				delta = -0.15
				hes = -0.2
			"BEATEN BADLY":
				delta = -0.45
				hes = -0.45
				note = "You get beaten and the offense takes advantage."
	if note.begins_with("You get beaten") and not (res.touchdown or res.yards >= 8 or (res.outcome == "complete" and m != null and res.target_slot == m.off_slot)):
		note = ""      # beaten on the rep, but the offense gained nothing from it: no "takes advantage"
	if res.outcome == "sack" and m != null and m.role == "rush" and res.blame_slot == m.off_slot:
		delta += 0.9
		note = "Your sack swings the momentum to the defense!"
	if not is_run:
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
		elif res.outcome == "interception" and m != null and m.off_slot == res.target_slot and _int_is_his(res):
			delta += 1.4
			hes += 0.7
			note = "Your interception swings the game!"
		elif res.outcome == "incomplete" and m != null and m.off_slot == res.target_slot:
			delta += 0.3
			hes += 0.3
		elif res.outcome == "complete" and res.explosive:
			delta -= 0.6
			hes -= 0.5
			note = "A big play over the top: the offense is rolling."
	elif res.yards < 0 and res.tackler_slot == slot:
		delta += 0.5
		note = "Your tackle for loss fires up the defense!"
	if res.rec_fumble and res.forced_by == slot:      # he took the ball off a receiver after the catch
		delta += 1.0 if res.outcome == "fumble_lost" else 0.4
		note = ("Your big hit after the catch knocks the ball loose!" if res.fumble_hit == slot else "You punch the ball out after the catch!") \
				+ (" The defense has it!" if res.outcome == "fumble_lost" else "")
	return {"delta": delta, "note": note, "flavor": hes}
