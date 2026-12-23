class_name TightEndRole
extends PlayerRole
## The tight end: part receiver, part blocker. His rep changes by play: a run block, a pass block when
## he is kept in (blitz pickup), or a route (a read, or a decoy route when the QB looks elsewhere).
## Choices: block technique, and on routes a read of the coverage plus how to run the route (or chip).

const SLOTS: Array = ["TE"]
const SAMPLE: float = 15.0          # reps of evidence before a grade moves far from 65


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "offense"
	group_label = "Tight End"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"route_reps": 0, "route_wins": 0, "read_routes": 0,
		"block_reps": 0, "block_wins": 0, "run_block_reps": 0, "run_block_wins": 0,
		"pass_block_reps": 0, "pass_block_wins": 0, "pancakes": 0, "pressures": 0, "holds": 0, "opi": 0,
		"targets": 0, "catches": 0, "rec_yards": 0, "tds": 0, "ints": 0, "explosive": 0, "broken_tackles": 0, "fumbles": 0, "fumbles_lost": 0,
		"team_att": 0, "team_yds": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func _is_route(m: Matchup) -> bool:
	return m.role == "route" or m.role == "route_rep"


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("TE", stat, field, fallback)


# ------------------------------------------------------------------ text

func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	if _is_route(m):
		match m.grade:
			"DOMINANT WIN":
				return "%s is left grasping at air. You are wide open." % foe
			"WIN":
				return "You get open against %s." % foe
			"LOSS":
				return "%s stays on you; there is no window." % foe
			"BEATEN BADLY":
				return "%s smothers your route." % foe
		return ""
	if m.role == "rush":
		match m.grade:
			"DOMINANT WIN":
				return "You stonewall %s." % foe
			"WIN":
				return "You hold %s off the quarterback." % foe
			"LOSS":
				return "%s gets a push on you." % foe
			"BEATEN BADLY":
				return "%s blows past you!" % foe
		return ""
	match m.grade:
		"DOMINANT WIN":
			return "PANCAKE! You bury %s." % foe if m.is_pancake() else "You drive %s off the ball." % foe
		"WIN":
			return "You wall %s off." % foe
		"LOSS":
			return "%s sheds your block." % foe
		"BEATEN BADLY":
			return "%s tosses you aside and makes the play!" % foe
	return ""


# ---------------------------------------------------------------- record

func record(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage" or ctx.off_team != team:
		return
	if on_bench() or (strict_snaps and not is_on_field(ctx)):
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
			if rid != "":
				var book: ChoiceBook = ChoiceBook.shared()
				var truth: String = book.truth_key(rid, ctx)
				tally["calls_made"] += 1
				if book.option_value(rid, truth, k) >= book.option_value(rid, truth, book.best_option(rid, truth)) - 0.01:
					tally["calls_best"] += 1
				if bool(ctx.reads.get(rid, {}).get("correct", false)):
					tally["reads_right"] += 1
	tally["energy_sum"] += me.energy
	tally["energy_min"] = minf(float(tally["energy_min"]), me.energy)
	if m != null and m.rolled:
		if _is_route(m):
			tally["route_reps"] += 1
			if m.won:
				tally["route_wins"] += 1
		else:
			tally["block_reps"] += 1
			if m.won:
				tally["block_wins"] += 1
			if m.role == "rush":
				tally["pass_block_reps"] += 1
				if m.won:
					tally["pass_block_wins"] += 1
				else:
					tally["pressures"] += 1
			else:
				tally["run_block_reps"] += 1
				if m.won:
					tally["run_block_wins"] += 1
					if m.is_pancake():
						tally["pancakes"] += 1
	if m != null and m.role == "route":
		tally["read_routes"] += 1
	if res.target_slot == slot and res.penalty_kind != "opi":      # (a play wiped out by his flag is not a target)
		tally["targets"] += 1
		match res.pass_outcome():      # (a catch he fumbled away is still a catch)
			"complete":
				tally["catches"] += 1
				tally["rec_yards"] += res.yards
				tally["broken_tackles"] += res.broken.size()      # tackles he broke after the catch (elusiveness against the tackler's tackling)
				if res.touchdown:
					tally["tds"] += 1
				if res.explosive:
					tally["explosive"] += 1
			"interception":
				tally["ints"] += 1
		if res.rec_fumble:      # he put it on the ground after the catch
			tally["fumbles"] += 1
			if res.outcome == "fumble_lost":
				tally["fumbles_lost"] += 1
	if res.penalty_slot == slot:
		if res.penalty_kind == "opi":
			tally["opi"] += 1
		else:
			tally["holds"] += 1
	if res.outcome == "run":
		tally["team_att"] += 1
		tally["team_yds"] += res.yards


func _pct(n: int, d: int) -> String:
	if d == 0:
		return "n/a"
	return "%d/%d  (%d%%)" % [n, d, roundi(100.0 * float(n) / float(d))]


# ---------------------------------------------------------------- grades
## Fixed baselines (data/baselines.json), never the player's own ratings:
##  - receiving: route win rate vs this game's league rate, and yards per route run (NFL elite 2.4, average ~1.3)
##  - blocking: block win rate vs the league rate.

static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func receiving_grade() -> float:
	var n: int = int(tally["route_reps"])
	if n == 0:
		return -1.0
	var win: float = float(tally["route_wins"]) / float(n)
	var g1: float = 65.0 + (win - _base("route_win_rate", "average", 0.5)) * 120.0
	var avg: float = _base("yards_per_route_run", "average", 1.6)
	var elite: float = _base("yards_per_route_run", "elite", 2.4)
	var yprr: float = float(tally["rec_yards"]) / float(n)
	var g2: float = 65.0 + (yprr - avg) * (25.0 / (elite - avg))
	g2 -= float(tally["ints"]) * 4.0
	var g: float = 0.6 * g1 + 0.4 * g2 - float(tally["fumbles_lost"]) * 6.0      # a lost fumble: the same charge as a back's
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


func block_grade() -> float:
	var n: int = int(tally["block_reps"])
	if n == 0:
		return -1.0
	var win: float = float(tally["block_wins"]) / float(n)
	var g: float = 65.0 + (win - _base("block_win_rate", "average", 0.6)) * 150.0 + minf(float(tally["pancakes"]) * 3.0, 8.0)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


func grade() -> float:
	var rn: int = int(tally["route_reps"])
	var bn: int = int(tally["block_reps"])
	if rn + bn == 0:
		return -1.0
	var g: float = (maxf(receiving_grade(), 0.0) * float(rn) + maxf(block_grade(), 0.0) * float(bn)) / float(rn + bn)
	g -= float(tally["holds"]) * 4.0 + float(tally["opi"]) * 3.0
	return clampf(g, 20.0, 99.0)


func live_stat_lines() -> Array:
	var out: Array = []
	out.append("Receiving: %d/%d targets, %d yds%s" % [int(tally["catches"]), int(tally["targets"]), int(tally["rec_yards"]),
			(", %d TD" % int(tally["tds"])) if int(tally["tds"]) > 0 else ""])
	if int(tally["broken_tackles"]) > 0:
		out.append("Broken tackles: %d" % int(tally["broken_tackles"]))
	out.append("Routes won: %d/%d" % [int(tally["route_wins"]), int(tally["route_reps"])])
	out.append("Blocks won: %d/%d" % [int(tally["block_wins"]), int(tally["block_reps"])])
	if int(tally["ints"]) > 0:
		out.append("Interceptions thrown to you: %d" % int(tally["ints"]))
	if int(tally["fumbles"]) > 0:
		out.append("Fumbles: %d (%d lost)" % [int(tally["fumbles"]), int(tally["fumbles_lost"])])
	if int(tally["holds"]) > 0:
		out.append("Holding penalties: %d" % int(tally["holds"]))
	if int(tally["opi"]) > 0:
		out.append("Offensive pass interference: %d" % int(tally["opi"]))
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var rn: int = int(tally["route_reps"])
	var rg: float = receiving_grade()
	var bg: float = block_grade()
	var rows: Array = []
	rows.append(["Receiving grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Blocking grade", "n/a" if bg < 0.0 else "%d  (%s)" % [roundi(bg), grade_word(bg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Targets / catches", "%d / %d" % [int(tally["targets"]), int(tally["catches"])]])
	var t: int = int(tally["targets"])
	rows.append(["Catch rate", "n/a" if t == 0 else "%.0f%%  (NFL: elite ~82%%, typical ~72%%)" % (100.0 * float(tally["catches"]) / float(t))])
	rows.append(["Receiving yards", "%d  (%d TD)" % [int(tally["rec_yards"]), int(tally["tds"])]])
	rows.append(["Broken tackles (after the catch)", str(tally["broken_tackles"])])
	rows.append(["Yards per route run", "n/a" if rn == 0 else "%.2f  (NFL: elite 2.4, typical ~1.6)" % (float(tally["rec_yards"]) / float(rn))])
	rows.append(["Interceptions when targeted", str(tally["ints"])])
	rows.append(["Fumbles after the catch (lost)", "%d (%d)" % [int(tally["fumbles"]), int(tally["fumbles_lost"])]])
	rows.append(["Route wins", _pct(int(tally["route_wins"]), rn)])
	rows.append(["Run-block wins", _pct(int(tally["run_block_wins"]), int(tally["run_block_reps"]))])
	rows.append(["Pass-block wins (kept in)", _pct(int(tally["pass_block_wins"]), int(tally["pass_block_reps"]))])
	rows.append(["Pancake blocks", str(tally["pancakes"])])
	rows.append(["Holding penalties", str(tally["holds"])])
	rows.append(["Offensive pass interference flags", str(tally["opi"])])
	rows.append(["Team rushing while on field",
			"%d-%d (%.1f ypc)" % [int(tally["team_att"]), int(tally["team_yds"]), float(tally["team_yds"]) / float(maxi(int(tally["team_att"]), 1))]])
	rows.append(["Coverage reads: best route chosen", "%d of %d  (read right %d times)" % [int(tally["calls_best"]), int(tally["calls_made"]), int(tally["reads_right"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["Offense momentum from your play", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["momentum_net"]), float(tally["momentum_peak"]), float(tally["momentum_low"])]])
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
	var m: Matchup = primary_matchup(ctx)
	if m != null and _is_route(m):
		return ["coverage_look"]
	return []


## Block technique vs a blocking rep; a read-driven route choice vs a route rep.
func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	var style: String = book.style_of(their_player(m))
	if _is_route(m):
		var truth: String = book.truth_key("coverage_look", ctx)
		var g: Dictionary = book.build_group("te_route", "", truth)
		var rd: Dictionary = ctx.reads.get("coverage_look", {})
		if not rd.is_empty():
			g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; better route runners read it right more often)[/color]" % [
					String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
		out.append(g)
	elif m.role == "rush":
		out.append(book.build_group("te_pass_technique", style))
	elif m.role == "block" or m.role == "screen":
		out.append(book.build_group("te_run_technique", style))
	return out


func matchup_label(m: Matchup) -> String:
	if _is_route(m):
		return "Route vs coverage (read it before you pick)"
	return m.label


func momentum_label() -> String:
	return "Offense momentum from your play"


## A big catch or a pancake fires the offense up; a smothered route, a pick or a flag deflates it.
func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.off_team != team or on_bench():
		return {"delta": 0.0, "note": ""}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var note: String = ""
	if m != null and m.rolled:
		if _is_route(m):
			match m.grade:
				"DOMINANT WIN":
					delta = 0.35
				"WIN":
					delta = 0.1
				"LOSS":
					delta = -0.2
				"BEATEN BADLY":
					delta = -0.5
		else:
			var pass_rep: bool = m.role == "rush"
			match m.grade:
				"DOMINANT WIN":
					delta = 0.5 if pass_rep else 0.7
					if (pass_rep and res.outcome != "sack") or (not pass_rep and res.outcome == "run" and (res.yards >= 3 or res.touchdown)):
						note = "Your block fires up the offense."
				"WIN":
					delta = 0.15
				"LOSS":
					delta = -0.3
				"BEATEN BADLY":
					delta = -0.8
					if res.outcome == "sack" or res.outcome == "interception" or res.outcome == "fumble_lost" or res.yards <= 1:
						note = "You got beaten badly; the offense loses its rhythm."
	if res.target_slot == slot:
		match res.outcome:
			"complete":
				var bonus: float = 0.25 + (0.6 if res.explosive else 0.0) + (0.4 if res.touchdown else 0.0)
				delta += bonus
				if bonus >= 0.6:
					note = "Your big catch lifts the offense!"
			"incomplete":
				delta -= 0.2
			"interception":
				delta -= 1.4
				note = "The pass to you is picked off. The offense is rattled."
		if res.rec_fumble and res.outcome == "fumble_lost":      # the catch counted for nothing: the ball is theirs
			delta -= 1.5
			note = "You fumble it away after the catch. The offense is deflated."
		elif res.rec_fumble:
			delta -= 0.4
			note = "You put it on the ground after the catch; luckily it bounces back to the offense."
	if res.penalty_slot == slot and res.penalty_kind == "opi":
		delta -= 1.2
		note = "Your push-off draws a flag and wipes out the play."
	elif res.penalty_slot == slot:
		delta -= 1.4
		note = "Your holding penalty kills the drive's momentum."
	return {"delta": delta, "note": note}


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)
