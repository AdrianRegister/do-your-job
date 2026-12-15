class_name OffensiveLinemanRole
extends PlayerRole

const SLOTS: Array = ["LT", "LG", "C", "RG", "RT"]


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "offense"
	group_label = "Offensive Lineman"
	tally = {
		"snaps": 0, "bench_snaps": 0, "reps": 0, "wins": 0, "expected": 0.0,
		"pass_reps": 0, "pass_wins": 0, "run_reps": 0, "run_wins": 0,
		"pancakes": 0, "pressures": 0, "sacks": 0, "holds": 0,
		"team_att": 0, "team_yds": 0, "team_sacks": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		# decisions and momentum (career mode will build on these)
		"calls_made": 0, "calls_best": 0, "choices": {},
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	var pass_rep: bool = m.role == "rush"
	match m.grade:
		"DOMINANT WIN":
			if pass_rep:
				return "Total shutdown. %s never gets near the quarterback." % foe
			if m.is_pancake():
				return "PANCAKE! You drive %s into the dirt." % foe
			return "You drive %s off the ball." % foe
		"WIN":
			if pass_rep:
				return "You mirror %s and hold your ground." % foe
			return "You win the leverage battle against %s." % foe
		"LOSS":
			if pass_rep:
				return "%s gets a push on you. The pocket is getting tight." % foe
			return "%s slips the block and disrupts the play." % foe
		"BEATEN BADLY":
			if pass_rep:
				return "%s blows right by you!" % foe
			return "%s throws you aside and meets the runner in the backfield!" % foe
	return ""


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
	if slot == "C" and String(ctx.off_call["type"]) == "pass":
		tally["calls_made"] += 1
		if ctx.prot_rush >= ctx.prot_best_bonus - 0.01:
			tally["calls_best"] += 1
	tally["energy_sum"] += me.energy
	tally["energy_min"] = minf(float(tally["energy_min"]), me.energy)
	# a rep against a defender who is dropping into coverage is not graded (a free win) - unless it ended in a sack on him: that is a lost rep and a pressure
	var free_rep: bool = m != null and m.role == "rush" and bool(m.meta.get("dropping", false)) and res.blame_slot != slot
	if m != null and m.rolled and rep_mattered(m, res) and not free_rep:
		tally["reps"] += 1
		tally["expected"] += your_win_prob(m)
		if m.won:
			tally["wins"] += 1
		if m.role == "rush":
			tally["pass_reps"] += 1
			if m.won:
				tally["pass_wins"] += 1
			else:
				tally["pressures"] += 1
		else:
			tally["run_reps"] += 1
			if m.won:
				tally["run_wins"] += 1
				if m.is_pancake():
					tally["pancakes"] += 1
	if res.blame_slot == slot:
		tally["sacks"] += 1
	if res.penalty_slot == slot:
		tally["holds"] += 1
	if res.outcome == "run":
		tally["team_att"] += 1
		tally["team_yds"] += res.yards
	elif res.outcome == "sack":
		tally["team_sacks"] += 1


func _pct(n: int, d: int) -> String:
	if d == 0:
		return "n/a"
	return "%d/%d  (%d%%)" % [n, d, roundi(100.0 * float(n) / float(d))]


## Grades use FIXED baselines, never the player's own ratings or averages: an elite and a weak
## lineman are judged on the same scale.
##  - Pass protection: pressure rate allowed (pressures / pass-block snaps). The NFL's best linemen
##    sit around 4-6%; a typical starter is estimated at about 8-9% (nfl.com Next Gen Stats).
##  - Run blocking: run-block win rate against this game's league-average rate.
const SAMPLE: float = 15.0          # snaps of evidence before a grade moves far from 65


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("OL", stat, field, fallback)


static func grade_word(g: float) -> String:
	if g < 0.0:
		return "n/a"
	if g >= 90.0:
		return "elite"
	if g >= 80.0:
		return "excellent"
	if g >= 70.0:
		return "good"
	if g >= 60.0:
		return "average"
	if g >= 50.0:
		return "below average"
	return "poor"


## 0-99 pass-protection grade, or -1 with no pass-block snaps.
func pass_grade() -> float:
	var n: int = int(tally["pass_reps"])
	if n == 0:
		return -1.0
	var rate: float = float(tally["pressures"]) / float(n)
	var avg: float = _base("pass_pressure_rate", "average", 0.085)
	var elite: float = _base("pass_pressure_rate", "elite", 0.04)
	var g: float = 65.0 - (rate - avg) * (25.0 / (avg - elite))
	g -= float(tally["sacks"]) * 3.0
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


## 0-99 run-blocking grade, or -1 with no run-block snaps.
func run_grade() -> float:
	var n: int = int(tally["run_reps"])
	if n == 0:
		return -1.0
	var win: float = float(tally["run_wins"]) / float(n)
	var g: float = 65.0 + (win - _base("run_block_win_rate", "average", 0.61)) * 150.0 + minf(float(tally["pancakes"]) * 3.0, 8.0)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


## Overall grade: pass protection and run blocking count equally.
func grade() -> float:
	var pn: int = int(tally["pass_reps"])
	var rn: int = int(tally["run_reps"])
	if pn + rn == 0:
		return -1.0
	# run blocking counts as much as pass protection (each grade already shrinks toward average with few reps)
	var pg: float = pass_grade()
	var rg: float = run_grade()
	var g: float = (pg + rg) * 0.5 if (pg >= 0.0 and rg >= 0.0) else maxf(pg, rg)
	g -= float(tally["holds"]) * 4.0
	return clampf(g, 20.0, 99.0)


func live_stat_lines() -> Array:
	var pn: int = int(tally["pass_reps"])
	var rn: int = int(tally["run_reps"])
	var out: Array = []
	out.append("Pass blocking: %d snaps, %d pressure%s, %d sack%s" % [pn, int(tally["pressures"]), "" if int(tally["pressures"]) == 1 else "s",
			int(tally["sacks"]), "" if int(tally["sacks"]) == 1 else "s"])
	out.append("Run blocking: %d/%d wins, %d pancake%s" % [int(tally["run_wins"]), rn, int(tally["pancakes"]), "" if int(tally["pancakes"]) == 1 else "s"])
	if int(tally["holds"]) > 0:
		out.append("Holding penalties: %d" % int(tally["holds"]))
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var pn: int = int(tally["pass_reps"])
	var att: int = int(tally["team_att"])
	var pg: float = pass_grade()
	var rg: float = run_grade()
	var rows: Array = []
	rows.append(["Pass-block grade", "n/a" if pg < 0.0 else "%d  (%s)" % [roundi(pg), grade_word(pg)]])
	rows.append(["Run-block grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Pressures allowed", "%d   (NFL: best 1-2 a game, typical 2-3)" % int(tally["pressures"])])
	rows.append(["Pressure rate allowed", "n/a" if pn == 0 else "%.1f%% of pass-block snaps  (NFL: best 4-6%%, typical 8-9%%)" % (100.0 * float(tally["pressures"]) / float(pn))])
	rows.append(["Sacks allowed", str(tally["sacks"])])
	rows.append(["Pass-block wins", _pct(int(tally["pass_wins"]), pn)])
	rows.append(["Run-block wins", _pct(int(tally["run_wins"]), int(tally["run_reps"]))])
	rows.append(["Pancake blocks", str(tally["pancakes"])])
	rows.append(["Holding penalties", str(tally["holds"])])
	rows.append(["Team rushing while on field",
			"%d-%d (%.1f ypc)" % [att, tally["team_yds"], float(tally["team_yds"]) / float(maxi(att, 1))]])
	rows.append(["Team sacks taken while on field", str(tally["team_sacks"])])
	if slot == "C":
		rows.append(["Protection calls: best call chosen", "%d of %d pass snaps" % [int(tally["calls_best"]), int(tally["calls_made"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["Offense momentum from your play", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["momentum_net"]), float(tally["momentum_peak"]), float(tally["momentum_low"])]])
	rows.append(["Average stamina", "%d%%" % roundi(float(tally["energy_sum"]) / float(maxi(snaps, 1)))])
	rows.append(["Lowest stamina", "%d%%" % roundi(float(tally["energy_min"]))])
	return rows


# ------------------------------------------------------------ decisions & momentum

## Only the center gets a read of the defense (to make the pass-protection call).
func read_ids(ctx: PlayContext) -> Array:
	if slot == "C" and ctx.kind == "scrimmage" and String(ctx.off_call["type"]) == "pass":
		return ["defense_look"]
	return []


## Technique for every lineman; the protection call for the center on passing plays.
func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage":
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	var style: String = book.style_of(their_player(m))
	out.append(book.build_group("ol_pass_technique" if m.role == "rush" else "ol_run_technique", style))
	if slot == "C" and String(ctx.off_call["type"]) == "pass":
		var g: Dictionary = book.build_group("center_protection", "")
		var rd: Dictionary = ctx.reads.get("defense_look", {})
		g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; smarter centers read it right more often)[/color]" % [
				String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
		out.append(g)
	return out


func _choice_summary() -> String:
	var d: Dictionary = tally["choices"]
	if d.is_empty():
		return "n/a"
	var parts: Array = []
	for gid in d:
		if String(gid) == "center_protection":
			continue
		var per: Dictionary = d[gid]
		for k in per:
			parts.append("%s %d" % [String(k), int(per[k])])
	return ", ".join(parts) if not parts.is_empty() else "n/a"


## Your blocking moves the offense: pancakes and clean pockets fire them up; losses, sacks you give
## up and holding flags take the air out of them.
func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.off_team != team or on_bench():
		return {"delta": 0.0, "note": ""}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var note: String = ""
	if m != null and m.rolled:
		var pass_rep: bool = m.role == "rush"
		match m.grade:
			"DOMINANT WIN":
				delta = 0.5 if pass_rep else 0.7
				if pass_rep and res.outcome != "sack":
					note = "Your shutdown of the rusher gives the offense confidence."
				elif not pass_rep and res.outcome == "run" and (res.yards >= 3 or res.touchdown):
					note = "Your pancake fires up the offense." if m.is_pancake() else "Your block fires up the offense."       # a pancake on a run that went nowhere is not a pancake story
			"WIN":
				delta = 0.15 if pass_rep else 0.2
			"LOSS":
				delta = -0.35
			"BEATEN BADLY":
				delta = -0.9
				if res.outcome == "sack" or res.outcome == "interception" or res.outcome == "fumble_lost" or res.yards <= 1:
					note = "You got beaten badly; the offense loses its rhythm."       # only when the play really failed
		if res.explosive and m.won and not pass_rep:
			delta += 0.4
			note = "Your block springs a big play!"
	if res.blame_slot == slot:
		delta -= 1.4
		note = "Your sack allowed rattles the quarterback."
	if res.penalty_slot == slot:
		delta -= 1.4
		note = "Your holding penalty kills the drive's momentum."
	return {"delta": delta, "note": note}


func momentum_label() -> String:
	return "Offense momentum from your blocking"


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)
