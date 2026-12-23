class_name RunningBackRole
extends PlayerRole
## The running back: carries on runs, a route (or a pickup) on passes, a lead block on jet sweeps.
## Choices: a read of the front that picks his approach, a contact style (risk dial), short-yardage
## dive, pickup technique, and his route. Flavored momentum channel: WEAR-DOWN (punishing carries
## tire the defense out faster).

const SLOTS: Array = ["RB"]
const SAMPLE: float = 12.0


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "offense"
	group_label = "Running Back"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"carries": 0, "rush_yds": 0, "rush_tds": 0, "carry_wins": 0, "broken": 0, "broken_tackles": 0, "explosive": 0, "tfl": 0,
		"fumbles": 0, "fumbles_lost": 0, "rec_fum_lost": 0, "first_downs": 0,
		"route_reps": 0, "route_wins": 0, "targets": 0, "catches": 0, "rec_yards": 0, "rec_tds": 0,
		"pickup_reps": 0, "pickup_wins": 0, "pressures": 0, "lead_reps": 0, "lead_wins": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"wear_net": 0.0, "wear_peak": 0.0, "wear_low": 0.0,
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func _is_route(m: Matchup) -> bool:
	return m.role == "route" or m.role == "route_rep"


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("RB", stat, field, fallback)


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	if m.role == "carry":
		match m.grade:
			"DOMINANT WIN":
				return "You blow past %s and are into the open field!" % foe
			"WIN":
				return "You get by %s." % foe
			"LOSS":
				return "%s wraps you up quickly." % foe
			"BEATEN BADLY":
				return "%s buries you behind the line!" % foe
		return ""
	if _is_route(m):
		match m.grade:
			"DOMINANT WIN":
				return "%s is lost: you are wide open." % foe
			"WIN":
				return "You get open against %s." % foe
			"LOSS":
				return "%s stays with you." % foe
			"BEATEN BADLY":
				return "%s smothers your route." % foe
		return ""
	if m.role == "rush":
		match m.grade:
			"DOMINANT WIN":
				return "You stonewall %s." % foe
			"WIN":
				return "You pick up %s." % foe
			"LOSS":
				return "%s gets a push on you." % foe
			"BEATEN BADLY":
				return "%s blows past you!" % foe
		return ""
	return "You win the block on %s." % foe if you_won(m) else "%s beats your block." % foe


# ---------------------------------------------------------------- record

func record(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage" or ctx.off_team != team:
		return
	if on_bench() or (strict_snaps and not is_on_field(ctx)):
		tally["bench_snaps"] += 1
		return
	if not ctx.slot_active(true, slot):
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
	if m != null and m.rolled:
		if m.role == "carry":
			tally["carry_wins"] += 1 if m.won else 0
		elif _is_route(m):
			tally["route_reps"] += 1
			tally["route_wins"] += 1 if m.won else 0
		elif m.role == "rush":
			tally["pickup_reps"] += 1
			if m.won:
				tally["pickup_wins"] += 1
			else:
				tally["pressures"] += 1
		elif m.role == "wr_block":
			tally["lead_reps"] += 1
			tally["lead_wins"] += 1 if m.won else 0
	if res.carrier_slot == slot and (res.outcome == "run" or res.outcome == "fumble_lost"):
		tally["carries"] += 1
		tally["rush_yds"] += res.yards
		if res.touchdown:
			tally["rush_tds"] += 1
		if res.explosive:
			tally["explosive"] += 1
		tally["broken_tackles"] += res.broken.size()      # tackles he broke (his elusiveness / power against the tackler's tackling)
		if res.yards < 0:
			tally["tfl"] += 1
		if res.yards >= ctx.to_go:
			tally["first_downs"] += 1
		if res.outcome == "fumble_lost":
			tally["fumbles_lost"] += 1
		for cm in ctx.matchups:
			if cm.role == "carry" and cm.off_slot == slot and cm != m and cm.rolled and cm.won:
				tally["broken"] += 1
	if res.fumbler_slot() == slot:      # on a carry, or after a catch
		tally["fumbles"] += 1
		if res.rec_fumble and res.outcome == "fumble_lost":
			tally["rec_fum_lost"] += 1      # (charged to his receiving grade; a carry's to his rushing grade)
	if res.target_slot == slot:
		tally["targets"] += 1
		if res.pass_outcome() == "complete":      # (a catch he fumbled away is still a catch)
			tally["catches"] += 1
			tally["rec_yards"] += res.yards
			tally["broken_tackles"] += res.broken.size()
			if res.touchdown:
				tally["rec_tds"] += 1


func _pct(n: int, d: int) -> String:
	if d == 0:
		return "n/a"
	return "%d/%d  (%d%%)" % [n, d, roundi(100.0 * float(n) / float(d))]


# ---------------------------------------------------------------- grades
## Fixed baselines (data/baselines.json): yards per carry (NFL average ~4.3, elite ~5.5), yards per
## route run, and this game's carry / block win rates.

func rushing_grade() -> float:
	var n: int = int(tally["carries"])
	if n == 0:
		return -1.0
	var ypc: float = float(tally["rush_yds"]) / float(n)
	var avg: float = _base("yards_per_carry", "average", 4.3)
	var elite: float = _base("yards_per_carry", "elite", 5.5)
	var g1: float = 65.0 + (ypc - avg) * (25.0 / (elite - avg))
	var win: float = float(tally["carry_wins"]) / float(n)
	var g2: float = 65.0 + (win - _base("carry_win_rate", "average", 0.55)) * 130.0 + minf(float(tally["explosive"]) * 1.5, 8.0)
	var g: float = 0.6 * g1 + 0.4 * g2 - float(tally["fumbles_lost"]) * 6.0 - float(tally["tfl"]) * 0.8
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


func receiving_grade() -> float:
	var n: int = int(tally["route_reps"])
	if n == 0:
		return -1.0
	var yprr: float = float(tally["rec_yards"]) / float(n)
	var avg: float = _base("yards_per_route_run", "average", 0.9)
	var elite: float = _base("yards_per_route_run", "elite", 1.8)
	var g: float = 65.0 + (yprr - avg) * (25.0 / (elite - avg)) - float(tally["rec_fum_lost"]) * 6.0
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + 10.0)
	return clampf(g, 20.0, 99.0)


func blocking_grade() -> float:
	var n: int = int(tally["pickup_reps"]) + int(tally["lead_reps"])
	if n == 0:
		return -1.0
	var win: float = float(int(tally["pickup_wins"]) + int(tally["lead_wins"])) / float(n)
	var g: float = 65.0 + (win - _base("block_win_rate", "average", 0.5)) * 150.0
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + 10.0)
	return clampf(g, 20.0, 99.0)


static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func grade() -> float:
	var parts: Array = [[rushing_grade(), 1.5 * float(tally["carries"])], [receiving_grade(), 0.7 * float(tally["route_reps"])],
			[blocking_grade(), 0.7 * float(int(tally["pickup_reps"]) + int(tally["lead_reps"]))]]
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
	var n: int = int(tally["carries"])
	out.append("Rushing: %d car, %d yds%s%s" % [n, int(tally["rush_yds"]),
			(" (%.1f ypc)" % (float(tally["rush_yds"]) / float(n))) if n > 0 else "",
			(", %d TD" % int(tally["rush_tds"])) if int(tally["rush_tds"]) > 0 else ""])
	out.append("Receiving: %d/%d tgt, %d yds" % [int(tally["catches"]), int(tally["targets"]), int(tally["rec_yards"])])
	out.append("Broken tackles %d, explosive runs %d" % [int(tally["broken_tackles"]), int(tally["explosive"])])
	if int(tally["fumbles"]) > 0:
		out.append("Fumbles: %d (%d lost)" % [int(tally["fumbles"]), int(tally["fumbles_lost"]) + int(tally["rec_fum_lost"])])
	if int(tally["pickup_reps"]) > 0:
		out.append("Pickups: %d/%d won" % [int(tally["pickup_wins"]), int(tally["pickup_reps"])])
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var n: int = int(tally["carries"])
	var rg: float = rushing_grade()
	var vg: float = receiving_grade()
	var bg: float = blocking_grade()
	var rows: Array = []
	rows.append(["Rushing grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Receiving grade", "n/a" if vg < 0.0 else "%d  (%s)" % [roundi(vg), grade_word(vg)]])
	rows.append(["Blocking grade", "n/a" if bg < 0.0 else "%d  (%s)" % [roundi(bg), grade_word(bg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Carries / yards", "%d / %d" % [n, int(tally["rush_yds"])]])
	rows.append(["Yards per carry", "n/a" if n == 0 else "%.1f  (NFL: average ~4.3, elite ~5.5)" % (float(tally["rush_yds"]) / float(n))])
	rows.append(["Touchdowns (rushing / receiving)", "%d / %d" % [int(tally["rush_tds"]), int(tally["rec_tds"])]])
	rows.append(["First downs rushing", str(tally["first_downs"])])
	rows.append(["Carries that beat the first tackler", _pct(int(tally["carry_wins"]), n)])
	rows.append(["Broken tackles", str(tally["broken_tackles"])])
	rows.append(["Second-level wins (past the first tackler)", str(tally["broken"])])
	rows.append(["Explosive runs (10+ yds)", str(tally["explosive"])])
	rows.append(["Tackles for loss", str(tally["tfl"])])
	rows.append(["Fumbles (lost)", "%d (%d)" % [int(tally["fumbles"]), int(tally["fumbles_lost"]) + int(tally["rec_fum_lost"])]])
	rows.append(["Targets / catches", "%d / %d" % [int(tally["targets"]), int(tally["catches"])]])
	rows.append(["Receiving yards", str(tally["rec_yards"])])
	rows.append(["Route wins", _pct(int(tally["route_wins"]), int(tally["route_reps"]))])
	rows.append(["Pass pickup wins", _pct(int(tally["pickup_wins"]), int(tally["pickup_reps"]))])
	rows.append(["Lead blocks won", _pct(int(tally["lead_wins"]), int(tally["lead_reps"]))])
	rows.append(["Approach: best chosen (read right)", "%d of %d  (%d)" % [int(tally["calls_best"]), int(tally["calls_made"]), int(tally["reads_right"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["Defense wear-down from your running", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["wear_net"]), float(tally["wear_peak"]), float(tally["wear_low"])]])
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
	if m == null:
		return []
	if m.role == "carry":
		return ["front_look"]
	if _is_route(m):
		return ["rb_coverage_look"]
	return []


func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	var style: String = book.style_of(their_player(m))
	if m.role == "carry":
		var g: Dictionary = book.build_group("rb_approach", "", book.truth_key("front_look", ctx))
		var rd: Dictionary = ctx.reads.get("front_look", {})
		if not rd.is_empty():
			g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; backs with better vision read it right more often)[/color]" % [
					String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
		out.append(g)
		out.append(book.build_group("rb_contact", style))
		if ctx.to_go <= 2:
			out.append(book.build_group("rb_short", ""))
	elif m.role == "rush":
		out.append(book.build_group("rb_pickup", style))
	elif _is_route(m):
		var truth: String = book.truth_key("rb_coverage_look", ctx)
		var g2: Dictionary = book.build_group("rb_route", "", truth)
		var rd2: Dictionary = ctx.reads.get("rb_coverage_look", {})
		if not rd2.is_empty():
			g2["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong)[/color]" % [
					String(rd2.get("intro", "Your read")), String(rd2.get("hint", ""))]
		out.append(g2)
	return out


func matchup_label(m: Matchup) -> String:
	if _is_route(m):
		return "Route vs coverage (read it before you pick)"
	return m.label


func momentum_label() -> String:
	return "Offense momentum from your play"


func flavor_label() -> String:
	return "Defense wear-down"


func note_flavor(d: float, level: float) -> void:
	tally["wear_net"] += d
	tally["wear_peak"] = maxf(float(tally["wear_peak"]), level)
	tally["wear_low"] = minf(float(tally["wear_low"]), level)


## Each point of wear-down makes the defense tire about 5% faster.
func defense_drain_mult(flavor: float) -> float:
	return 1.0 + 0.05 * maxf(flavor, 0.0)


func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.off_team != team or on_bench() or not ctx.slot_active(true, slot):
		return {"delta": 0.0, "note": "", "flavor": 0.0}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var wear: float = 0.0
	var note: String = ""
	if m != null and m.rolled:
		if m.role == "carry":
			match m.grade:
				"DOMINANT WIN":
					delta = 0.5
					wear = 0.35
				"WIN":
					delta = 0.15
					wear = 0.2
				"LOSS":
					delta = -0.3
					wear = -0.1
				"BEATEN BADLY":
					delta = -0.8
					wear = -0.35
					if res.yards <= 0:
						note = "You are stuffed in the backfield; the offense loses its rhythm."
		elif _is_route(m):
			match m.grade:
				"DOMINANT WIN":
					delta = 0.3
				"WIN":
					delta = 0.1
				"LOSS":
					delta = -0.15
				"BEATEN BADLY":
					delta = -0.4
		elif m.role == "rush":
			match m.grade:
				"DOMINANT WIN":
					delta = 0.4
				"WIN":
					delta = 0.1
				"LOSS":
					delta = -0.3
				"BEATEN BADLY":
					delta = -0.8
	if res.carrier_slot == slot and (res.outcome == "run" or res.outcome == "fumble_lost"):
		if res.explosive:
			delta += 0.6
			wear += 0.3
			note = "Your breakaway run lifts the offense!"
		if res.yards >= ctx.to_go:
			delta += 0.15
		if res.yards >= 4:
			wear += 0.1
		if res.outcome == "fumble_lost":
			delta -= 1.5
			wear -= 0.5
			note = "Your fumble gives the ball away and deflates the offense."
	if res.target_slot == slot:
		match res.outcome:
			"complete":
				delta += 0.25 + (0.5 if res.explosive else 0.0)
			"interception":
				delta -= 1.2
		if res.rec_fumble and res.outcome == "fumble_lost":
			delta -= 1.5
			wear -= 0.5
			note = "You fumble it away after the catch. The offense is deflated."
	return {"delta": delta, "note": note, "flavor": wear}


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)
