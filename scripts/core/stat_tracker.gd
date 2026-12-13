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
			"penalties": 0, "pen_yds": 0, "first_downs": 0, "explosive": 0,
			"n_pass": 0, "epa_pass": 0.0, "succ_pass": 0, "n_rush": 0, "epa_rush": 0.0, "succ_rush": 0, "epa_pen": 0.0, "n_st": 0, "epa_st": 0.0,
			"sp_pass": 0.0, "e_pass": 0.0, "sp_rush": 0.0, "e_rush": 0.0,
		}


func _line(p: Player) -> Dictionary:
	var k: String = "%s:%s" % [p.team_id, p.full_name]
	if not players.has(k):
		players[k] = {"name": p.full_name, "team": p.team_id, "pos": p.pos, "pass_att": 0, "pass_cmp": 0, "pass_yds": 0,
				"pass_td": 0, "ints": 0, "rush_att": 0, "rush_yds": 0, "rush_td": 0, "tgt": 0, "rec": 0, "rec_yds": 0,
				"rec_td": 0, "sacks": 0.0, "def_ints": 0, "sacked": 0,
				"solo": 0, "ast": 0, "tfl": 0.0, "stf": 0.0, "pd": 0, "ff": 0, "fr": 0, "sack_yds": 0.0, "drops": 0, "inacc": 0}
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
	match res.outcome:
		"run":
			var rb: Player = off.player_at(res.carrier_slot if res.carrier_slot != "" else "RB")
			_bump_p(rb, "rush_att")
			_bump_p(rb, "rush_yds", res.yards)
			if res.touchdown:
				_bump_p(rb, "rush_td")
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
				var rb2: Player = off.player_at("RB")
				_bump_p(rb2, "rush_att")
				_bump_p(rb2, "rush_yds", res.yards)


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
		out.append("%s  %d car, %d yds%s" % [d["name"], d["rush_att"], d["rush_yds"], (", %d TD" % int(d["rush_td"])) if int(d["rush_td"]) > 0 else ""])
	var rec: Array = rows.filter(func(d): return int(d["tgt"]) > 0)
	rec.sort_custom(func(a, b): return int(a["rec_yds"]) > int(b["rec_yds"]) or (int(a["rec_yds"]) == int(b["rec_yds"]) and int(a["rec"]) > int(b["rec"])))
	for d in rec.slice(0, 3):
		out.append("%s  %d/%d tgt, %d yds%s" % [d["name"], d["rec"], d["tgt"], d["rec_yds"], (", %d TD" % int(d["rec_td"])) if int(d["rec_td"]) > 0 else ""])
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


func bump(team_id: String, key: String, n: int = 1) -> void:
	teams[team_id][key] = int(teams[team_id][key]) + n


## Expected points added by a snap, kept by kind (sacks count as passes; penalties are kept apart). A play is a success when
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
	# explosive = run of 10+ or completion of 20+ (the NFL definition)
	if (res.outcome == "run" and res.yards >= 10) or (res.outcome == "complete" and res.yards >= 20):
		bump(off_id, "explosive")
	var is_run: bool = String(ctx.off_call["type"]) == "run"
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
			if is_run:
				bump(off_id, "rush_att")
				bump(off_id, "rush_yds", res.yards)
			else:
				bump(off_id, "sacks_taken")
				bump(off_id, "sack_yds", res.yards)
		"penalty":
			bump(off_id, "penalties")
			bump(off_id, "pen_yds", 10)


## Rows of [label, value_for_a, value_for_b].
func team_rows(a: Team, b: Team, score: Dictionary) -> Array:
	var rows: Array = []
	var sa: Dictionary = teams[a.id]
	var sb: Dictionary = teams[b.id]
	rows.append(["Points", str(score[a.id]), str(score[b.id])])
	rows.append(["Total yards", str(_total(sa)), str(_total(sb))])
	rows.append(["Plays", str(sa["plays"]), str(sb["plays"])])
	rows.append(["First downs", str(sa["first_downs"]), str(sb["first_downs"])])
	rows.append(["Explosive plays (run 10+, pass 20+)", str(sa["explosive"]), str(sb["explosive"])])
	rows.append(["Rushing", _rush(sa), _rush(sb)])
	rows.append(["Passing", _pass(sa), _pass(sb)])
	rows.append(["Sacks taken", "%d (%d yds)" % [sa["sacks_taken"], -int(sa["sack_yds"])],
			"%d (%d yds)" % [sb["sacks_taken"], -int(sb["sack_yds"])]])
	rows.append(["Interceptions thrown", str(sa["ints"]), str(sb["ints"])])
	rows.append(["Fumbles lost", str(sa["fumbles_lost"]), str(sb["fumbles_lost"])])
	rows.append(["Penalties", "%d-%d" % [sa["penalties"], sa["pen_yds"]],
			"%d-%d" % [sb["penalties"], sb["pen_yds"]]])
	rows.append(["EPA per play (pass / rush / all)", _epa_text(sa), _epa_text(sb)])
	return rows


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
