extends SceneTree
## Plays blocks of games as ONE role, each block with one stance picking every choice (coach's call / conservative / balanced / aggressive), and
## reports each block's key stats and game rating. Works for every role: the stats come from the role's own recap rows.
##   godot --headless --path . --script res://tools/stance_blocks.gd -- <group> <slot> [overall=75] [games per block=5] [seed=1] [team=KC] [stances=coach,conservative,aggressive,balanced]
## Every block plays the same opponents with the same seeds (paired), so the blocks differ by the stance only (and the chaos that follows from it).
## The player is the team's starter at that slot with his ratings shifted so his overall is exactly `overall`.

const DETAIL: Dictionary = {"LT": "T", "LG": "G", "C": "C", "RG": "G", "RT": "T", "TE": "TE", "WR1": "WR", "WR2": "WR", "WR3": "WR", "RB": "RB", "DE_L": "DE", "DE_R": "DE",
		"DT_L": "DT", "DT_R": "DT", "LB_L": "OLB", "LB_M": "MLB", "LB_R": "OLB", "CB_L": "CB", "CB_R": "CB", "S_F": "S", "S_S": "S"}
const GRADE_FUNCS: Array = ["coverage_grade", "help_grade", "run_grade", "support_grade", "blitz_grade", "pass_grade", "route_grade", "block_grade", "carry_grade", "rush_grade"]
const MIN_KEYS: Array = ["energy_min"]
var teams: Dictionary
var pb: Playbook


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var group: String = a[0] if a.size() > 0 else "S"
	var slot: String = a[1] if a.size() > 1 else "S_F"
	var target: float = float(a[2]) if a.size() > 2 else 75.0
	var per_block: int = int(a[3]) if a.size() > 3 else 5
	var seed: int = int(a[4]) if a.size() > 4 else 1
	var team_id: String = a[5] if a.size() > 5 else "KC"
	var stances: PackedStringArray = (a[6] if a.size() > 6 else "coach,conservative,aggressive,balanced").split(",")
	teams = DataLoader.load_teams()
	pb = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var opps: Array = ids.filter(func(i): return i != team_id)
	var team: Team = teams[team_id]
	var pl: Player = team.player_at(slot)
	var kind: String = DepthRules.kind_for_detail(String(DETAIL.get(slot, "S")))
	var before: float = DepthRules.overall_at(pl.stats, kind)
	pl.stats = PlayerFactory.shift_to_overall(pl.stats, String(DETAIL.get(slot, "S")), target)
	print("%s %s as %s %s (%s): overall %.1f -> %.1f.  %d games per block, same %d opponents and seeds in every block (team %s, seed %d)." % [group, slot, pl.full_name, pl.pos, kind, before,
			DepthRules.overall_at(pl.stats, kind), per_block, per_block, team_id, seed])
	var results: Dictionary = {}
	for st in stances:
		results[st] = _block(group, slot, team_id, opps, st, per_block, seed)
	for st2 in stances:
		_report(group, slot, team, st2, results[st2], per_block)
	_compare(group, slot, team, stances, results)
	quit(0)


func _block(group: String, slot: String, team_id: String, opps: Array, stance: String, n: int, seed: int) -> Dictionary:
	var book: ChoiceBook = ChoiceBook.shared()
	var out: Dictionary = {"grades": [], "tally": {}, "pf": 0, "pa": 0, "wins": 0, "subgrades": {}}
	for g in n:
		var gs := GameState.new()
		gs.start(teams[team_id], teams[opps[g % opps.size()]], pb, {"seed": seed * 1000 + g})
		var role: PlayerRole = RoleRegistry.create(group, teams[team_id], slot)
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			if ctx.kind == "scrimmage":
				var m: Matchup = role.primary_matchup(ctx)
				if m != null and role.is_on_field(ctx):
					for grp in role.presnap_groups(ctx, m):
						gs.choose(role, ctx, m, String(grp["id"]), _pick(book, grp, stance, ctx))
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		var gr: float = role.grade()
		(out["grades"] as Array).append(gr)
		for fn in GRADE_FUNCS:
			if role.has_method(fn):
				var v: float = float(role.call(fn))
				if v >= 0.0:
					if not (out["subgrades"] as Dictionary).has(fn):
						out["subgrades"][fn] = []
					(out["subgrades"][fn] as Array).append(v)
		out["pf"] += int(gs.score[team_id])
		out["pa"] += int(gs.score[String(opps[g % opps.size()])])
		out["wins"] += 1 if int(gs.score[team_id]) > int(gs.score[String(opps[g % opps.size()])]) else 0
		_merge(out["tally"], role.tally)
	return out


## A stance is a name from the stance table, or a custom one "name~group:option~group:option" (every other group stays on the balanced default).
func _pick(book: ChoiceBook, grp: Dictionary, stance: String, ctx: PlayContext) -> String:
	if not stance.contains("~"):
		return book.stance_pick(grp, stance, ctx)
	var parts: PackedStringArray = stance.split("~")
	for i in range(1, parts.size()):
		var kv: PackedStringArray = parts[i].split(":")
		if kv.size() == 2 and kv[0] == String(grp["id"]):
			for o in grp["options"]:
				if String(o["key"]) == kv[1]:
					return kv[1]
	return String(grp.get("default", ""))


## Adds one game's tally into the block's: numbers add up, the minimum energy takes the minimum, the choice counts add up by option.
func _merge(into: Dictionary, t: Dictionary) -> void:
	for k in t:
		var v: Variant = t[k]
		if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
			if MIN_KEYS.has(k):
				into[k] = minf(float(into.get(k, 1e9)), float(v))
			else:
				into[k] = float(into.get(k, 0.0)) + float(v)
		elif typeof(v) == TYPE_DICTIONARY:
			if not into.has(k):
				into[k] = {}
			var dst: Dictionary = into[k]
			for k2 in v:
				if typeof(v[k2]) == TYPE_DICTIONARY:
					if not dst.has(k2):
						dst[k2] = {}
					for k3 in v[k2]:
						(dst[k2] as Dictionary)[k3] = int((dst[k2] as Dictionary).get(k3, 0)) + int(v[k2][k3])
				elif typeof(v[k2]) == TYPE_INT or typeof(v[k2]) == TYPE_FLOAT:
					dst[k2] = float(dst.get(k2, 0.0)) + float(v[k2])


func _mean(a: Array) -> float:
	var s: float = 0.0
	for v in a:
		s += float(v)
	return s / float(maxi(a.size(), 1))


func _se(a: Array) -> float:
	if a.size() < 2:
		return 0.0
	var m: float = _mean(a)
	var s: float = 0.0
	for v in a:
		s += (float(v) - m) * (float(v) - m)
	return sqrt(s / float(a.size() - 1) / float(a.size()))


func _report(group: String, slot: String, team: Team, stance: String, r: Dictionary, n: int) -> void:
	print("")
	print("=".repeat(96))
	print("BLOCK: %s  (%d games: %d-%d, points %d for / %d against)" % [stance.to_upper(), n, int(r["wins"]), n - int(r["wins"]), int(r["pf"]), int(r["pa"])])
	var grades: Array = (r["grades"] as Array).filter(func(x): return float(x) >= 0.0)
	print("  GAME RATING (his grade): mean %.1f  (+-%.1f)  per game %s" % [_mean(grades), _se(grades), str(grades.map(func(x): return roundi(float(x))))])
	for fn in r["subgrades"]:
		print("    %-15s mean %.1f" % [fn.replace("_grade", ""), _mean(r["subgrades"][fn])])
	# the role's own recap, over the whole block
	var role: PlayerRole = RoleRegistry.create(group, team, slot)
	role.tally = (r["tally"] as Dictionary).duplicate(true)
	var snaps: float = maxf(float(role.tally.get("snaps", 1.0)), 1.0)
	if role.tally.has("energy_sum"):
		print("  average energy %.1f, lowest %.0f" % [float(role.tally["energy_sum"]) / snaps, float(role.tally.get("energy_min", 100.0))])
	for row in role.recap_rows():
		var label: String = String(row[0])
		if label.begins_with("Choices used") or label.contains("Snaps on the bench") or label.ends_with("grade"):
			continue      # (a grade over a whole block of games saturates: the per-game grades above are the ones to read)
		print("  %-46s %s" % [label, String(row[1])])
	var cs: String = role._choice_summary() if role.has_method("_choice_summary") else ""
	if cs != "":
		print("  choices used: %s" % cs)


func _compare(group: String, slot: String, team: Team, stances: PackedStringArray, results: Dictionary) -> void:
	print("")
	print("#".repeat(96))
	print("COMPARISON (game rating mean +- standard error, then the main stat lines side by side)")
	var base: String = String(stances[0])
	var head: String = "  %-44s" % ""
	for st in stances:
		head += "%-24s" % st
	print(head)
	var line: String = "  %-44s" % "game rating"
	for st2 in stances:
		var g: Array = (results[st2]["grades"] as Array).filter(func(x): return float(x) >= 0.0)
		line += "%-24s" % ("%.1f +-%.1f" % [_mean(g), _se(g)])
	print(line)
	var sub_names: Array = []
	for st7 in stances:
		for fn in results[st7]["subgrades"]:
			if not sub_names.has(fn):
				sub_names.append(fn)
	for fn2 in sub_names:
		var ls: String = "  %-44s" % ("%s grade (per game mean)" % String(fn2).replace("_grade", ""))
		for st8 in stances:
			var arr: Array = (results[st8]["subgrades"] as Dictionary).get(fn2, [])
			ls += "%-24s" % ("%.1f +-%.1f" % [_mean(arr), _se(arr)] if not arr.is_empty() else "-")
		print(ls)
	var line_d: String = "  %-44s" % ("rating vs %s (paired)" % base)
	for st6 in stances:
		var diffs: Array = []
		var ga: Array = results[st6]["grades"]
		var gb: Array = results[base]["grades"]
		for i in ga.size():
			if float(ga[i]) >= 0.0 and float(gb[i]) >= 0.0:
				diffs.append(float(ga[i]) - float(gb[i]))
		line_d += "%-24s" % ("-" if st6 == base else "%+.1f +-%.1f" % [_mean(diffs), _se(diffs)])
	print(line_d)
	var line2: String = "  %-44s" % "team points against (total)"
	for st3 in stances:
		line2 += "%-24s" % str(results[st3]["pa"])
	print(line2)
	var rows_by: Dictionary = {}
	var order: Array = []
	for st4 in stances:
		var role: PlayerRole = RoleRegistry.create(group, team, slot)
		role.tally = (results[st4]["tally"] as Dictionary).duplicate(true)
		for row in role.recap_rows():
			var lab: String = String(row[0])
			if lab.begins_with("Choices used") or lab.contains("Snaps on the bench") or lab.begins_with("Reads") or lab.ends_with("grade"):
				continue
			if not rows_by.has(lab):
				rows_by[lab] = {}
				order.append(lab)
			rows_by[lab][st4] = String(row[1])
	for lab2 in order:
		var l3: String = "  %-44s" % lab2
		for st5 in stances:
			l3 += "%-24s" % String((rows_by[lab2] as Dictionary).get(st5, "-")).substr(0, 23)
		print(l3)
