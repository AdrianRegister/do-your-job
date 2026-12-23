class_name DefensiveLinemanRole
extends PlayerRole
## The defensive lineman: a pass-rush rep against a blocker on passing plays, a run-stopping rep on runs,
## a free chase when nobody blocks him (screens, climbing blockers).
## Choices: rush move vs the blocker's profile, run technique, and a read of the offense that picks
## the get-off (jump / read and react / delay). Momentum: the DEFENSE meter; flavored channel: QB RATTLED.
## From the matchup's point of view WIN means the offense won, so every grade is inverted here.

const SLOTS: Array = ["DE_L", "DT_L", "DT_R", "DE_R"]
const OFFSIDE_PENALTY: float = 3.0      # game-rating points per offside flag (was 4: it cancelled the whole benefit of jumping the snap)
const SAMPLE: float = 15.0
const FLIP := {"DOMINANT WIN": "BEATEN BADLY", "WIN": "LOSS", "LOSS": "WIN", "BEATEN BADLY": "DOMINANT WIN"}


func _init(t: Team, s: String) -> void:
	super(t, s)
	side = "defense"
	group_label = "Defensive Lineman"
	tally = {
		"snaps": 0, "bench_snaps": 0,
		"rush_reps": 0, "rush_wins": 0, "sacks": 0.0, "dominant": 0,
		"run_reps": 0, "run_wins": 0, "tfl": 0.0, "stuffs": 0, "tackles": 0, "solo": 0, "assists": 0, "missed": 0, "ff": 0, "fr": 0,
		"free_reps": 0, "free_wins": 0, "offside": 0,
		"team_sacks": 0, "team_run_att": 0, "team_run_yds": 0, "team_pass_att": 0, "team_pass_yds": 0,
		"energy_sum": 0.0, "energy_min": 100.0,
		"calls_made": 0, "calls_best": 0, "reads_right": 0, "choices": {},
		"rattle_net": 0.0, "rattle_peak": 0.0, "rattle_low": 0.0,
		"momentum_net": 0.0, "momentum_peak": 0.0, "momentum_low": 0.0,
	}


func _base(stat: String, field: String, fallback: float) -> float:
	return Baselines.shared().value("DL", stat, field, fallback)


## The matchup text is written for the OFFENSE's blocker; a defender gets his own assignment.
func assignment_text(ctx: PlayContext) -> String:
	var m: Matchup = primary_matchup(ctx)
	if m == null:
		return ""
	var foe: String = their_player(m).full_name
	var gap: String = "outside" if slot.begins_with("DE") else "inside"
	if _is_drop(ctx, m):
		return "Drop-eight: you are NOT rushing. Drop into your hook zone, read the quarterback and carry the first receiver who crosses your area; %s will try to wall you off." % foe
	if m.role == "rush":
		var base: String = "Beat %s and get after the quarterback." % foe
		if ctx.def_call.has("rush_mod") and float(ctx.def_call["rush_mod"]) >= 5.0:
			return base + " It is an all-out blitz: the quarterback has no time."
		if ctx.off_call.get("pass_pro_bonus", 0.0) >= 8:
			return base + " The ball comes out fast, so the rush has to win early."
		return base
	if m.role == "block":
		if bool(m.meta.get("pull", false)):
			return "%s is PULLING at you (a kick-out or a trap): see him coming, take him on low and keep your outside arm free (%s gap)." % [foe, gap]
		return "Hold the point against %s, shed the block and find the ball carrier (%s gap)." % [foe, gap]
	if m.role == "screen":
		return "%s is slipping out on a screen: get through him and chase the ball." % foe
	if m.role == "pursuit":
		return "Nobody is blocking you: run to the ball."
	return "Win your rep against %s." % foe


## The matchup grade is the offense's; flip it for the defender.
func grade_text(m: Matchup) -> String:
	return String(FLIP.get(m.grade, m.grade))


func outcome_text(m: Matchup) -> String:
	var foe: String = their_player(m).full_name
	var g: String = grade_text(m)
	if m.role == "rush":
		match g:
			"DOMINANT WIN":
				return "You blow by %s and are on the quarterback!" % foe
			"WIN":
				return "You get a push on %s: the pocket is collapsing." % foe
			"LOSS":
				return "%s holds you off the quarterback." % foe
			"BEATEN BADLY":
				return "%s walls you off completely." % foe
	elif m.role == "block":
		var gained: bool = _last_outcome == "run" and _last_yards >= 4
		match g:
			"DOMINANT WIN":
				if gained:
					return "You throw %s aside, but the run still finds %d yards elsewhere." % [foe, _last_yards]
				return "You throw %s aside and meet the runner behind the line!" % foe
			"WIN":
				if gained:
					return "You hold the point against %s, but the play goes for %d." % [foe, _last_yards]
				return "You hold the point against %s." % foe
			"LOSS":
				return "%s seals you off." % foe
			"BEATEN BADLY":
				return "%s drives you out of the play!" % foe
	elif m.role == "pursuit":
		return "Nobody blocks you: you %s." % ("close on the play" if you_won(m) else "cannot get there in time")
	return ""


# ---------------------------------------------------------------- record

var _last_yards: int = 0
var _last_outcome: String = ""


func record(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage" or ctx.def_team != team:
		return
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
	if m != null and m.rolled:
		var won: bool = you_won(m)
		if m.role == "rush" and _is_drop(ctx, m):
			pass   # a drop into coverage is not a pass-rush rep
		elif m.role == "rush":
			tally["rush_reps"] += 1
			if won:
				tally["rush_wins"] += 1
				if grade_text(m) == "DOMINANT WIN":
					tally["dominant"] += 1
			pass
		elif m.role == "block":
			tally["run_reps"] += 1
			if won:
				tally["run_wins"] += 1
				if res.yards <= 0 and res.outcome == "run":
					tally["stuffs"] += 1
		elif m.role == "pursuit":
			tally["free_reps"] += 1
			tally["free_wins"] += 1 if won else 0
	apply_defense_credit(ctx, res)   # tackles, assists, sacks (halves too), forced fumbles, recoveries
	if res.broken.has(slot):
		tally["missed"] += res.broken.count(slot)      # the back broke his tackle at the line (tackling against elusiveness)
	if res.penalty_def == slot and res.penalty_kind == "offside":
		tally["offside"] += 1
	if res.outcome == "sack":
		tally["team_sacks"] += 1
	elif res.outcome == "run":
		tally["team_run_att"] += 1
		tally["team_run_yds"] += res.yards
	elif ["complete", "incomplete", "interception"].has(res.pass_outcome()):
		tally["team_pass_att"] += 1
		tally["team_pass_yds"] += res.yards if res.pass_outcome() == "complete" else 0


func _pct(n: int, d: int) -> String:
	if d == 0:
		return "n/a"
	return "%d/%d  (%d%%)" % [n, d, roundi(100.0 * float(n) / float(d))]


# ---------------------------------------------------------------- grades
## Fixed baselines: pass rush against the Next Gen Stats pressure rate (the average rusher gets pressure
## on 10.3% of rushes; the best ~17%); run defense against this game's league run-stop win rate.

func rush_grade() -> float:
	var n: int = int(tally["rush_reps"])
	if n == 0:
		return -1.0
	var rate: float = float(tally["rush_wins"]) / float(n)
	var avg: float = _base("pass_rush_pressure_rate", "average", 0.103)
	var elite: float = _base("pass_rush_pressure_rate", "elite", 0.17)
	var g: float = 65.0 + (rate - avg) * (25.0 / (elite - avg)) + float(tally["sacks"]) * 2.5
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


func run_grade() -> float:
	var n: int = int(tally["run_reps"])
	if n == 0:
		return -1.0
	var win: float = float(tally["run_wins"]) / float(n)
	# slope 90 with a cap (it was 150: a 60% win rate was +24 and 80% far past the ceiling); stuffs count on top of the tackles for loss
	var g: float = 65.0 + clampf((win - _base("run_stop_win_rate", "average", 0.39)) * 90.0, -28.0, 28.0) \
			+ minf(float(tally["tfl"]) * 1.5, 8.0) + minf(float(tally["stuffs"]) * 0.5, 5.0)
	# finishing the play: tackling counts in run defense (a miss at the line lets the back through), scaled by the number of attempts
	var att: int = int(tally["tackles"]) + int(tally["missed"])
	if att > 0:
		var avg: float = _base("missed_tackle_rate", "average", 0.21)
		var elite: float = _base("missed_tackle_rate", "elite", 0.1)
		g += clampf((avg - float(tally["missed"]) / float(att)) * (25.0 / (avg - elite)), -20.0, 20.0) * float(att) / (float(att) + 10.0)
	g = 65.0 + (g - 65.0) * float(n) / (float(n) + SAMPLE)
	return clampf(g, 20.0, 99.0)


static func grade_word(g: float) -> String:
	return OffensiveLinemanRole.grade_word(g)


func grade() -> float:
	var pn: int = int(tally["rush_reps"])
	var rn: int = int(tally["run_reps"])
	if pn + rn == 0:
		return -1.0
	# the run game counts as much as the pass game (each grade already shrinks toward average with few reps)
	var pg: float = rush_grade()
	var rg: float = run_grade()
	var g: float = (pg + rg) * 0.5 if (pg >= 0.0 and rg >= 0.0) else maxf(pg, rg)
	g -= float(tally["offside"]) * OFFSIDE_PENALTY
	return clampf(g, 20.0, 99.0)


func live_stat_lines() -> Array:
	var rn: int = int(tally["rush_reps"])
	var out: Array = []
	out.append("Pass rush: %d/%d won (%d%%), %.1f sack%s" % [int(tally["rush_wins"]), rn,
			roundi(100.0 * float(tally["rush_wins"]) / float(maxi(rn, 1))), float(tally["sacks"]), "" if float(tally["sacks"]) == 1.0 else "s"])
	out.append("Run stops: %d/%d won; %s, %.1f for loss" % [int(tally["run_wins"]), int(tally["run_reps"]), tackle_line(), float(tally["tfl"])])
	if int(tally["offside"]) > 0:
		out.append("Offside penalties: %d" % int(tally["offside"]))
	return out


func recap_rows() -> Array:
	var snaps: int = int(tally["snaps"])
	var rn: int = int(tally["rush_reps"])
	var pg: float = rush_grade()
	var rg: float = run_grade()
	var ra: int = int(tally["team_run_att"])
	var rows: Array = []
	rows.append(["Pass-rush grade", "n/a" if pg < 0.0 else "%d  (%s)" % [roundi(pg), grade_word(pg)]])
	rows.append(["Run-defense grade", "n/a" if rg < 0.0 else "%d  (%s)" % [roundi(rg), grade_word(rg)]])
	rows.append(["Snaps played", str(snaps)])
	rows.append(["Snaps on the bench (rest)", str(tally["bench_snaps"])])
	rows.append(["Pressure rate", "n/a" if rn == 0 else "%.1f%% of rushes  (NFL: average 10.3%%, best ~17%%)" % (100.0 * float(tally["rush_wins"]) / float(rn))])
	rows.append(["Pressures / sacks", "%d / %.1f" % [int(tally["rush_wins"]), float(tally["sacks"])]])
	rows.append(["Dominant rushes (you beat him cleanly)", str(tally["dominant"])])
	rows.append(["Run-stop wins", _pct(int(tally["run_wins"]), int(tally["run_reps"]))])
	rows.append(["Tackles", "%d  (%d solo, %d assists)" % [int(tally["tackles"]), int(tally["solo"]), int(tally["assists"])]])
	rows.append(["Missed tackles", str(tally["missed"])])
	rows.append(["Tackles for loss", "%.1f" % float(tally["tfl"])])
	rows.append(["Forced fumbles / recoveries", "%d / %d" % [int(tally["ff"]), int(tally["fr"])]])
	rows.append(["Run stuffs (0 or fewer yards)", str(tally["stuffs"])])
	rows.append(["Free chases that got there", _pct(int(tally["free_wins"]), int(tally["free_reps"]))])
	rows.append(["Offside penalties", str(tally["offside"])])
	rows.append(["Opponent rushing while on field", "%d-%d (%.1f ypc)" % [ra, int(tally["team_run_yds"]), float(tally["team_run_yds"]) / float(maxi(ra, 1))]])
	rows.append(["Sacks by the defense while on field", str(tally["team_sacks"])])
	rows.append(["Get-off reads: best chosen (read right)", "%d of %d  (%d)" % [int(tally["calls_best"]), int(tally["calls_made"]), int(tally["reads_right"])]])
	rows.append(["Choices used", _choice_summary()])
	rows.append(["QB rattled by your pressure", "net %+.1f  (peak %+.1f, low %+.1f)" % [float(tally["rattle_net"]), float(tally["rattle_peak"]), float(tally["rattle_low"])]])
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

## A "rush" rep that is really the call dropping this lineman into a hook zone (the offense's bonus is built in).
func _is_drop(ctx: PlayContext, m: Matchup) -> bool:
	if m == null or m.role != "rush":
		return false
	var pr: Dictionary = ctx.def_call.get("pass_pairs", {}).get(ctx.base_o(m.off_slot), {})
	return float(pr.get("mod", 0.0)) < 0.0 and not ctx.def_call.get("extra_pairs", {}).has(ctx.base_d(slot))


func read_ids(ctx: PlayContext) -> Array:
	return ["snap_look"] if call_job(ctx) == "rush" else []


## Before the snap: the pass-rush move, the run technique and the jump on the snap (with the read).
func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage" or call_job(ctx) != "rush":
		return out
	out.append(plain_group("dl_rush", "pass", ctx))
	out.append(plain_group("dl_run", "run", ctx))
	out.append(read_group("dl_jump", "snap_look", ctx, "smarter linemen", ""))
	return out


func choice_groups(ctx: PlayContext, m: Matchup) -> Array:
	var out: Array = []
	if m == null or ctx.kind != "scrimmage" or not (m.role == "rush" or m.role == "block") or _is_drop(ctx, m):
		return out
	var book: ChoiceBook = ChoiceBook.shared()
	var gid: String = "dl_rush" if m.role == "rush" else "dl_run"
	out.append(book.build_group(gid, apply_style(ctx, gid)))
	var truth: String = book.truth_key("snap_look", ctx)
	var g: Dictionary = book.build_group("dl_jump", "", truth)
	var rd: Dictionary = ctx.reads.get("snap_look", {})
	if not rd.is_empty():
		g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; smarter linemen read it right more often)[/color]" % [
				String(rd.get("intro", "Your read")), String(rd.get("hint", ""))]
	out.append(g)
	return out


func momentum_label() -> String:
	return "Defense momentum from your play"


func flavor_label() -> String:
	return "QB rattled"


func note_flavor(d: float, level: float) -> void:
	tally["rattle_net"] += d
	tally["rattle_peak"] = maxf(float(tally["rattle_peak"]), level)
	tally["rattle_low"] = minf(float(tally["rattle_low"]), level)


func note_momentum(d: float, level: float) -> void:
	tally["momentum_net"] += d
	tally["momentum_peak"] = maxf(float(tally["momentum_peak"]), level)
	tally["momentum_low"] = minf(float(tally["momentum_low"]), level)


## Pressure, sacks and run stuffs swing the game toward the defense; being sealed off or gashed does the opposite.
func momentum_delta(ctx: PlayContext, res: PlayResult) -> Dictionary:
	if ctx.kind != "scrimmage" or ctx.def_team != team or on_bench() or not ctx.slot_active(false, slot):
		return {"delta": 0.0, "note": "", "flavor": 0.0}
	var m: Matchup = primary_matchup(ctx)
	if m != null and not rep_mattered(m, res):
		m = null   # the rep did not change the play: no credit and no blame
	var delta: float = 0.0
	var rattle: float = 0.0
	var note: String = ""
	if m != null and m.rolled:
		var g: String = grade_text(m)
		if m.role == "rush":
			match g:
				"DOMINANT WIN":
					delta = 0.6
					rattle = 0.4
					note = "Your pressure has the quarterback looking over his shoulder."
				"WIN":
					delta = 0.2
					rattle = 0.25
				"LOSS":
					delta = -0.1
					rattle = -0.05
				"BEATEN BADLY":
					delta = -0.4
					rattle = -0.15
		elif m.role == "block":
			match g:
				"DOMINANT WIN":
					delta = 0.6
				"WIN":
					delta = 0.2
				"LOSS":
					delta = -0.2
				"BEATEN BADLY":
					delta = -0.6
					note = "You get driven out of the play; the offense is rolling."
	if note.begins_with("You get driven out") and not (res.outcome == "run" and res.yards >= 4):
		note = ""      # driven out of the play, but the run went nowhere
	if res.outcome == "sack" and m != null and res.blame_slot == m.off_slot:
		delta += 0.9
		rattle += 0.5
		note = "Your sack swings the momentum to the defense!"
	if res.outcome == "run" and res.yards < 0 and res.tackler_slot == slot:       # only when HE made the tackle for loss
		delta += 0.5
		note = "Your tackle for loss fires up the defense!"
	if res.penalty_def == slot and res.penalty_kind == "offside":
		delta -= 1.0
		note = "Your offside penalty gives the offense a free five yards."
	if res.outcome == "run" and res.yards >= 10 and m != null and not you_won(m):
		delta -= 0.3
	return {"delta": delta, "note": note, "flavor": rattle}
