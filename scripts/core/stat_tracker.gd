class_name StatTracker
extends RefCounted
## Box-score style team stats for the end-of-game recap.

var teams: Dictionary = {}   # team id -> Dictionary of counters
var players: Dictionary = {}   # "TEAM:name" -> per-player box-score line


func _init(ids: Array) -> void:
	for id in ids:
		teams[String(id)] = {
			"plays": 0, "rush_att": 0, "rush_yds": 0, "pass_att": 0, "pass_comp": 0,
			"pass_yds": 0, "sacks_taken": 0, "sack_yds": 0, "ints": 0, "fumbles_lost": 0,
			"penalties": 0, "pen_yds": 0, "dpi": 0, "dpi_yds": 0, "opi": 0, "first_downs": 0, "first_downs_pen": 0, "explosive": 0, "explosive_run": 0, "explosive_pass": 0,
			"n_pass": 0, "epa_pass": 0.0, "succ_pass": 0, "n_rush": 0, "epa_rush": 0.0, "succ_rush": 0, "epa_pen": 0.0, "n_st": 0, "epa_st": 0.0,
			"sp_pass": 0.0, "e_pass": 0.0, "sp_rush": 0.0, "e_rush": 0.0,
			"ol_pp": 0, "ol_pp_press": 0,
			"third_att": 0, "third_conv": 0, "fourth_att": 0, "fourth_conv": 0,
			"scrambles": 0, "scramble_yds": 0,
		}


const OL_SLOTS: Array = ["LT", "LG", "C", "RG", "RT"]


## Is this matchup an offensive lineman's pass-protection snap? (The NFL's "pressure rate allowed" = pressures / pass-blocking snaps,
## an OL stat: TE/RB/FB blocks are left out.) Every lineman's pass-pro assignment counts, a man dropping into coverage included (never
## rolled, always a win); an unblocked rusher (the QB's "escape" rep) is charged to no one.
static func is_pass_pro(m: Matchup) -> bool:
	return m.role == "rush" and m.off_player != null and OL_SLOTS.has(String(m.off_slot))


## Did the blocker allow a pressure on this pass-pro snap (a lost rep)?
static func pp_pressure(m: Matchup) -> bool:
	return m.rolled and not m.won


## "20.0 reps/pressure (5.0%)": pass-pro snaps per pressure allowed, and pressures as a share of snaps.
static func pp_text(reps: int, press: int) -> String:
	if reps <= 0:
		return "-"
	if press <= 0:
		return "%d reps, 0 pressures (0.0%%)" % reps
	return "%.1f reps/pressure (%.1f%%)" % [float(reps) / float(press), 100.0 * float(press) / float(reps)]


## "5/12 (42%)": conversions out of attempts; "0/0 (-)" with none.
static func conv_text(conv: int, att: int) -> String:
	if att <= 0:
		return "0/0 (-)"
	return "%d/%d (%d%%)" % [conv, att, roundi(100.0 * float(conv) / float(att))]


## "7 of 64 (10.9%)": explosive plays out of runs and dropbacks (sacks count, penalty snaps do not); "0 of 0 (-)" with none.
static func expl_text(expl: int, plays: int) -> String:
	if plays <= 0:
		return "0 of 0 (-)"
	return "%d of %d (%.1f%%)" % [expl, plays, 100.0 * float(expl) / float(plays)]


## A 3rd or 4th down snap (a fake punt or field goal counts on 4th down, like the NFL; a snap wiped out by a penalty does not).
## Converted = a first down or a touchdown for the same offense.
func record_down_conversion(off_id: String, pre_down: int, converted: bool) -> void:
	if pre_down != 3 and pre_down != 4:
		return
	var k: String = "third" if pre_down == 3 else "fourth"
	bump(off_id, k + "_att")
	if converted:
		bump(off_id, k + "_conv")


func _line(p: Player) -> Dictionary:
	var k: String = "%s:%s" % [p.team_id, p.full_name]
	if not players.has(k):
		players[k] = {"name": p.full_name, "team": p.team_id, "pos": p.pos, "pass_att": 0, "pass_cmp": 0, "pass_yds": 0,
				"pass_td": 0, "ints": 0, "rush_att": 0, "rush_yds": 0, "rush_td": 0, "tgt": 0, "rec": 0, "rec_yds": 0,
				"rec_td": 0, "sacks": 0.0, "def_ints": 0, "sacked": 0,
				"solo": 0, "ast": 0, "tfl": 0.0, "stf": 0.0, "pd": 0, "ff": 0, "fr": 0, "sack_yds": 0.0, "drops": 0, "inacc": 0, "scrambles": 0, "scr_yds": 0, "fum": 0, "fum_lost": 0,
				"pen": 0, "pen_yds": 0, "dpi": 0, "opi": 0}
	return players[k]


func _add_p(p: Player, key: String, v: float) -> void:
	if p == null:
		return
	var d: Dictionary = _line(p)
	d[key] = float(d[key]) + v


## NFL-style defensive credit for one snap: solo and assisted tackles, tackles for loss, run stuffs, sacks (with
## halves), passes defensed (an interception counts as one too), forced fumbles and recoveries.
func _credit_defense(def_team: Team, ctx: PlayContext, res: PlayResult) -> void:
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	var shared: bool = not res.assist_slots.is_empty()
	if ["run", "fumble_lost", "complete"].has(res.outcome) and not res.touchdown and res.tackler_slot != "":
		var pl: Array = [res.tackler_slot]
		pl.append_array(res.assist_slots)
		for s in pl:
			var p: Player = def_team.player_at(String(s))
			if shared:
				_bump_p(p, "ast")
			else:
				_bump_p(p, "solo")
			if res.yards < 0:
				_add_p(p, "tfl", 0.5 if shared else 1.0)
			elif res.yards == 0 and is_run:
				_add_p(p, "stf", 0.5 if shared else 1.0)
	for s2 in res.sack_credits:
		var v: float = float(res.sack_credits[s2])
		var sp: Player = def_team.player_at(String(s2))
		_add_p(sp, "sacks", v)
		_add_p(sp, "sack_yds", -float(res.yards) * v)      # (a sack is not also a tackle for loss: the NFL counts them separately)
		if v >= 1.0:
			_bump_p(sp, "solo")
		else:
			_bump_p(sp, "ast")
	if res.outcome == "incomplete" and res.defended_by != "":
		_bump_p(def_team.player_at(res.defended_by), "pd")
	if res.outcome == "interception":
		if res.int_by != "":
			_bump_p(def_team.player_at(res.int_by), "pd")
		else:
			for m in res.matchups:
				if m.role == "route" and m.off_slot == res.target_slot:
					_bump_p(m.def_player, "pd")
					break
	if res.forced_by != "":
		_bump_p(def_team.player_at(res.forced_by), "ff")
	if res.recovered_by != "":
		_bump_p(def_team.player_at(res.recovered_by), "fr")


func _bump_p(p: Player, key: String, n: int = 1) -> void:
	if p == null:
		return
	var d: Dictionary = _line(p)
	d[key] = int(d[key]) + n


## Per-player box score lines (passing, rushing, receiving, sacks, interceptions).
func record_players(off: Team, def_team: Team, ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage":
		return
	_credit_defense(def_team, ctx, res)
	var qb: Player = off.player_at("QB")
	var tgt: Player = off.player_at(res.target_slot) if res.target_slot != "" else null
	var fs: String = res.fumbler_slot()      # scrimmage fumbles, by the man who put it on the ground (return fumbles are kept apart, as "fumbles")
	if fs != "":
		_bump_p(off.player_at(fs), "fum")
		if res.outcome == "fumble_lost":
			_bump_p(off.player_at(fs), "fum_lost")
	if res.outcome == "penalty":      # the man flagged (a holding or OPI on the offense, offside or DPI on the defense)
		var fp: Player = def_team.player_at(res.penalty_def) if res.penalty_on_defense() else off.player_at(res.penalty_slot)
		_bump_p(fp, "pen")
		_bump_p(fp, "pen_yds", penalty_yards(ctx, res))
		if res.penalty_kind == "pi" or res.penalty_kind == "opi":
			_bump_p(fp, "dpi" if res.penalty_kind == "pi" else "opi")
	match res.pass_outcome():
		"run":
			var rb: Player = off.player_at(res.carrier_slot if res.carrier_slot != "" else "RB")
			_bump_p(rb, "rush_att")
			_bump_p(rb, "rush_yds", res.yards)
			if res.touchdown:
				_bump_p(rb, "rush_td")
			if res.scramble:      # (also in his rushing line, as the NFL books it)
				_bump_p(rb, "scrambles")
				_bump_p(rb, "scr_yds", res.yards)
		"complete":
			_bump_p(qb, "pass_att")
			_bump_p(qb, "pass_cmp")
			_bump_p(qb, "pass_yds", res.yards)
			_bump_p(tgt, "tgt")
			_bump_p(tgt, "rec")
			_bump_p(tgt, "rec_yds", res.yards)
			if res.touchdown:
				_bump_p(qb, "pass_td")
				_bump_p(tgt, "rec_td")
		"incomplete":
			_bump_p(qb, "pass_att")
			_bump_p(tgt, "tgt")
			if res.miss_reason == "dropped":
				_bump_p(tgt, "drops")
			elif res.miss_reason != "":
				_bump_p(qb, "inacc")
		"interception":
			_bump_p(qb, "pass_att")
			_bump_p(qb, "ints")
			_bump_p(tgt, "tgt")
			if res.int_by != "":
				_bump_p(def_team.player_at(res.int_by), "def_ints")
			else:
				for m in res.matchups:
					if m.role == "route" and m.off_slot == res.target_slot:
						_bump_p(m.def_player, "def_ints")
		"sack", "fumble_lost":
			if String(ctx.off_call["type"]) == "pass":
				_bump_p(qb, "sacked")
			else:
				var rb2: Player = off.player_at(res.carrier_slot if res.carrier_slot != "" else "RB")      # (the quarterback on his own run)
				_bump_p(rb2, "rush_att")
				_bump_p(rb2, "rush_yds", res.yards)


## The yards a scrimmage penalty really moved the ball (half the distance near a goal line; a pass interference spot foul).
static func penalty_yards(ctx: PlayContext, res: PlayResult) -> int:
	return absi(GameState.penalty_spot(ctx.ball_on, res.yards, res.penalty_kind == "pi") - ctx.ball_on)


## Short lines for the live panel: one team's notable players so far.
func live_lines(team_id: String) -> Array:
	var rows: Array = []
	for k in players:
		var d: Dictionary = players[k]
		if String(d["team"]) == team_id:
			rows.append(d)
	var out: Array = []
	var best: Dictionary = {}
	for d in rows:
		if int(d["pass_att"]) > 0 and (best.is_empty() or int(d["pass_att"]) > int(best["pass_att"])):
			best = d
	if not best.is_empty():
		var s: String = "%s  %d/%d, %d yds" % [best["name"], best["pass_cmp"], best["pass_att"], best["pass_yds"]]
		if int(best["pass_td"]) > 0:
			s += ", %d TD" % int(best["pass_td"])
		if int(best["ints"]) > 0:
			s += ", %d INT" % int(best["ints"])
		out.append(s)
	var rush: Array = rows.filter(func(d): return int(d["rush_att"]) > 0)
	rush.sort_custom(func(a, b): return int(a["rush_yds"]) > int(b["rush_yds"]))
	for d in rush.slice(0, 2):
		out.append("%s  %d car, %d yds%s%s" % [d["name"], d["rush_att"], d["rush_yds"], (", %d TD" % int(d["rush_td"])) if int(d["rush_td"]) > 0 else "", _fum_text(d)])
	var rec: Array = rows.filter(func(d): return int(d["tgt"]) > 0)
	rec.sort_custom(func(a, b): return int(a["rec_yds"]) > int(b["rec_yds"]) or (int(a["rec_yds"]) == int(b["rec_yds"]) and int(a["rec"]) > int(b["rec"])))
	for d in rec.slice(0, 3):
		out.append("%s  %d/%d tgt, %d yds%s%s" % [d["name"], d["rec"], d["tgt"], d["rec_yds"], (", %d TD" % int(d["rec_td"])) if int(d["rec_td"]) > 0 else "", _fum_text(d)])
	var dfn: Array = rows.filter(func(d): return float(d["sacks"]) > 0.0 or int(d["def_ints"]) > 0)
	dfn.sort_custom(func(a, b): return int(a["sacks"]) + 2 * int(a["def_ints"]) > int(b["sacks"]) + 2 * int(b["def_ints"]))
	for d in dfn.slice(0, 2):
		var parts: Array = []
		if int(d["sacks"]) > 0:
			parts.append("%d sack%s" % [d["sacks"], "" if int(d["sacks"]) == 1 else "s"])
		if int(d["def_ints"]) > 0:
			parts.append("%d INT" % int(d["def_ints"]))
		out.append("%s  %s" % [d["name"], ", ".join(parts)])
	return out


## ", 1 FUM (lost)" for a live-panel line, "" when he has not fumbled.
static func _fum_text(d: Dictionary) -> String:
	var f: int = int(d.get("fum", 0))
	if f == 0:
		return ""
	var l: int = int(d.get("fum_lost", 0))
	return ", %d FUM%s" % [f, "" if l == 0 else (" (lost)" if l == f and f == 1 else " (%d lost)" % l)]


func bump(team_id: String, key: String, n: int = 1) -> void:
	teams[team_id][key] = int(teams[team_id][key]) + n


## Expected points added by a snap, kept by kind of call (sacks and scrambles count as passes; penalties are kept apart). A play is a success when
## it added points.
func record_epa(off_id: String, ctx: PlayContext, res: PlayResult, _down: int) -> void:
	var t: Dictionary = teams[off_id]
	if ctx.kind != "scrimmage":      # punts and field goals: kept apart (they are not passes or rushes), so that all plays together average out
		t["n_st"] = int(t["n_st"]) + 1
		t["epa_st"] = float(t["epa_st"]) + res.epa
		return
	if res.outcome == "penalty":
		t["epa_pen"] = float(t["epa_pen"]) + res.epa
		return
	var k: String = "rush" if String(ctx.off_call["type"]) == "run" else "pass"
	t["n_" + k] = int(t["n_" + k]) + 1
	t["epa_" + k] = float(t["epa_" + k]) + res.epa
	if res.epa > 0.0:
		t["succ_" + k] = int(t["succ_" + k]) + 1
	# the DVOA-style value of the play and what an average team earns from the same down and distance (see DvoaModel)
	t["sp_" + k] = float(t["sp_" + k]) + DvoaModel.play_value(ctx.down, ctx.to_go, res.outcome, res.yards, res.touchdown)
	t["e_" + k] = float(t["e_" + k]) + DvoaModel.expected(k, ctx.down, ctx.to_go)


func record(off_id: String, ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage":
		return
	bump(off_id, "plays")
	for m in res.matchups:
		var mm: Matchup = m
		if not is_pass_pro(mm):
			continue
		bump(off_id, "ol_pp")
		if pp_pressure(mm):
			bump(off_id, "ol_pp_press")
	# explosive = run of 10+ or completion of 20+ (the NFL big-play definition: gains from scrimmage only, so a long pass interference
	# flag is a penalty, not an explosive play). A scramble of 10+ is a run of 10+, kept on the pass side: it was a dropback, and the
	# pass rate is out of dropbacks (n_pass)
	var is_run: bool = String(ctx.off_call["type"]) == "run"
	if res.outcome == "run" and res.yards >= 10:
		bump(off_id, "explosive")
		bump(off_id, "explosive_pass" if res.scramble else "explosive_run")
	elif res.pass_outcome() == "complete" and res.yards >= 20:      # (a catch fumbled away still gained the yards)
		bump(off_id, "explosive")
		bump(off_id, "explosive_pass")
	if res.scramble:      # also in the rushing totals below
		bump(off_id, "scrambles")
		bump(off_id, "scramble_yds", res.yards)
	match res.outcome:
		"run":
			bump(off_id, "rush_att")
			bump(off_id, "rush_yds", res.yards)
		"complete":
			bump(off_id, "pass_att")
			bump(off_id, "pass_comp")
			bump(off_id, "pass_yds", res.yards)
		"incomplete":
			bump(off_id, "pass_att")
		"interception":
			bump(off_id, "pass_att")
			bump(off_id, "ints")
		"sack":
			bump(off_id, "sacks_taken")
			bump(off_id, "sack_yds", res.yards)
		"fumble_lost":
			bump(off_id, "fumbles_lost")
			if res.rec_fumble:      # the catch stands: a completion and its yards, then the fumble
				bump(off_id, "pass_att")
				bump(off_id, "pass_comp")
				bump(off_id, "pass_yds", res.yards)
			elif not res.sack_credits.is_empty():      # a strip sack the defense took: still a sack, and its yards
				bump(off_id, "sacks_taken")
				bump(off_id, "sack_yds", res.yards)
			elif is_run:
				bump(off_id, "rush_att")
				bump(off_id, "rush_yds", res.yards)
			else:
				bump(off_id, "sacks_taken")
				bump(off_id, "sack_yds", res.yards)
		"penalty":      # charged to the team that fouled, with the yards it really cost (see penalty_yards)
			var on_def: bool = res.penalty_on_defense()
			var foul_id: String = ctx.def_team.id if on_def else off_id
			var py: int = penalty_yards(ctx, res)
			bump(foul_id, "penalties")
			bump(foul_id, "pen_yds", py)
			if res.penalty_kind == "pi":
				bump(foul_id, "dpi")
				bump(foul_id, "dpi_yds", py)
			elif res.penalty_kind == "opi":
				bump(foul_id, "opi")


## "21 (2 by penalty)": first downs, with the ones a defensive penalty gave.
static func _fd_text(t: Dictionary) -> String:
	var p: int = int(t.get("first_downs_pen", 0))
	return str(t["first_downs"]) if p == 0 else "%d (%d by penalty)" % [int(t["first_downs"]), p]


## "2 for 37 yds / 1": defensive pass interference flags committed (and the yards they gave up), then offensive ones.
static func pi_text(t: Dictionary) -> String:
	return "%d for %d yds / %d" % [int(t.get("dpi", 0)), int(t.get("dpi_yds", 0)), int(t.get("opi", 0))]


## Rows of [label, value_for_a, value_for_b].
func team_rows(a: Team, b: Team, score: Dictionary) -> Array:
	var rows: Array = []
	var sa: Dictionary = teams[a.id]
	var sb: Dictionary = teams[b.id]
	rows.append(["Points", str(score[a.id]), str(score[b.id])])
	rows.append(["Total yards", str(_total(sa)), str(_total(sb))])
	rows.append(["Plays", str(sa["plays"]), str(sb["plays"])])
	rows.append(["First downs", _fd_text(sa), _fd_text(sb)])
	rows.append(["3rd down conversions", conv_text(int(sa["third_conv"]), int(sa["third_att"])), conv_text(int(sb["third_conv"]), int(sb["third_att"]))])
	rows.append(["4th down conversions", conv_text(int(sa["fourth_conv"]), int(sa["fourth_att"])), conv_text(int(sb["fourth_conv"]), int(sb["fourth_att"]))])
	rows.append(["Explosive plays (run 10+, pass 20+)", expl_text(int(sa["explosive"]), int(sa["n_pass"]) + int(sa["n_rush"])),
			expl_text(int(sb["explosive"]), int(sb["n_pass"]) + int(sb["n_rush"]))])
	rows.append(["Rushing", _rush(sa), _rush(sb)])
	rows.append(["QB scrambles", "%d for %d yds" % [sa["scrambles"], sa["scramble_yds"]], "%d for %d yds" % [sb["scrambles"], sb["scramble_yds"]]])
	rows.append(["Passing", _pass(sa), _pass(sb)])
	rows.append(["Sacks taken", "%d (%d yds)" % [sa["sacks_taken"], -int(sa["sack_yds"])],
			"%d (%d yds)" % [sb["sacks_taken"], -int(sb["sack_yds"])]])
	rows.append(["OL pass protection", pp_text(int(sa["ol_pp"]), int(sa["ol_pp_press"])), pp_text(int(sb["ol_pp"]), int(sb["ol_pp_press"]))])
	rows.append(["Interceptions thrown", str(sa["ints"]), str(sb["ints"])])
	rows.append(["Fumbles lost", str(sa["fumbles_lost"]), str(sb["fumbles_lost"])])
	rows.append(["Penalties", "%d-%d" % [sa["penalties"], sa["pen_yds"]],
			"%d-%d" % [sb["penalties"], sb["pen_yds"]]])
	rows.append(["Pass interference (DPI / OPI)", pi_text(sa), pi_text(sb)])
	rows.append(["EPA per play (pass / rush / all)", _epa_text(sa), _epa_text(sb)])
	rows.append(["Success rate (pass / rush / all)", succ_text(sa), succ_text(sb)])
	return rows


## "48% / 41% / 45%": the share of dropbacks, runs and both that added points (EPA > 0; sacks and scrambles count as dropbacks, penalty snaps
## and two-point tries do not), "-" for a kind with no plays.
static func succ_text(s: Dictionary) -> String:
	var np: int = int(s["n_pass"])
	var nr: int = int(s["n_rush"])
	var sp: int = int(s["succ_pass"])
	var sr: int = int(s["succ_rush"])
	var f := func(part: int, whole: int) -> String: return "-" if whole <= 0 else "%d%%" % roundi(100.0 * float(part) / float(whole))
	return "%s / %s / %s" % [f.call(sp, np), f.call(sr, nr), f.call(sp + sr, np + nr)]


func _epa_text(s: Dictionary) -> String:
	var np: int = int(s["n_pass"])
	var nr: int = int(s["n_rush"])
	return "%+.2f / %+.2f / %+.2f" % [float(s["epa_pass"]) / float(maxi(np, 1)), float(s["epa_rush"]) / float(maxi(nr, 1)),
			(float(s["epa_pass"]) + float(s["epa_rush"])) / float(maxi(np + nr, 1))]


func _total(s: Dictionary) -> int:
	return int(s["rush_yds"]) + int(s["pass_yds"]) + int(s["sack_yds"])


func _rush(s: Dictionary) -> String:
	var att: int = int(s["rush_att"])
	var ypc: float = float(s["rush_yds"]) / float(maxi(att, 1))
	return "%d-%d (%.1f ypc)" % [att, s["rush_yds"], ypc]


func _pass(s: Dictionary) -> String:
	return "%d/%d, %d yds" % [s["pass_comp"], s["pass_att"], s["pass_yds"]]
