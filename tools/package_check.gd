extends SceneTree
## The defensive package mix (base / nickel / dime) on scrimmage snaps: league-wide, by offensive personnel and spread over teams,
## next to the NFL (nflverse participation 2023-25: defensive backs on the field, special teams left out). Also the corners'
## and safeties' blitzes a team-game and how often a linebacker plays the dime spot (CB4).
## PRESET=full godot --headless --path . --script res://tools/package_check.gd -- [games per team] [seed]

const WorldTeams = preload("res://tools/world_teams.gd")

## nflverse participation 2023-25 (mean of the three seasons): base includes the heavy (3-DB) looks, dime the 7-DB ones.
const NFL := {
	"all": {"base": 25.9, "nickel": 63.3, "dime": 10.8},
	"11": {"base": 5.0, "nickel": 79.6, "dime": 15.4},
	"12": {"base": 54.4, "nickel": 41.2, "dime": 3.8},
	"21": {"base": 60.7, "nickel": 37.5, "dime": 1.8},
	"13": {"base": 84.0, "nickel": 15.2, "dime": 1.1},
	"22": {"base": 84.5, "nickel": 14.0, "dime": 1.1},
	"team_nickel_sd": 11.8, "team_nickel_p10": 48.1, "team_nickel_p90": 78.3,
	"team_base_vs12_p10": 22.8, "team_base_vs12_p90": 77.3,
	"cb_blitz_per_tg": 1.70, "s_blitz_per_tg": 2.40,
}


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var per_team: int = int(cl[0]) if cl.size() > 0 else 4
	var seed: int = int(cl[1]) if cl.size() > 1 else 9000
	var teams: Dictionary = WorldTeams.load_teams()
	var ids: Array = teams.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var mix: Dictionary = {}          # personnel ("all", "11", ...) -> {package: snaps}
	var team_mix: Dictionary = {}     # team -> {package: snaps}
	var team_12: Dictionary = {}      # team -> {package: snaps} against 12 personnel
	var blitz: Dictionary = {"CB_out": 0, "CB3": 0, "CB4": 0, "S": 0, "LB": 0}
	var dime_snaps: int = 0
	var dime_lb: int = 0
	var team_games: int = 0
	var lean_rows: Array = []
	for i in ids.size():
		for g in per_team:
			var a: Team = teams[ids[i]]
			var b: Team = teams[WorldTeams.opponent(ids, i, g)]
			var gs := GameState.new()
			seed += 1
			gs.start(a, b, pb, WorldTeams.game_options().merged({"seed": seed}))
			WorldTeams.set_site(gs, a.id)
			var guard: int = 0
			while not gs.game_over and guard < 400:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				if ctx.kind == "scrimmage":
					var dt: String = ctx.def_team.id
					var pk: String = ctx.package
					for key in ["all", ctx.personnel]:
						if not mix.has(key):
							mix[key] = {}
						mix[key][pk] = int(mix[key].get(pk, 0)) + 1
					if not team_mix.has(dt):
						team_mix[dt] = {}
						team_12[dt] = {}
					team_mix[dt][pk] = int(team_mix[dt].get(pk, 0)) + 1
					if ctx.personnel == "12":
						team_12[dt][pk] = int(team_12[dt].get(pk, 0)) + 1
					if pk == "dime":
						dime_snaps += 1
						var c4: Player = ctx.def_team.player_at("CB4")
						if c4 != null and c4.pos == "LB":
							dime_lb += 1
					for m in ctx.matchups:
						var mm: Matchup = m
						if mm.role != "rush" or bool(mm.meta.get("dropping", false)):
							continue
						var s: String = mm.def_slot
						if s == "CB3" or s == "CB4":
							blitz[s] += 1
						elif s.begins_with("CB"):
							blitz["CB_out"] += 1
						elif s.begins_with("S_"):
							blitz["S"] += 1
						elif s.begins_with("LB"):
							blitz["LB"] += 1
				gs.apply_result(ctx, res)
			team_games += 2
	print("PACKAGE_CHECK %s | %d team-games" % [WorldTeams.label(), team_games])
	print("personnel  share   base  nickel  dime   | NFL base nickel dime")
	var all_n: float = float(_sum(mix["all"]))
	for key in ["all", "11", "12", "21", "13", "22"]:
		if not mix.has(key):
			continue
		var d: Dictionary = mix[key]
		var n: float = float(_sum(d))
		var nf: Dictionary = NFL.get(key, {})
		print("%-9s %5.1f%%  %5.1f  %5.1f  %5.1f   |   %5.1f  %5.1f  %5.1f" % [key, 100.0 * n / all_n, _p(d, "base"), _p(d, "nickel"), _p(d, "dime"),
				float(nf.get("base", 0)), float(nf.get("nickel", 0)), float(nf.get("dime", 0))])
	var nick: Array = []
	var b12: Array = []
	for t in team_mix:
		nick.append(_p(team_mix[t], "nickel"))
		if _sum(team_12[t]) > 0:
			b12.append(_p(team_12[t], "base"))
	nick.sort()
	b12.sort()
	print("team nickel share: sd %.1f (NFL %.1f) | p10 %.1f p90 %.1f (NFL %.1f / %.1f) | min %.1f max %.1f" % [_sd(nick), NFL["team_nickel_sd"],
			nick[nick.size() / 10], nick[9 * nick.size() / 10], NFL["team_nickel_p10"], NFL["team_nickel_p90"], nick[0], nick[-1]])
	print("team base vs 12: p10 %.1f p90 %.1f (NFL %.1f / %.1f)" % [b12[b12.size() / 10], b12[9 * b12.size() / 10], NFL["team_base_vs12_p10"], NFL["team_base_vs12_p90"]])
	var tg: float = float(team_games)
	var cb_all: float = float(int(blitz["CB_out"]) + int(blitz["CB3"]) + int(blitz["CB4"]))
	print("blitzes a team-game: CB %.2f (NFL %.2f; CB3 %.2f, CB4 %.2f, outside %.2f) | S %.2f (NFL %.2f) | LB %.2f" % [cb_all / tg, NFL["cb_blitz_per_tg"],
			float(blitz["CB3"]) / tg, float(blitz["CB4"]) / tg, float(blitz["CB_out"]) / tg, float(blitz["S"]) / tg, NFL["s_blitz_per_tg"], float(blitz["LB"]) / tg])
	print("dime snaps with a linebacker at CB4: %d of %d (%.1f%%)" % [dime_lb, dime_snaps, 100.0 * float(dime_lb) / float(maxi(dime_snaps, 1))])
	# why the teams differ: the DC's lean and the nickel edge (the nickel's NB overall - the Sam's LB overall)
	var xs_l: Array = []
	var xs_e: Array = []
	var ys: Array = []
	var rows: Array = []
	for t2 in team_mix:
		var tm: Team = teams[t2]
		xs_l.append(tm.dc_nickel_lean)
		xs_e.append(PackageRules.nickel_edge(tm))
		ys.append(_p(team_mix[t2], "nickel") + _p(team_mix[t2], "dime"))
		rows.append([String(t2), tm.dc_name, tm.dc_nickel_lean, PackageRules.nickel_edge(tm), _p(team_mix[t2], "base"), PackageRules.dime_lb(pb, tm)])
	print("team nickel + dime share vs the DC lean: corr %.2f | vs the nickel edge: corr %.2f" % [_corr(xs_l, ys), _corr(xs_e, ys)])
	rows.sort_custom(func(x, y): return float(x[4]) > float(y[4]))
	print("most base: " + ", ".join(rows.slice(0, 4).map(func(r): return "%s %.0f%% (lean %+.2f, edge %+.1f)" % [r[0], r[4], r[2], r[3]])))
	print("least base: " + ", ".join(rows.slice(rows.size() - 4).map(func(r): return "%s %.0f%% (lean %+.2f, edge %+.1f)" % [r[0], r[4], r[2], r[3]])))
	print("teams with a linebacker at the dime spot: " + ", ".join(rows.filter(func(r): return bool(r[5])).map(func(r): return String(r[0]))))
	quit()


func _sum(d: Dictionary) -> int:
	var n: int = 0
	for k in d:
		n += int(d[k])
	return n


func _p(d: Dictionary, k: String) -> float:
	return 100.0 * float(d.get(k, 0)) / float(maxi(_sum(d), 1))


func _corr(x: Array, y: Array) -> float:
	var n: float = float(x.size())
	var mx: float = 0.0
	var my: float = 0.0
	for i in x.size():
		mx += float(x[i]) / n
		my += float(y[i]) / n
	var sxy: float = 0.0
	var sxx: float = 0.0
	var syy: float = 0.0
	for i in x.size():
		sxy += (float(x[i]) - mx) * (float(y[i]) - my)
		sxx += pow(float(x[i]) - mx, 2)
		syy += pow(float(y[i]) - my, 2)
	return sxy / sqrt(maxf(sxx * syy, 1e-9))


func _sd(a: Array) -> float:
	var m: float = 0.0
	for v in a:
		m += float(v)
	m /= float(a.size())
	var s: float = 0.0
	for v in a:
		s += pow(float(v) - m, 2)
	return sqrt(s / float(a.size()))
