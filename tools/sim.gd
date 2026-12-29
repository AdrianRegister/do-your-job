extends SceneTree
## Headless balance check: godot --headless --path . --script res://tools/sim.gd
## Plays N full games with no human input and compares against NFL benchmarks.
## PRESET=full godot ... -- [games]: plays the 32-team career rosters instead of the six Quick Game teams (tools/world_teams.gd),
## every team home and away in turn, with regular-season overtime and home stadiums.

const WorldTeams = preload("res://tools/world_teams.gd")

var GAMES: int = 480
var by_form: Dictionary = {}
var by_pers: Dictionary = {}
var by_qb: Dictionary = {}
var by_form_pass: Dictionary = {}   # formation -> [attempts, completions, yards]
var by_play: Dictionary = {}   # id -> {n, yds, expl, comp, att}
var sit_pass: Dictionary = {}   # situation label -> [pass plays, plays]
var by_call: Dictionary = {}    # defense call id -> {n, pass, att, comp, yds, sacks, ints, run, run_yds, expl}
var by_front: Dictionary = {}   # front id -> {n, run, run_yds}
var by_rushers: Dictionary = {}   # number of rushers -> [dropbacks, yards, sacks, completions, attempts]
var db_blitz_n: float = 0.0
var motion_n: float = 0.0
var motion_man: float = 0.0
var motion_follow: float = 0.0
var shift_n: float = 0.0
var shift_caught_n: float = 0.0
var motion_by_id: Dictionary = {}
var snaps_n: float = 0.0
var option_n: float = 0.0
var option_keep: float = 0.0
var option_keep_yds: float = 0.0
var option_hand_yds: float = 0.0
var pass_n: float = 0.0
var tgt_group: Dictionary = {}   # WR / TE / RB -> targets
var tgt_total: float = 0.0
var tgt_slots: Dictionary = {}   # WR1 / WR2 / WR3 / TE / RB -> targets (by base slot)

# NFL benchmarks: 2023-2025 regular-season means, per team unless noted (nflverse play-by-play, cross-checked with ESPN;
# see .claude/skills/nfl-stats/references/benchmarks.md). ypc counts scrambles like the official stat (the sim books them as runs).
const NFL := {
	"ypc": 4.32, "comp": 64.6, "ypa": 7.05, "sack_rate": 7.0, "int_rate": 2.2, "pass_rate": 60.6,
	"ypp": 5.32, "third": 39.3, "ppd": 2.0, "fum_lost": 0.44, "first_downs": 19.4,
	"run10": 10.3, "run20": 2.2, "run40": 0.48, "pass20": 8.9, "pass40": 1.37, "explosive": 9.7,
	"holds": 1.15, "offside": 0.49, "dpi": 0.51, "opi": 0.12, "pd": 4.3, "scramble": 5.2, "rz_td": 56.6,
}

# Snap share of starters we expect (fraction of their unit's snaps), by slot group
const SNAP_TARGET := {"OL": 0.97, "QB": 1.0, "RB": 0.62, "WR": 0.85, "TE": 0.75, "DL": 0.68, "LB": 0.90, "CB": 0.97, "S": 0.98}


func _group(slot: String) -> String:
	if slot in ["LT", "LG", "C", "RG", "RT"]:
		return "OL"
	if slot.begins_with("WR"):
		return "WR"
	if slot.begins_with("DE") or slot.begins_with("DT"):
		return "DL"
	if slot.begins_with("LB"):
		return "LB"
	if slot.begins_with("CB"):
		return "CB"
	if slot.begins_with("S_"):
		return "S"
	return slot


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	if cl.size() > 0:
		GAMES = int(cl[0])
	var teams: Dictionary = WorldTeams.load_teams()
	print("teams: %s (%d)" % [WorldTeams.label(), teams.size()])
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var ids: Array = teams.keys()
	ids.sort()
	var pairs: Array = []   # every ordered pairing (home, away) so all teams get used
	if WorldTeams.active():
		# many teams: a rotation (game g: team g % n at home against the next opponent in its rotation), so a short run still uses every team
		for g0 in maxi(GAMES, 1):
			var hi: int = g0 % ids.size()
			pairs.append([ids[hi], WorldTeams.opponent(ids, hi, g0 / ids.size())])
	else:
		for a in ids:
			for b in ids:
				if a != b:
					pairs.append([a, b])

	var runs := 0
	var pen_kind: Dictionary = {}   # penalty_kind ("" = holding) -> count
	var run10 := 0
	var run20 := 0
	var run40 := 0
	var pass20 := 0
	var pass40 := 0
	var sum_adv := 0.0
	var n_adv := 0
	var dc_reads := 0
	var audibles := 0
	var scrim_off := 0
	var run_yds := 0
	var att := 0           # pass attempts (excl. sacks)
	var comps := 0
	var pass_yds := 0
	var sacks := 0
	var ints := 0
	var fumbles := 0
	var holds := 0
	var scrim := 0
	var total_yds := 0
	var pts := 0
	var third_tot := 0
	var third_conv := 0
	var rz_drives := 0     # drives that reached the opponent's 20, and how many of them ended in a touchdown
	var rz_tds := 0
	var drive_pts: Array = [0, 0, 0]   # drives ending with a touchdown, a field goal, no score
	var third_by: Dictionary = {}   # distance class -> [3rd downs, conversions]
	var drives := 0
	var firsts := 0
	var subs := 0
	var rep_w := 0
	var reps := 0
	var rep_p := 0.0
	var starter_snaps: Dictionary = {}
	var unit_snaps: Dictionary = {}
	var user_snaps := 0
	var bench_snaps := 0
	var scrambles := 0     # pass plays the quarterback ran himself (booked as runs, like the official stat; dropbacks for the pass rate)
	var pd_total := 0      # passes defensed (the tracker's count: breakups and interceptions, as the NFL counts them)
	var ties := 0
	var ot_games := 0

	for g in GAMES:
		var gs := GameState.new()
		var pr: Array = pairs[g % pairs.size()]
		gs.start(teams[pr[0]], teams[pr[1]], pb, WorldTeams.game_options())
		WorldTeams.set_site(gs, String(pr[0]))
		var role: PlayerRole = RoleRegistry.create("OL", gs.user_team, "LG")
		gs.role = role
		var guard := 0
		var last_off: Team = null
		var dr_start: int = 0      # the driving team's points when its drive began
		var dr_rz: bool = false
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			subs += gs.sub_log.size()
			if gs.offense != last_off:
				if last_off != null:
					var got: int = int(gs.score[last_off.id]) - dr_start
					drive_pts[0 if got >= 6 else (1 if got >= 3 else 2)] += 1
					if dr_rz:
						rz_drives += 1
						rz_tds += 1 if got >= 6 else 0
				dr_start = int(gs.score[gs.offense.id])
				dr_rz = false
				drives += 1
				last_off = gs.offense
			var m: Matchup = role.primary_matchup(ctx)
			var res: PlayResult = gs.execute(ctx)
			if m != null and m.rolled:
				reps += 1
				rep_p += role.your_win_prob(m)
				if role.you_won(m):
					rep_w += 1
			if ctx.kind == "scrimmage" and gs.ball_on >= 80 and not ctx.conversion:
				dr_rz = true
			if ctx.kind == "scrimmage":
				scrim += 1
				_mix(ctx, res)
				sum_adv += ctx.scheme_adv
				n_adv += 1
				if ctx.dc_read:
					dc_reads += 1
				if ctx.audible:
					audibles += 1
				for t in [ctx.off_team, ctx.def_team]:
					var side: String = "offense" if t == ctx.off_team else "defense"
					for s in (t as Team).unit_slots(side):
						var grp: String = _group(String(s))
						unit_snaps[grp] = int(unit_snaps.get(grp, 0)) + 1
						if (t as Team).players[s] == (t as Team).starters[s]:
							starter_snaps[grp] = int(starter_snaps.get(grp, 0)) + 1
			match res.outcome:
				"run":
					runs += 1
					scrambles += 1 if res.scramble else 0
					run_yds += res.yards
					total_yds += res.yards
					run10 += 1 if res.yards >= 10 else 0
					run20 += 1 if res.yards >= 20 else 0
					run40 += 1 if res.yards >= 40 else 0
				"complete":
					att += 1
					comps += 1
					pass_yds += res.yards
					total_yds += res.yards
					pass20 += 1 if res.yards >= 20 else 0
					pass40 += 1 if res.yards >= 40 else 0
				"incomplete":
					att += 1
				"sack":
					sacks += 1
					total_yds += res.yards
				"interception":
					att += 1
					ints += 1
				"fumble_lost":
					fumbles += 1
				"penalty":
					holds += 1
					pen_kind[res.penalty_kind] = int(pen_kind.get(res.penalty_kind, 0)) + 1
			var before_team: Team = gs.offense
			var before_down: int = gs.down
			var before_score: int = int(gs.score[before_team.id])      # (the offense's own points: a pick-six is not a conversion)
			var before_to_go: int = gs.to_go
			gs.apply_result(ctx, res)
			if ctx.kind == "scrimmage" and before_down == 3 and res.outcome != "penalty" and not ctx.conversion:
				third_tot += 1
				var tcls: String = Coordinator.distance_class(before_to_go)
				var tb: Array = third_by.get(tcls, [0, 0])
				tb[0] += 1
				if (gs.offense == before_team and gs.down == 1) or int(gs.score[before_team.id]) > before_score:
					third_conv += 1
					tb[1] += 1
				third_by[tcls] = tb
		pts += int(gs.score[gs.user_team.id]) + int(gs.score[gs.opp_team.id])
		for pk in gs.tracker.players:
			pd_total += int(gs.tracker.players[pk].get("pd", 0))
		if int(gs.score[gs.user_team.id]) == int(gs.score[gs.opp_team.id]):
			ties += 1
		if gs.ot_periods > 0:
			ot_games += 1
		firsts += int(gs.tracker.teams[gs.user_team.id]["first_downs"]) + int(gs.tracker.teams[gs.opp_team.id]["first_downs"])
		bench_snaps += int(role.tally["bench_snaps"])
		user_snaps += int(role.tally["snaps"])

	var dropbacks: int = att + sacks
	var tm_games: float = float(GAMES) * 2.0
	print("games %d | snaps/game %.1f | points/game (both) %.1f | drives/team %.1f" % [GAMES, float(scrim) / GAMES, float(pts) / GAMES, float(drives) / tm_games])
	print("%-26s %8s %8s" % ["metric", "sim", "NFL"])
	_row("yards/carry", float(run_yds) / maxf(runs, 1), NFL["ypc"])
	_row("completion %", 100.0 * comps / maxf(att, 1), NFL["comp"])
	_row("yards/attempt", float(pass_yds) / maxf(att, 1), NFL["ypa"])
	_row("sack rate % (dropbacks)", 100.0 * sacks / maxf(dropbacks, 1), NFL["sack_rate"])
	_row("INT rate % (attempts)", 100.0 * ints / maxf(att, 1), NFL["int_rate"])
	# the NFL's pass rate counts scrambles as dropbacks (nflverse `pass`): (attempts + sacks + scrambles) / (those + designed runs)
	_row("pass rate % (of plays)", 100.0 * (dropbacks + scrambles) / maxf(runs + dropbacks, 1), NFL["pass_rate"])
	_row("scramble % of dropbacks", 100.0 * scrambles / maxf(dropbacks + scrambles, 1), NFL["scramble"])
	_row("yards/play", float(total_yds) / maxf(scrim, 1), NFL["ypp"])
	_row("run 10+ % of carries", 100.0 * run10 / maxf(runs, 1), NFL["run10"])
	_row("run 20+ % of carries", 100.0 * run20 / maxf(runs, 1), NFL["run20"])
	_row("run 40+ % of carries", 100.0 * run40 / maxf(runs, 1), NFL["run40"])
	_row("pass 20+ % of attempts", 100.0 * pass20 / maxf(att, 1), NFL["pass20"])
	_row("pass 40+ % of attempts", 100.0 * pass40 / maxf(att, 1), NFL["pass40"])
	_row("explosive % of snaps", 100.0 * (run10 + pass20) / maxf(scrim, 1), NFL["explosive"])
	print("avg scheme advantage (offense): %+.2f | DC read %.1f%% | OC audible %.1f%% of snaps" % [sum_adv / maxf(n_adv, 1), 100.0 * dc_reads / maxf(n_adv, 1), 100.0 * audibles / maxf(n_adv, 1)])
	_row("3rd down conv %", 100.0 * third_conv / maxf(third_tot, 1), NFL["third"])
	var tparts: Array = []
	for tc in ["short", "medium", "long"]:
		var tv: Array = third_by.get(tc, [0, 0])
		tparts.append("%s %.1f%% of 3rd downs, %.1f%% conv" % [tc, 100.0 * tv[0] / maxf(third_tot, 1), 100.0 * tv[1] / maxf(tv[0], 1)])
	print("   3rd downs/team/game %.1f (NFL 12.8) | %s | NFL 2023-25: short 28.7%% / 59.5%%, medium 31.8%% / 42.1%%, long 39.5%% / 22.4%%" % [third_tot / tm_games, " | ".join(tparts)])
	print("   (first downs: NFL 19.4 includes 1.75 a team game by penalty; 17.7 rushing + passing)")
	_row("points/drive", float(pts) / maxf(drives, 1), NFL["ppd"])
	_row("red-zone TD % (drives at the 20)", 100.0 * rz_tds / maxf(rz_drives, 1), NFL["rz_td"])
	var dsum: float = maxf(drive_pts[0] + drive_pts[1] + drive_pts[2], 1)
	print("   drives ending: TD %.1f%% | FG %.1f%% | no score %.1f%% (the last drive of each game is not counted) | points/team/game %.1f (NFL 22.6)" % [100.0 * drive_pts[0] / dsum, 100.0 * drive_pts[1] / dsum, 100.0 * drive_pts[2] / dsum, float(pts) / tm_games])
	_row("lost fumbles/team/game", float(fumbles) / tm_games, NFL["fum_lost"])
	_row("holds/team/game", float(pen_kind.get("", 0)) / tm_games, NFL["holds"])
	_row("def. offside/team/game", float(pen_kind.get("offside", 0)) / tm_games, NFL["offside"])
	_row("DPI/team/game", float(pen_kind.get("pi", 0)) / tm_games, NFL["dpi"])
	_row("OPI/team/game", float(pen_kind.get("opi", 0)) / tm_games, NFL["opi"])
	print("scrimmage penalties/team/game %.2f (NFL 6.4 of every kind; the engine has holding, offside, DPI and OPI only)" % [float(holds) / tm_games])
	_row("first downs/team/game", float(firsts) / tm_games, NFL["first_downs"])
	_row("passes defensed/team/game", float(pd_total) / tm_games, NFL["pd"])
	print("ties %.1f%% of games, overtime %.1f%% (NFL 2023-25: ties ~0.4%%, overtime ~5%%)" % [100.0 * ties / maxf(GAMES, 1), 100.0 * ot_games / maxf(GAMES, 1)])
	print("")
	print("starter snap share (sim vs target):")
	for grp in SNAP_TARGET:
		var share: float = float(starter_snaps.get(grp, 0)) / maxf(float(unit_snaps.get(grp, 1)), 1.0)
		print("  %-3s %5.1f%%   target %5.1f%%" % [grp, share * 100.0, float(SNAP_TARGET[grp]) * 100.0])
	print("subs/game %.1f | your LG snaps/game %.1f, bench %.1f | LG rep win %.1f%% (expected %.1f%%)" % [
		float(subs) / GAMES, float(user_snaps) / GAMES, float(bench_snaps) / GAMES,
		100.0 * rep_w / maxf(reps, 1), 100.0 * rep_p / maxf(reps, 1)])
	_print_mix()
	if cl.size() < 2:
		_coordinator_experiment(teams, pb)
	quit()


func _bumpd(d: Dictionary, k: String, v: float = 1.0) -> void:
	d[k] = float(d.get(k, 0.0)) + v


func _mix(ctx: PlayContext, res: PlayResult) -> void:
	_bumpd(by_form, ctx.formation)
	_bumpd(by_pers, ctx.personnel)
	_bumpd(by_qb, ctx.qb_class)
	_mix_defense(ctx, res)
	snaps_n += 1.0
	if not ctx.motion.is_empty():
		motion_n += 1.0
		motion_by_id[String(ctx.motion["id"])] = float(motion_by_id.get(String(ctx.motion["id"]), 0.0)) + 1.0
		if String(ctx.motion["tell"]) == "man":
			motion_man += 1.0
		if ctx.motion.has("follow"):
			motion_follow += 1.0
	if ctx.shifted_from != "":
		shift_n += 1.0
		if ctx.shift_caught:
			shift_caught_n += 1.0
	if ctx.off_call.has("option") or String(ctx.off_call.get("id", "")) == "read_option":
		option_n += 1.0
		if ctx.option_keep:
			option_keep += 1.0
			option_keep_yds += float(res.yards)
		else:
			option_hand_yds += float(res.yards)
	var id: String = String(ctx.off_call["id"])
	if not by_play.has(id):
		by_play[id] = {"n": 0.0, "yds": 0.0, "expl": 0.0, "succ": 0.0, "type": String(ctx.off_call["type"])}
	var e: Dictionary = by_play[id]
	e["n"] += 1.0
	if ["complete", "incomplete", "interception"].has(res.outcome):
		e["att"] = float(e.get("att", 0.0)) + 1.0
		var fe: Array = by_form_pass.get(ctx.formation, [0.0, 0.0, 0.0])
		fe[0] += 1.0
		if res.outcome == "complete":
			e["comp"] = float(e.get("comp", 0.0)) + 1.0
			fe[1] += 1.0
			fe[2] += float(res.yards)
		by_form_pass[ctx.formation] = fe
	var y: float = float(res.yards) if ["run", "complete", "sack", "fumble_lost"].has(res.outcome) else 0.0
	e["yds"] += y
	var run: bool = String(ctx.off_call["type"]) == "run"
	if (run and res.yards >= 10) or (not run and res.outcome == "complete" and res.yards >= 20):
		e["expl"] += 1.0
	var need: float = 0.4 if ctx.down == 1 else (0.5 if ctx.down == 2 else 1.0)
	if y >= need * float(ctx.to_go) and res.outcome != "penalty":
		e["succ"] += 1.0
	var lab: String = "%d&%s" % [mini(ctx.down, 3), "short" if ctx.to_go <= 3 else ("med" if ctx.to_go <= 7 else "long")]
	var a: Array = sit_pass.get(lab, [0.0, 0.0])
	a[1] += 1.0
	if not run:
		a[0] += 1.0
	sit_pass[lab] = a


func _mix_defense(ctx: PlayContext, res: PlayResult) -> void:
	var cid: String = String(ctx.def_call["id"])
	if not by_call.has(cid):
		by_call[cid] = {"n": 0.0, "pass": 0.0, "att": 0.0, "comp": 0.0, "yds": 0.0, "sacks": 0.0, "ints": 0.0, "run": 0.0, "run_yds": 0.0, "expl": 0.0}
	var e: Dictionary = by_call[cid]
	e["n"] += 1.0
	var fid: String = ctx.front
	if not by_front.has(fid):
		by_front[fid] = {"n": 0.0, "run": 0.0, "run_yds": 0.0}
	by_front[fid]["n"] += 1.0
	var run: bool = String(ctx.off_call["type"]) == "run"
	if run:
		e["run"] += 1.0
		e["run_yds"] += float(res.yards)
		by_front[fid]["run"] += 1.0
		by_front[fid]["run_yds"] += float(res.yards)
		return
	e["pass"] += 1.0
	pass_n += 1.0
	if res.target_slot != "" and ["complete", "incomplete", "interception"].has(res.outcome):
		var tg: String = "WR"
		if res.target_slot.begins_with("TE"):
			tg = "TE"
		elif res.target_slot == "RB" or res.target_slot == "FB":
			tg = "RB"
		tgt_group[tg] = float(tgt_group.get(tg, 0.0)) + 1.0
		tgt_total += 1.0
		var bs: String = ctx.base_o(res.target_slot)
		tgt_slots[bs] = float(tgt_slots.get(bs, 0.0)) + 1.0
	if res.outcome == "sack":
		e["sacks"] += 1.0
	if res.outcome == "interception":
		e["ints"] += 1.0
	if ["complete", "incomplete", "interception"].has(res.outcome):
		e["att"] += 1.0
	if res.outcome == "complete":
		e["comp"] += 1.0
	if res.explosive:
		e["expl"] += 1.0
	if res.outcome == "complete" or res.outcome == "sack":
		e["yds"] += float(res.yards)
	# how many rushed (the nominal zone drop of a linebacker does not count)
	var rushers: Dictionary = {}
	for m in ctx.matchups:
		if m.role != "rush":
			continue
		var pr: Dictionary = ctx.def_call.get("pass_pairs", {}).get(ctx.base_o(m.off_slot), {})
		if float(pr.get("mod", 0.0)) < 0.0 and not ctx.def_call.get("extra_pairs", {}).has(ctx.base_d(m.def_slot)):
			continue
		rushers[String(m.def_slot)] = true
	var nr: String = str(rushers.size())
	var re: Array = by_rushers.get(nr, [0.0, 0.0, 0.0, 0.0, 0.0])
	re[0] += 1.0
	re[1] += float(res.yards) if (res.outcome == "complete" or res.outcome == "sack") else 0.0
	re[2] += 1.0 if res.outcome == "sack" else 0.0
	re[3] += 1.0 if res.outcome == "complete" else 0.0
	re[4] += 1.0 if ["complete", "incomplete", "interception"].has(res.outcome) else 0.0
	by_rushers[nr] = re
	for ex in ctx.def_call.get("extra_pairs", {}):
		if ["CB_L", "CB_R", "S_F", "S_S"].has(String(ex)):
			db_blitz_n += 1.0
			break


func _print_defense_mix() -> void:
	var tot: float = 0.0
	for k in by_call:
		tot += float(by_call[k]["n"])
	print("")
	print("DEFENSIVE CALL MIX (share of snaps | pass: comp %, sack %, yards/dropback, explosive % | run: yards/carry):")
	for k in by_call:
		var e: Dictionary = by_call[k]
		print("  %-14s %5.1f%% | comp %5.1f  sack %4.1f  y/db %5.2f  expl %4.1f | ypc %4.2f" % [k, 100.0 * float(e["n"]) / tot,
				100.0 * float(e["comp"]) / maxf(float(e["att"]), 1.0), 100.0 * float(e["sacks"]) / maxf(float(e["pass"]), 1.0),
				float(e["yds"]) / maxf(float(e["pass"]), 1.0), 100.0 * float(e["expl"]) / maxf(float(e["pass"]), 1.0),
				float(e["run_yds"]) / maxf(float(e["run"]), 1.0)])
	print("FRONT MIX (share, yards/carry): ", ", ".join(by_front.keys().map(func(k): return "%s %.1f%% (%.2f)" % [k, 100.0 * float(by_front[k]["n"]) / tot, float(by_front[k]["run_yds"]) / maxf(float(by_front[k]["run"]), 1.0)])))
	var tr: float = 0.0
	for k in by_rushers:
		tr += float(by_rushers[k][0])
	print("PASS RUSH (dropbacks %, comp %, sack %, yards/dropback):")
	var ks: Array = by_rushers.keys()
	ks.sort()
	for k in ks:
		var a: Array = by_rushers[k]
		print("  %s rushers %5.1f%%  comp %5.1f  sack %4.1f  y/db %5.2f" % [k, 100.0 * a[0] / maxf(tr, 1.0), 100.0 * a[3] / maxf(a[4], 1.0), 100.0 * a[2] / maxf(a[0], 1.0), a[1] / maxf(a[0], 1.0)])
	var blitz_n: float = 0.0
	for k in by_rushers:
		if int(k) >= 5:
			blitz_n += float(by_rushers[k][0])
	print("BLITZ RATE (5+ rushers): %.1f%% of dropbacks (NFL 26%%); DB blitz %.1f%% of dropbacks (NFL ~4-6%%)" % [100.0 * blitz_n / maxf(tr, 1.0), 100.0 * db_blitz_n / maxf(pass_n, 1.0)])


func _print_mix() -> void:
	_print_defense_mix()
	print("TARGET MIX (NFL WR 59%, TE 23%, RB 18%): ", ", ".join(tgt_group.keys().map(func(k): return "%s %.1f%%" % [k, 100.0 * float(tgt_group[k]) / maxf(tgt_total, 1.0)])), " | by slot: ", ", ".join(tgt_slots.keys().map(func(k): return "%s %.1f%%" % [k, 100.0 * float(tgt_slots[k]) / maxf(tgt_total, 1.0)])))
	print("MOTION: %.1f%% of snaps | by type %s | against man %.0f%% (the man follows on %.0f%% of motions) | SHIFTS: %.1f%% of snaps, defense caught %.0f%%" % [
			100.0 * motion_n / maxf(snaps_n, 1.0), str(motion_by_id), 100.0 * motion_man / maxf(motion_n, 1.0), 100.0 * motion_follow / maxf(motion_n, 1.0),
			100.0 * shift_n / maxf(snaps_n, 1.0), 100.0 * shift_caught_n / maxf(shift_n, 1.0)])
	print("ZONE READ: %d snaps, QB keeps %.1f%% (%.2f yards on keeps, %.2f on handoffs)" % [int(option_n), 100.0 * option_keep / maxf(option_n, 1.0), option_keep_yds / maxf(option_keep, 1.0), option_hand_yds / maxf(option_n - option_keep, 1.0)])
	var tot: float = 0.0
	for k in by_form:
		tot += float(by_form[k])
	print("")
	print("FORMATION MIX (% of snaps):")
	for k in by_form:
		print("  %-14s %5.1f%%" % [k, 100.0 * float(by_form[k]) / tot])
	print("PERSONNEL MIX: ", ", ".join(by_pers.keys().map(func(k): return "%s %.1f%%" % [k, 100.0 * float(by_pers[k]) / tot])))
	print("QB DEPTH MIX: ", ", ".join(by_qb.keys().map(func(k): return "%s %.1f%%" % [k, 100.0 * float(by_qb[k]) / tot])))
	print("CONCEPTS (snap share, yards/play, success %, explosive %):")
	for id in by_play:
		var e: Dictionary = by_play[id]
		print("  %-14s %-4s %5.1f%%  %5.2f  %5.1f  %5.1f" % [id, e["type"], 100.0 * float(e["n"]) / tot, float(e["yds"]) / maxf(float(e["n"]), 1.0), 100.0 * float(e["succ"]) / maxf(float(e["n"]), 1.0), 100.0 * float(e["expl"]) / maxf(float(e["n"]), 1.0)])
	print("COMPLETION % BY CONCEPT: ", ", ".join(by_play.keys().filter(func(k): return float(by_play[k].get("att", 0.0)) > 0.0).map(func(k): return "%s %.1f" % [k, 100.0 * float(by_play[k].get("comp", 0.0)) / float(by_play[k]["att"])])))
	print("PASSING BY FORMATION (attempts, comp %, yards/attempt):")
	for k in by_form_pass:
		var a: Array = by_form_pass[k]
		print("  %-14s %6d  %5.1f  %5.2f" % [k, int(a[0]), 100.0 * a[1] / maxf(a[0], 1.0), a[2] / maxf(a[0], 1.0)])
	print("PASS RATE BY SITUATION:")
	var labs: Array = sit_pass.keys()
	labs.sort()
	for l in labs:
		print("  %-12s %5.1f%% pass (%d plays)" % [l, 100.0 * float(sit_pass[l][0]) / maxf(float(sit_pass[l][1]), 1.0), int(sit_pass[l][1])])


func _play_game(gs: GameState) -> void:
	var guard: int = 0
	while not gs.game_over and guard < 500:
		guard += 1
		var ctx: PlayContext = gs.prepare_play()
		var res: PlayResult = gs.execute(ctx)
		gs.apply_result(ctx, res)


## Average points scored by `scorer` against `other` (home/away alternating).
func _avg_score(teams: Dictionary, pb: Playbook, scorer: String, other: String, games: int) -> float:
	var total: int = 0
	for g in games:
		var gs := GameState.new()
		if g % 2 == 0:
			gs.start(teams[other], teams[scorer], pb)
		else:
			gs.start(teams[scorer], teams[other], pb)
		_play_game(gs)
		total += int(gs.score[scorer])
	return float(total) / float(games)


## Same two rosters, only one coordinator changed: how much does the coordinator matter?
func _coordinator_experiment(teams: Dictionary, pb: Playbook) -> void:
	var n: int = 240
	print("")
	print("COORDINATOR EXPERIMENT (same rosters, %d games each, points scored by KC)" % n)
	var phi: Team = teams["PHI"]
	var kc: Team = teams["KC"]
	var dc_c: float = phi.dc_calling
	var dc_a: float = phi.dc_adapt
	var base: float = _avg_score(teams, pb, "KC", "PHI", n)
	phi.dc_calling = 40.0
	phi.dc_adapt = 40.0
	var bad_dc: float = _avg_score(teams, pb, "KC", "PHI", n)
	phi.dc_calling = dc_c
	phi.dc_adapt = dc_a
	print("  PHI defense, real DC (%s %d/%d): KC scores %.1f | bad DC (40/40): KC scores %.1f  (%+.1f)" % [phi.dc_name, dc_c, dc_a, base, bad_dc, bad_dc - base])
	var oc_c: float = kc.oc_calling
	var oc_a: float = kc.oc_adapt
	kc.oc_calling = 40.0
	kc.oc_adapt = 40.0
	var bad_oc: float = _avg_score(teams, pb, "KC", "PHI", n)
	kc.oc_calling = 95.0
	kc.oc_adapt = 95.0
	var great_oc: float = _avg_score(teams, pb, "KC", "PHI", n)
	kc.oc_calling = oc_c
	kc.oc_adapt = oc_a
	print("  KC offense, real OC (%s %d/%d): %.1f | bad OC (40/40): %.1f (%+.1f) | elite OC (95/95): %.1f (%+.1f)" % [kc.oc_name, oc_c, oc_a, base, bad_oc, bad_oc - base, great_oc, great_oc - base])


func _row(label: String, sim_v: float, nfl_v: float) -> void:
	print("%-26s %8.2f %8.2f" % [label, sim_v, nfl_v])
