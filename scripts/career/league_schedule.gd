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
	assert(kind == "double_round_robin", "only the double round robin exists so far (the 32-team formula comes with the full league)")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + 17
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
			if t2 != t3 and int(pair.get("%s>%s" % [t2, t3], 0)) != 1:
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
