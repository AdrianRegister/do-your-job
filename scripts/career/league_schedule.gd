class_name LeagueSchedule
extends RefCounted
## The regular-season schedule. The mini-league plays a double round robin (every team plays every other team at home and
## away) over 15 weeks with exactly one bye each: the 14 rounds of the circle method are laid out one per week, except that
## one round is split across two weeks (half its games each week), which gives all eight teams one bye.
##
## weeks: [{week (1-based), games: [{home, away}], bye: [team ids]}]

var weeks: Array = []
var seed_value: int = 0


## Builds the schedule for a league. Deterministic in `seed`.
static func generate(league: League, seed: int) -> LeagueSchedule:
	var teams: Array = league.team_ids()
	var kind: String = String(league.schedule.get("type", "double_round_robin"))
	assert(kind == "double_round_robin" or kind == "round_robin_skip" or kind == "division_rotation", "only the double round robin and the trimmed single round robin exist so far (the 32-team formula comes with the full league)")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + 17
	if kind == "round_robin_skip":
		return _generate_skip(league, teams, rng, seed)
	if kind == "division_rotation":
		return _generate_rotation(league, rng, seed)
	var plan: Dictionary = _plan(teams, rng)
	var best: LeagueSchedule = _assemble(plan, teams)
	var best_cost: int = best._streak_cost()
	# hill climbing: flip who hosts a pair, swap two rounds of a leg or move the split round; keep what is not worse
	var iters: int = 0
	while best_cost > 0 and iters < 1500:
		iters += 1
		var trial: Dictionary = plan.duplicate(true)
		var move: int = rng.randi_range(0, 2)
		if move == 0:
			var pairs: Array = (trial["host"] as Dictionary).keys()
			var k: String = String(pairs[rng.randi_range(0, pairs.size() - 1)])
			trial["host"][k] = not bool(trial["host"][k])
		elif move == 1:
			var leg: String = "leg1" if rng.randf() < 0.5 else "leg2"
			var arr: Array = trial[leg]
			var i: int = rng.randi_range(0, arr.size() - 1)
			var j: int = rng.randi_range(0, arr.size() - 1)
			var tmp: Variant = arr[i]
			arr[i] = arr[j]
			arr[j] = tmp
		else:
			trial["split"] = rng.randi_range(4, 9)
		var cand: LeagueSchedule = _assemble(trial, teams)
		var c: int = cand._streak_cost()
		if c <= best_cost:
			plan = trial
			best = cand
			best_cost = c
	best.seed_value = seed
	return best


## The 16-team schedule: a single round robin (15 rounds, every team plays every other team once) in which each team
## skips one opponent from outside its division, and that skipped round is its bye. 14 games, 15 weeks, one bye each.
static func _generate_skip(league: League, teams: Array, rng: RandomNumberGenerator, seed: int) -> LeagueSchedule:
	var order: Array = teams.duplicate()
	_shuffle(order, rng)
	var n: int = order.size()
	var rounds: Array = []
	var ring: Array = order.duplicate()
	for r in n - 1:
		var games: Array = []
		for i in n / 2:
			games.append([String(ring[i]), String(ring[n - 1 - i])])
		rounds.append(games)
		ring.insert(1, ring.pop_back())
	# the skipped pairs: a perfect matching of teams from different divisions, at most two skips in any round
	var skip: Dictionary = {}
	for attempt in 500:
		skip = {}
		var per_round: Dictionary = {}
		var free: Array = teams.duplicate()
		_shuffle(free, rng)
		var ok: bool = true
		while not free.is_empty() and ok:
			var a: String = String(free[0])
			var found: bool = false
			for j in range(1, free.size()):
				var b: String = String(free[j])
				if league.division_of(a) == league.division_of(b):
					continue
				var ri: int = _round_of(rounds, a, b)
				if int(per_round.get(ri, 0)) >= 2:
					continue
				skip[_key(a, b)] = true
				skip[_key(b, a)] = true
				per_round[ri] = int(per_round.get(ri, 0)) + 1
				free.remove_at(j)
				free.remove_at(0)
				found = true
				break
			if not found:
				ok = false
		if ok:
			break
	var host: Dictionary = {}
	for games in rounds:
		for g in games:
			host[_key(g[0], g[1])] = rng.randf() < 0.5
	var perm: Array = range(rounds.size())
	_shuffle(perm, rng)
	var plan: Dictionary = {"rounds": rounds, "host": host, "perm": perm, "skip": skip}
	var best: LeagueSchedule = _assemble_skip(plan, teams)
	var best_cost: int = best._streak_cost()
	var iters: int = 0
	while best_cost > 0 and iters < 1500:
		iters += 1
		var trial: Dictionary = plan.duplicate(true)
		if rng.randf() < 0.5:
			var keys: Array = (trial["host"] as Dictionary).keys()
			var k: String = String(keys[rng.randi_range(0, keys.size() - 1)])
			trial["host"][k] = not bool(trial["host"][k])
		else:
			var arr: Array = trial["perm"]
			var i: int = rng.randi_range(0, arr.size() - 1)
			var j2: int = rng.randi_range(0, arr.size() - 1)
			var tmp: Variant = arr[i]
			arr[i] = arr[j2]
			arr[j2] = tmp
		var cand: LeagueSchedule = _assemble_skip(trial, teams)
		var c: int = cand._streak_cost()
		if c <= best_cost:
			plan = trial
			best = cand
			best_cost = c
	best.seed_value = seed
	return best


## The 32-team schedule: 14 rounds in which every team plays (6 division games in 6 rounds, 4 games against one division of its
## own conference in 4 rounds, 4 games against one division of the other conference in 4 rounds). The two rotating divisions are
## drawn from the seed. One round is split over two weeks (half its games each), which gives every team one bye in 18 weeks.
static func _generate_rotation(league: League, rng: RandomNumberGenerator, seed: int) -> LeagueSchedule:
	var teams: Array = league.team_ids()
	var divs: Array = []                 # [[conference index, [4 teams]]]
	for ci in league.conferences.size():
		for d in league.conferences[ci]["divisions"]:
			divs.append([ci, (d["teams"] as Array).duplicate()])
	var rounds: Array = []               # each: [[home, away], ...]
	# division games: three matchings, each twice (home and away swapped in the second leg)
	var match3: Array = [[[0, 1], [2, 3]], [[0, 2], [1, 3]], [[0, 3], [1, 2]]]
	for leg in 2:
		for mi in 3:
			var games: Array = []
			for dv in divs:
				var t: Array = dv[1]
				for pr in match3[mi]:
					var a: String = String(t[pr[0]])
					var b: String = String(t[pr[1]])
					var flip: bool = (leg == 1) != ((mi + int(pr[0])) % 2 == 1)
					games.append([b, a] if flip else [a, b])
			rounds.append(games)
	# the rotating pairings of divisions
	var per_conf: int = divs.size() / league.conferences.size()
	var pair_pick: int = absi(seed) % 3
	var shift: int = (absi(seed) / 3) % 4
	var intra: Array = []                # pairs of division indices inside a conference
	var pairings: Array = [[[0, 1], [2, 3]], [[0, 2], [1, 3]], [[0, 3], [1, 2]]]
	for ci2 in league.conferences.size():
		for pr2 in pairings[pair_pick]:
			intra.append([ci2 * per_conf + int(pr2[0]), ci2 * per_conf + int(pr2[1])])
	var cross: Array = []
	for i in per_conf:
		cross.append([i, per_conf + (i + shift) % per_conf])
	for pair_set in [intra, cross]:
		for r in 4:
			var gs: Array = []
			for dp in pair_set:
				var xs: Array = divs[dp[0]][1]
				var ys: Array = divs[dp[1]][1]
				for i2 in 4:
					var j: int = (i2 + r) % 4
					var x_home: bool = (i2 + j) % 2 == 0
					gs.append([String(xs[i2]), String(ys[j])] if x_home else [String(ys[j]), String(xs[i2])])
			rounds.append(gs)
	# games 15-17: one team of each of the two other divisions of the conference (same place in the division), and one team of
	# one more division of the other conference (the same place). A team's place is its position in the division list.
	var same_place: Array = [[], []]
	for ci3 in league.conferences.size():
		var base: int = ci3 * per_conf
		var inside: Array = pairings[pair_pick]
		for ri3 in 2:
			# round ri3: each division of one inside pair meets a division of the other inside pair
			var a0: int = base + int(inside[0][0])
			var a1: int = base + int(inside[0][1])
			var b0: int = base + int(inside[1][0])
			var b1: int = base + int(inside[1][1])
			(same_place[ri3] as Array).append_array([[a0, b0 if ri3 == 0 else b1], [a1, b1 if ri3 == 0 else b0]])
	for sp in same_place:
		var gs2: Array = []
		for dp2 in sp:
			var xs2: Array = divs[dp2[0]][1]
			var ys2: Array = divs[dp2[1]][1]
			for i4 in 4:
				var x_home2: bool = i4 % 2 == 0
				gs2.append([String(xs2[i4]), String(ys2[i4])] if x_home2 else [String(ys2[i4]), String(xs2[i4])])
		rounds.append(gs2)
	var gs3: Array = []
	for i5 in per_conf:
		var xs3: Array = divs[i5][1]
		var ys3: Array = divs[per_conf + (i5 + shift + 1) % per_conf][1]
		for i6 in 4:
			var x_home3: bool = (i6 + i5) % 2 == 0
			gs3.append([String(xs3[i6]), String(ys3[i6])] if x_home3 else [String(ys3[i6]), String(xs3[i6])])
	rounds.append(gs3)
	var perm: Array = range(rounds.size())
	_shuffle(perm, rng)
	var plan: Dictionary = {"rounds": rounds, "perm": perm, "split": rng.randi_range(3, 12)}
	var best: LeagueSchedule = _assemble_rotation(plan, teams)
	var best_cost: int = best._streak_cost()
	var iters: int = 0
	while best_cost > 0 and iters < 800:
		iters += 1
		var trial: Dictionary = plan.duplicate(true)
		if rng.randf() < 0.75:
			var arr: Array = trial["perm"]
			var i3: int = rng.randi_range(0, arr.size() - 1)
			var j3: int = rng.randi_range(0, arr.size() - 1)
			var tmp: Variant = arr[i3]
			arr[i3] = arr[j3]
			arr[j3] = tmp
		else:
			trial["split"] = rng.randi_range(3, 12)
		var cand: LeagueSchedule = _assemble_rotation(trial, teams)
		var c: int = cand._streak_cost()
		if c <= best_cost:
			plan = trial
			best = cand
			best_cost = c
	best.seed_value = seed
	return best


static func _assemble_rotation(plan: Dictionary, teams: Array) -> LeagueSchedule:
	var rounds: Array = plan["rounds"]
	var s := LeagueSchedule.new()
	var week: int = 1
	var k: int = 0
	for ri in plan["perm"]:
		var games: Array = rounds[ri]
		if k == int(plan["split"]):
			var half: int = games.size() / 2
			s.weeks.append(_week(week, games.slice(0, half), teams))
			s.weeks.append(_week(week + 1, games.slice(half), teams))
			week += 2
		else:
			s.weeks.append(_week(week, games, teams))
			week += 1
		k += 1
	return s


static func _round_of(rounds: Array, a: String, b: String) -> int:
	for ri in rounds.size():
		for g in rounds[ri]:
			if (g[0] == a and g[1] == b) or (g[0] == b and g[1] == a):
				return ri
	return -1


static func _assemble_skip(plan: Dictionary, teams: Array) -> LeagueSchedule:
	var rounds: Array = plan["rounds"]
	var host: Dictionary = plan["host"]
	var skip: Dictionary = plan["skip"]
	var s := LeagueSchedule.new()
	var week: int = 1
	for ri in plan["perm"]:
		var games: Array = []
		for g in rounds[ri]:
			if skip.has(_key(g[0], g[1])):
				continue
			games.append([g[0], g[1]] if bool(host[_key(g[0], g[1])]) else [g[1], g[0]])
		s.weeks.append(_week(week, games, teams))
		week += 1
	return s


## The skeleton: the rounds of the circle method (unordered pairs), who hosts each pair in the first leg, the order of the
## rounds in each leg and where the split round sits.
static func _plan(teams: Array, rng: RandomNumberGenerator) -> Dictionary:
	var order: Array = teams.duplicate()
	_shuffle(order, rng)
	var n: int = order.size()
	var rounds: Array = []
	var ring: Array = order.duplicate()
	for r in n - 1:
		var games: Array = []
		for i in n / 2:
			games.append([String(ring[i]), String(ring[n - 1 - i])])
		rounds.append(games)
		ring.insert(1, ring.pop_back())
	var host: Dictionary = {}
	for games in rounds:
		for g in games:
			host[_key(g[0], g[1])] = rng.randf() < 0.5     # true: g[0] hosts in the first leg
	var l1: Array = range(rounds.size())
	var l2: Array = range(rounds.size())
	_shuffle(l1, rng)
	_shuffle(l2, rng)
	return {"rounds": rounds, "host": host, "leg1": l1, "leg2": l2, "split": rng.randi_range(5, 8)}


static func _key(a: String, b: String) -> String:
	return "%s|%s" % [a, b]


static func _assemble(plan: Dictionary, teams: Array) -> LeagueSchedule:
	var rounds: Array = plan["rounds"]
	var host: Dictionary = plan["host"]
	var all_rounds: Array = []
	for leg in ["leg1", "leg2"]:
		for ri in plan[leg]:
			var games: Array = []
			for g in rounds[ri]:
				var first_hosts_a: bool = bool(host[_key(g[0], g[1])])
				if leg == "leg2":
					first_hosts_a = not first_hosts_a
				games.append([g[0], g[1]] if first_hosts_a else [g[1], g[0]])
			all_rounds.append(games)
	var s := LeagueSchedule.new()
	var week: int = 1
	var split_at: int = int(plan["split"])
	for ri2 in all_rounds.size():
		var games2: Array = all_rounds[ri2]
		if ri2 == split_at:
			var half: int = games2.size() / 2
			s.weeks.append(_week(week, games2.slice(0, half), teams))
			s.weeks.append(_week(week + 1, games2.slice(half), teams))
			week += 2
		else:
			s.weeks.append(_week(week, games2, teams))
			week += 1
	return s


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _week(week: int, games: Array, teams: Array) -> Dictionary:
	var playing: Dictionary = {}
	var out_games: Array = []
	for g in games:
		out_games.append({"home": String(g[0]), "away": String(g[1])})
		playing[String(g[0])] = true
		playing[String(g[1])] = true
	var bye: Array = []
	for t in teams:
		if not playing.has(t):
			bye.append(t)
	return {"week": week, "games": out_games, "bye": bye}


## Penalty for ugly patterns: three home or away games in a row, or the same opponent in back-to-back weeks.
func _streak_cost() -> int:
	var cost: int = 0
	var teams: Dictionary = {}
	for w in weeks:
		for g in w["games"]:
			teams[g["home"]] = true
			teams[g["away"]] = true
	for t in teams:
		var run: int = 0
		var last: String = ""
		var last_opp: String = ""
		for w in weeks:
			var mine: String = ""
			var opp: String = ""
			for g in w["games"]:
				if g["home"] == t:
					mine = "H"
					opp = g["away"]
				elif g["away"] == t:
					mine = "A"
					opp = g["home"]
			if mine == "":
				run = 0
				last = ""
				last_opp = ""
				continue
			run = run + 1 if mine == last else 1
			last = mine
			if run >= 3:
				cost += 1
			if opp == last_opp:
				cost += 1
			last_opp = opp
	return cost


# ------------------------------------------------------------------ queries

func week_count() -> int:
	return weeks.size()


func games_of_week(week: int) -> Array:
	return (weeks[week - 1] as Dictionary)["games"]


## A team's games in order: [{week, home, away, opponent, is_home}], byes are left out.
func games_for(team_id: String) -> Array:
	var out: Array = []
	for w in weeks:
		for g in w["games"]:
			if g["home"] == team_id or g["away"] == team_id:
				out.append({"week": w["week"], "home": g["home"], "away": g["away"],
						"opponent": g["away"] if g["home"] == team_id else g["home"], "is_home": g["home"] == team_id})
	return out


func bye_week(team_id: String) -> int:
	for w in weeks:
		if (w["bye"] as Array).has(team_id):
			return int(w["week"])
	return 0


func total_games() -> int:
	var n: int = 0
	for w in weeks:
		n += (w["games"] as Array).size()
	return n


## Problems with the schedule against the league's rules (empty = fine).
func validate(league: League) -> Array:
	var problems: Array = []
	var teams: Array = league.team_ids()
	var want: int = league.games_per_team()
	var pair: Dictionary = {}      # "A>B" (A home) -> count
	var played: Dictionary = {}
	var byes: Dictionary = {}
	for w in weeks:
		var seen: Dictionary = {}
		for g in w["games"]:
			for t in [g["home"], g["away"]]:
				if seen.has(t):
					problems.append("week %d: %s plays twice" % [w["week"], t])
				seen[t] = true
				played[t] = int(played.get(t, 0)) + 1
			var key: String = "%s>%s" % [g["home"], g["away"]]
			pair[key] = int(pair.get(key, 0)) + 1
		for b in w["bye"]:
			byes[b] = int(byes.get(b, 0)) + 1
			if seen.has(b):
				problems.append("week %d: %s has a bye and plays" % [w["week"], b])
	for t2 in teams:
		if int(played.get(t2, 0)) != want:
			problems.append("%s plays %d games, not %d" % [t2, int(played.get(t2, 0)), want])
		if int(byes.get(t2, 0)) != int(league.schedule.get("bye_weeks", 1)):
			problems.append("%s has %d byes" % [t2, int(byes.get(t2, 0))])
		for t3 in teams:
			if t2 == t3:
				continue
			if String(league.schedule.get("type", "")) == "division_rotation":
				var meet2: int = int(pair.get("%s>%s" % [t2, t3], 0)) + int(pair.get("%s>%s" % [t3, t2], 0))
				var want_meet: int = 2 if league.division_of(t2) == league.division_of(t3) else 1
				if meet2 > want_meet or (league.division_of(t2) == league.division_of(t3) and meet2 != 2):
					problems.append("%s and %s meet %d times" % [t2, t3, meet2])
			elif String(league.schedule.get("type", "")) == "round_robin_skip":
				var meet: int = int(pair.get("%s>%s" % [t2, t3], 0)) + int(pair.get("%s>%s" % [t3, t2], 0))
				if meet > 1 or (meet == 0 and league.division_of(t2) == league.division_of(t3)):
					problems.append("%s and %s meet %d times" % [t2, t3, meet])
			elif int(pair.get("%s>%s" % [t2, t3], 0)) != 1:
				problems.append("%s hosts %s %d times" % [t2, t3, int(pair.get("%s>%s" % [t2, t3], 0))])
	if weeks.size() != league.regular_season_weeks():
		problems.append("%d weeks, not %d" % [weeks.size(), league.regular_season_weeks()])
	return problems


func to_dict() -> Dictionary:
	return {"seed": seed_value, "weeks": weeks.duplicate(true)}


static func from_dict(d: Dictionary) -> LeagueSchedule:
	var s := LeagueSchedule.new()
	s.seed_value = int(d.get("seed", 0))
	for w in d.get("weeks", []):
		s.weeks.append({"week": int(w["week"]), "games": (w["games"] as Array).duplicate(true), "bye": (w["bye"] as Array).duplicate()})
	return s
