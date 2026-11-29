extends SceneTree
## Plays games as ONE safety until he has had N deep-help reps and reports every stat, plus what each help rep did to its play.
##   godot --headless --path . --script res://tools/help_reps.gd -- [reps=500] [slot=S_F] [overall=75] [stance=coach] [seed=1] [team=KC]
const DETAIL: Dictionary = {"S_F": "S", "S_S": "S"}
var teams: Dictionary
var pb: Playbook


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(a[0]) if a.size() > 0 else 500
	var slot: String = a[1] if a.size() > 1 else "S_F"
	var target: float = float(a[2]) if a.size() > 2 else 75.0
	var stance: String = a[3] if a.size() > 3 else "coach"
	var seed: int = int(a[4]) if a.size() > 4 else 1
	var team_id: String = a[5] if a.size() > 5 else "KC"
	teams = DataLoader.load_teams()
	pb = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var opps: Array = ids.filter(func(i): return i != team_id)
	var team: Team = teams[team_id]
	var pl: Player = team.player_at(slot)
	pl.stats = PlayerFactory.shift_to_overall(pl.stats, "S", target)
	var book: ChoiceBook = ChoiceBook.shared()
	var tally: Dictionary = {}
	var reps: Array = []
	var games: int = 0
	var grades: Array = []
	var pa: int = 0
	var wins: int = 0
	while reps.size() < want and games < 200:
		var opp: String = String(opps[games % opps.size()])
		var gs := GameState.new()
		gs.start(team, teams[opp], pb, {"seed": seed * 1000 + games})
		var role: PlayerRole = RoleRegistry.create("S", team, slot)
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			if ctx.kind == "scrimmage":
				var m: Matchup = role.primary_matchup(ctx)
				if m != null and role.is_on_field(ctx):
					for grp in role.presnap_groups(ctx, m):
						gs.choose(role, ctx, m, String(grp["id"]), book.stance_pick(grp, stance, ctx))
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and ctx.def_team == team and role.is_on_field(ctx):
				var per_play: int = 0
				for hm in ctx.matchups:
					if hm.role == "help" and hm.def_slot == slot and hm.rolled:
						per_play += 1
						reps.append(_rep(ctx, res, hm, slot, String(ctx.choices.get("s_help", "")) if ctx.choices.has("s_help") else ""))
			gs.apply_result(ctx, res)
		grades.append(role.grade())
		pa += int(gs.score[String(opp)])
		wins += 1 if int(gs.score[team_id]) > int(gs.score[opp]) else 0
		_merge(tally, role.tally)
		games += 1
	if reps.size() > want:
		reps = reps.slice(0, want)
	print("%d deep-help reps as %s (%s, overall %.0f) with the %s stance: %d games (%d-%d), %d points against, rating %.1f" % [reps.size(), slot, pl.full_name, target, stance, games, wins, games - wins, pa, _mean(grades)])
	print("")
	print("ALL STATS OVER THE %d GAMES (every snap, not only help reps)" % games)
	var rr: PlayerRole = RoleRegistry.create("S", team, slot)
	rr.tally = tally
	for row in rr.recap_rows():
		if String(row[0]).ends_with("grade") or String(row[0]).begins_with("Snaps on the bench"):
			continue
		print("  %-46s %s" % [String(row[0]), String(row[1])])
	print("  per-game grades: coverage / help / run / overall are %.1f overall (mean of the per-game grades)" % _mean(grades))
	_report(reps)
	quit(0)


func _rep(ctx: PlayContext, res: PlayResult, hm: Matchup, slot: String, helpchoice: String) -> Dictionary:
	var tgt: bool = res.target_slot != "" and res.target_slot == hm.off_slot
	return {"won": hm.won, "grade": String(hm.grade), "target": tgt, "outcome": String(res.outcome), "yards": res.yards, "expl": res.explosive, "td": res.touchdown,
			"int": res.int_by == slot or (res.outcome == "interception" and tgt and String(res.int_by) == ""), "int_any": res.outcome == "interception", "pbu": res.defended_by == slot,
			"tackle": res.tackler_slot == slot, "assist": res.assist_slots.has(slot), "bighit": res.big_hit == slot, "window": res.window_slots.has(slot), "choice": helpchoice,
			"sack": res.outcome == "sack", "deep": String(hm.meta.get("route", "")), "recv": String(hm.off_slot)}


func _merge(into: Dictionary, t: Dictionary) -> void:
	for k in t:
		var v: Variant = t[k]
		if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
			if k == "energy_min":
				into[k] = minf(float(into.get(k, 1e9)), float(v))
			else:
				into[k] = float(into.get(k, 0.0)) + float(v)
		elif typeof(v) == TYPE_DICTIONARY:
			if not into.has(k):
				into[k] = {}
			for k2 in v:
				if typeof(v[k2]) == TYPE_DICTIONARY:
					if not (into[k] as Dictionary).has(k2):
						into[k][k2] = {}
					for k3 in v[k2]:
						into[k][k2][k3] = int(into[k][k2].get(k3, 0)) + int(v[k2][k3])
				elif typeof(v[k2]) == TYPE_INT or typeof(v[k2]) == TYPE_FLOAT:
					into[k][k2] = float(into[k].get(k2, 0.0)) + float(v[k2])


func _mean(a: Array) -> float:
	var s: float = 0.0
	var n: int = 0
	for v in a:
		if float(v) >= 0.0:
			s += float(v)
			n += 1
	return s / float(maxi(n, 1))


func _pct(n: int, d: int) -> String:
	return "n/a" if d == 0 else "%d/%d (%.0f%%)" % [n, d, 100.0 * float(n) / float(d)]


func _sum(rows: Array, key: String) -> int:
	var n: int = 0
	for r in rows:
		if bool(r[key]):
			n += 1
	return n


func _line(label: String, rows: Array) -> void:
	var n: int = rows.size()
	if n == 0:
		print("  %-26s none" % label)
		return
	var tg: Array = rows.filter(func(r): return bool(r["target"]))
	var comp: int = tg.filter(func(r): return r["outcome"] == "complete").size()
	var yds: int = 0
	for r in tg:
		if r["outcome"] == "complete":
			yds += int(r["yards"])
	print("  %-26s reps %3d | ball his way %3d (%4.1f%%) | comp %s, %d yds, %d explosive, %d TD | INT %d  PBU %d | tackles %d (+%d assists)  big hits %d | in the window %d" % [label, n, tg.size(), 100.0 * float(tg.size()) / float(n),
			_pct(comp, tg.size()), yds, tg.filter(func(r): return bool(r["expl"])).size(), tg.filter(func(r): return bool(r["td"])).size(), _sum(rows, "int"), _sum(rows, "pbu"), _sum(rows, "tackle"), _sum(rows, "assist"), _sum(rows, "bighit"), _sum(rows, "window")])


func _report(reps: Array) -> void:
	print("")
	print("WHAT THE %d HELP REPS DID (the play the rep belongs to)" % reps.size())
	_line("ALL help reps", reps)
	print("  by the rep's result (the grade is the offense's: 'dominant win' = the receiver won big):")
	for g in ["DOMINANT WIN", "WIN", "LOSS", "BEATEN BADLY"]:
		var lbl: String = {"DOMINANT WIN": "safety LOST badly", "WIN": "safety lost", "LOSS": "safety won", "BEATEN BADLY": "safety won dominantly"}[g]
		_line(lbl, reps.filter(func(r): return String(r["grade"]) == g))
	_line("won (either kind)", reps.filter(func(r): return not bool(r["won"])))
	_line("lost (either kind)", reps.filter(func(r): return bool(r["won"])))
	print("  by the safety's own help choice:")
	var choices: Dictionary = {}
	for r in reps:
		choices[String(r["choice"])] = true
	for c in choices:
		_line("choice: %s" % (c if c != "" else "(none made)"), reps.filter(func(r): return String(r["choice"]) == c))
	print("  by how the play ended:")
	var outs: Dictionary = {}
	for r in reps:
		outs[String(r["outcome"])] = int(outs.get(String(r["outcome"]), 0)) + 1
	print("   ", outs)
	var nt: Array = reps.filter(func(r): return not bool(r["target"]))
	print("  reps where the ball did NOT go to his receiver: %d of %d; on those the rep changed nothing but his grade (plays: %s)" % [nt.size(), reps.size(), str(_outcomes(nt))])


func _outcomes(rows: Array) -> Dictionary:
	var o: Dictionary = {}
	for r in rows:
		o[String(r["outcome"])] = int(o.get(String(r["outcome"]), 0)) + 1
	return o
