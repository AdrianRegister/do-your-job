class_name InjuryCare
extends RefCounted
## Injuries in the career: what a game injury does to the player's record (his injury, injured reserve), how long recovery takes
## (the calendar steps carry weeks; the user's rehabilitation blocks speed it up), the return (a few games of rust, a few of
## higher risk, a lasting loss after the worst tears) and the roster upkeep that keeps every team complete (promote from the practice
## squad, sign from the free-agent pool, and when the pool is empty a street free agent). Data: data/career/injuries.json.

const ACTIVE_MAX: int = 53
const PRACTICE_MAX: int = 16
const IR_MAX: int = 8        # a team's injured reserve: when it is full the lowest-rated man on it is released to make room
## Free agents kept in the pool per position group (the worst are let go for good).
const POOL_CAP: int = 14
static var tally: Dictionary = {}      # tests: injuries applied by type


static func cfg() -> Dictionary:
	return InjuryModel.data()


static func available(rec: PlayerRecord) -> bool:
	return rec.injury.is_empty() or float(rec.injury.get("weeks_left", 0.0)) <= 0.0


static func fragility(rec: PlayerRecord) -> float:
	return InjuryModel.fragility_for(rec.id, rec.name)


static func prone(rec: PlayerRecord) -> bool:
	return fragility(rec) >= float((cfg()["fragility"] as Dictionary)["prone_at"])


## The scouting note on his durability for the draft and the player page ("" = nothing to say).
static func durability_note(rec: PlayerRecord) -> String:
	var f: float = fragility(rec)
	if f >= float((cfg()["fragility"] as Dictionary)["prone_at"]):
		return "Scouts have concerns about his durability: his injury history is a red flag."
	if f >= 1.3:
		return "Scouts note a few nagging injuries in his past."
	if f <= 0.7:
		return "Scouts praise his durability: he almost never misses time."
	return ""


static func entry_of(injury_id: String) -> Dictionary:
	for e in cfg()["injuries"]:
		if String(e["id"]) == injury_id:
			return e
	return {}


## "torn ACL: about 38 weeks left" for his page and the injury report.
static func describe(rec: PlayerRecord) -> String:
	if rec.injury.is_empty():
		return "healthy"
	var left: float = float(rec.injury.get("weeks_left", 0.0))
	var total: float = float(rec.injury.get("weeks_total", 1.0))
	return "%s (%s): %s, %d%% recovered" % [String(rec.injury.get("name", "injured")), String((cfg()["type_label"] as Dictionary).get(String(rec.injury.get("type", "")), "")), _weeks_text(left),
			roundi(clampf(1.0 - left / maxf(total, 0.1), 0.0, 1.0) * 100.0)]


static func _weeks_text(left: float) -> String:
	if left <= 1.0:
		return "back as soon as this week's rest is done"
	if left < 2.0:
		return "about a week left"
	return "about %d weeks left" % int(ceil(left))


## The games a player will miss by the weeks left (a light injury: 1-2).
static func games_text(rec: PlayerRecord) -> String:
	var n: int = int(ceil(float(rec.injury.get("weeks_left", 0.0))))
	return "%d game%s" % [n, "" if n == 1 else "s"]


# ----------------------------------------------------------------------- game injuries

## Applies the injuries of a finished game (InjuryModel events). Returns the lines about the user's player.
## An injury type whose label lists several body parts ("Torn tendon (pec, patellar, quad, biceps)") is ONE of them for one player: the
## part is picked from `seed_text` (so a replay is the same). Returns {name, label}.
static func specific(entry: Dictionary, seed_text: String) -> Dictionary:
	var label: String = String(entry["label"])
	var name: String = String(entry["name"])
	var open: int = label.find("(")
	var close: int = label.find(")")
	if open < 0 or close < open:
		return {"name": name, "label": label}
	var parts: PackedStringArray = label.substr(open + 1, close - open - 1).split(",")
	if parts.size() < 2:
		return {"name": name, "label": label}
	var r := RandomNumberGenerator.new()
	r.seed = hash(seed_text)      # (a seeded generator mixes the bits well)
	var part: String = parts[r.randi() % parts.size()].strip_edges()
	var base: String = label.substr(0, open).strip_edges()
	var out: String
	match String(entry["id"]):
		"tendon":
			out = "Torn %s tendon" % part
		"fracture":
			out = "Fractured %s" % part
		_:
			out = "%s (%s)" % [base, part]
	return {"name": out.to_lower(), "label": out}


static func apply_events(st: CareerState, events: Array) -> Array:
	var lines: Array = []
	for ev in events:
		var rec: PlayerRecord = st.players.get(String(ev["uid"]))
		if rec == null:
			continue
		var entry: Dictionary = entry_of(String(ev["injury"]))
		tally[String(ev["type"])] = int(tally.get(String(ev["type"]), 0)) + 1
		var mine: bool = rec.id == st.user_player_id
		if String(ev["type"]) == "stinger":
			if mine:
				lines.append("Stinger: you were shaken up but you are fine to play next week.")
			continue
		var weeks: float = float(ev["weeks"])
		var spec: Dictionary = specific(entry, "%s|%d|%d" % [rec.id, int(st.season.get("year", 0)), st.calendar.week()])
		rec.injury = {"id": String(entry["id"]), "name": String(spec["name"]), "label": String(spec["label"]), "type": String(entry["type"]), "weeks_total": weeks, "weeks_left": weeks,
				"fresh": true, "ir": String(entry["type"]) != "light", "blocks_step": 0, "origin": rec.status, "season": int(st.season.get("year", 0)), "week": st.calendar.week()}
		rec.reinjury = 0
		rec.rust = 0
		if bool(rec.injury["ir"]):
			_to_ir(st, rec)
		elif st.rosters.has(rec.team_id):
			(st.rosters[rec.team_id] as TeamRoster).auto_depth(st.players)      # the depth chart goes on without him
		if mine:
			var t: String = "You are injured: %s. %s" % [String(spec["label"]), "Out about %d weeks (injured reserve)." % int(weeks) if bool(rec.injury["ir"]) else "You will miss %s." % games_text(rec)]
			st.log_event("injury", t)
			rec.add_history(int(st.season.get("year", 0)), "injury", t)
			lines.append(t)
	return lines


static func _to_ir(st: CareerState, rec: PlayerRecord) -> void:
	var roster: TeamRoster = st.rosters.get(rec.team_id)
	if roster == null:
		return
	roster.active_ids.erase(rec.id)
	roster.practice_ids.erase(rec.id)
	if not roster.ir_ids.has(rec.id):
		roster.ir_ids.append(rec.id)
	rec.status = "ir"
	rec.slot = ""
	rec.squad_tier = "none"
	enforce_ir(st, roster)
	roster.auto_depth(st.players)


## A hurt player the roster has no room for goes on injured reserve (he is never released for being hurt). `origin` is the squad he comes back to.
static func _shelve(st: CareerState, roster: TeamRoster, rec: PlayerRecord, origin: String) -> void:
	roster.active_ids.erase(rec.id)
	roster.practice_ids.erase(rec.id)
	roster.benched.erase(rec.id)
	for s in roster.pinned.keys():
		if roster.pinned[s] == rec.id:
			roster.pinned.erase(s)
	if not roster.ir_ids.has(rec.id):
		roster.ir_ids.append(rec.id)
	rec.status = "ir"
	rec.slot = ""
	rec.squad_tier = "none"
	rec.injury["ir"] = true          # (he comes off injured reserve when he heals, a light injury too)
	rec.injury["origin"] = origin
	enforce_ir(st, roster)


## Injured reserve over its limit: the lowest-rated man on it is released (never the user's player).
static func enforce_ir(st: CareerState, roster: TeamRoster) -> void:
	var guard: int = 0
	while roster.ir_ids.size() > IR_MAX and guard < 20:
		guard += 1
		var worst: PlayerRecord = null
		var worst_v: float = 1e9
		for id in roster.ir_ids:
			if id == st.user_player_id:
				continue
			var rec: PlayerRecord = st.players[id]
			var v: float = TeamRoster.keep_value(rec)
			if v < worst_v:
				worst_v = v
				worst = rec
		if worst == null:
			return
		FreeAgency.release(st, worst, "injured reserve is full")


# ------------------------------------------------------------------------ recovery

## The number of rehabilitation blocks that make a whole step of the calendar fully rehabbed.
static func blocks_in_step(phase: String) -> int:
	match phase:
		"regular_season":
			return Practice.blocks_per_week()
		"otas", "training_camp":
			return 1
	return 0


## One calendar step is over (called from CareerState.advance): everyone injured heals by the weeks the step stands for, a little faster
## with rehabilitation (the user's blocks; the club's own staff for everyone else). Then every roster is topped up.
static func step_done(st: CareerState, phase: String) -> void:
	if st.rosters.is_empty():
		return
	var weeks: float = float((cfg()["recovery_weeks"] as Dictionary).get(phase, 0.0))
	if weeks > 0.0:
		var fraction: float = float((cfg()["rehab"] as Dictionary)["fraction"])
		var ids: Array = []
		for id in st.players:
			if not (st.players[id] as PlayerRecord).injury.is_empty():
				ids.append(id)
		for id2 in ids:
			var rec: PlayerRecord = st.players[id2]
			if rec.status == "retired":
				continue
			if bool(rec.injury.get("fresh", false)):
				rec.injury["fresh"] = false          # the step he got hurt in does not count
				continue
			var credit: float = 0.5
			if id2 == st.user_player_id:
				var bis: int = blocks_in_step(phase)
				credit = clampf(float(rec.injury.get("blocks_step", 0)) / float(bis), 0.0, 1.0) if bis > 0 else 0.5
			rec.injury["blocks_step"] = 0
			rec.injury["weeks_left"] = CareerJson.q(float(rec.injury["weeks_left"]) - weeks * (1.0 + fraction * credit), 2)      # (rounded: saves must reload identically)
			if float(rec.injury["weeks_left"]) <= 0.0:
				_recover(st, rec)
	if phase == "regular_season" or phase == "playoffs":
		for id3 in st.players:
			var rc: PlayerRecord = st.players[id3]
			if phase == "regular_season" and not rc.injury.is_empty() and rc.status != "retired":
				rc.weeks_out = CareerJson.q(rc.weeks_out + 1.0, 1)      # a week hurt: no practice, no game
			if rc.rust > 0:
				rc.rust -= 1
			if rc.reinjury > 0:
				rc.reinjury -= 1
				if rc.reinjury == 0:
					rc.reinjury_mult = 1.0
	if phase == "regular_season" or phase == "playoffs" or phase == "preseason" or phase == "free_agency":
		if phase == "regular_season" or phase == "preseason":
			practice_injuries(st, 3.0 if phase == "preseason" else 1.0)
		maintain_rosters(st)


## He is healthy again: the lasting damage of the worst tears, a few games of rust, a few of higher risk, and back off injured reserve.
static func _recover(st: CareerState, rec: PlayerRecord) -> void:
	var entry: Dictionary = entry_of(String(rec.injury.get("id", "")))
	var rh: Dictionary = cfg()["rehab"]
	var was_ir: bool = bool(rec.injury.get("ir", false))
	var origin: String = String(rec.injury.get("origin", "active"))
	var blocks: int = int(rec.injury.get("rehab_blocks", 0))
	if entry.has("perm"):
		for k in entry["perm"]:
			rec.stats[k] = CareerJson.q(maxf(30.0, float(rec.stats.get(k, 50.0)) + float(entry["perm"][k])), 2)
	rec.rust = int(rh["rust_games"])
	rec.reinjury = int(rh["reinjury_games"])
	rec.reinjury_mult = float(rh["reinjury_mult_rehab"]) if blocks >= 3 else float(rh["reinjury_mult"])
	rec.injury = {}
	if was_ir:
		var roster: TeamRoster = st.rosters.get(rec.team_id)
		# (only a man who is still on his team's injured reserve comes back off it: one whose deal ran out while he was hurt, and who another
		# team signed, is already on that team's squad and must not be put on it a second time)
		if roster != null and roster.ir_ids.has(rec.id):
			roster.ir_ids.erase(rec.id)
			if origin == "practice_squad":
				rec.status = "practice_squad"
				roster.practice_ids.append(rec.id)
			else:
				rec.status = "active"
				roster.active_ids.append(rec.id)
			trim_roster(st, roster)
			roster.auto_depth(st.players)
	if rec.id == st.user_player_id:
		var t: String = "You are cleared to play again%s." % (" (the lasting damage: %s)" % ", ".join((entry["perm"] as Dictionary).keys()) if entry.has("perm") else "")
		st.log_event("injury", t)
		rec.add_history(int(st.season.get("year", 0)), "injury", t)


# ------------------------------------------------------------- practice and preseason injuries

## AI players hurt in practice (a week of regular season, or the preseason's weeks): a small chance each.
static func practice_injuries(st: CareerState, weeks: float) -> void:
	var p_week: float = float((cfg()["practice"] as Dictionary)["per_player_week"]) * weeks
	var rng: RandomNumberGenerator = st.rng()
	var events: Array = []
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids:
			if id == st.user_player_id:
				continue
			var rec: PlayerRecord = st.players[id]
			if not rec.injury.is_empty():
				continue
			if rng.randf() < p_week * fragility(rec) * (1.0 if rec.reinjury <= 0 else rec.reinjury_mult):
				var ev: Dictionary = _practice_event(rec, rng)
				if not ev.is_empty():
					events.append(ev)
	apply_events(st, events)


static func _practice_event(rec: PlayerRecord, rng: RandomNumberGenerator) -> Dictionary:
	var p: Player = rec.to_engine_player()
	var entry: Dictionary = InjuryModel._pick_injury(p, rng)
	if String(entry["type"]) == "stinger":
		entry = InjuryModel._pick_injury(p, rng)
	if String(entry["type"]) == "stinger":
		return {}
	var wr: Array = entry["weeks"]
	return {"uid": rec.id, "injury": String(entry["id"]), "type": String(entry["type"]), "weeks": float(rng.randi_range(int(wr[0]), int(wr[1])))}


## One practice block of the user's week: a chance of getting hurt, bigger the harder the work.
static func user_block(st: CareerState, option_id: String) -> String:
	var rec: PlayerRecord = st.user_player()
	if not rec.injury.is_empty():
		return ""
	var mult: float = float(((cfg()["practice"] as Dictionary)["blocks"] as Dictionary).get(option_id, 0.0))
	var rng: RandomNumberGenerator = st.rng()
	var p: float = float((cfg()["practice"] as Dictionary)["per_player_week"]) / float(maxi(Practice.blocks_per_week(), 1)) * mult * fragility(rec)
	if rng.randf() >= p:
		return ""
	var ev: Dictionary = _practice_event(rec, rng)
	if ev.is_empty():
		return ""
	var lines: Array = apply_events(st, [ev])
	return String(lines[0]) if not lines.is_empty() else ""


# ------------------------------------------------------------------------- rosters

static func cut_group_of(rec: PlayerRecord) -> String:
	return DepthRules.cut_group(rec)


## The healthy players of a roster's active squad by cut group.
static func healthy_counts(book: Dictionary, r: TeamRoster) -> Dictionary:
	var out: Dictionary = {}
	for id in r.active_ids:
		var rec: PlayerRecord = book[id]
		if available(rec):
			var g: String = cut_group_of(rec)
			out[g] = int(out.get(g, 0)) + 1
	return out


## Every team's active squad is brought back to 53 (counting only the healthy toward each position's minimum) and its practice
## squad to 16: promote from the practice squad, sign from the free-agent pool, and when there is nobody use a street free agent.
static func maintain_rosters(st: CareerState) -> void:
	for tid in st.rosters:
		fill_roster(st, st.rosters[tid])


static func fill_roster(st: CareerState, r: TeamRoster) -> void:
	trim_roster(st, r)
	var guard: int = 0
	while guard < 150:
		guard += 1
		var counts: Dictionary = healthy_counts(st.players, r)
		var worst: String = ""
		var worst_gap: int = 0
		for g in DepthRules.MIN_ACTIVE:
			var gap: int = int(DepthRules.MIN_ACTIVE[g]) - int(counts.get(g, 0))
			if gap > worst_gap:
				worst_gap = gap
				worst = String(g)
		if worst == "" and r.active_ids.size() >= ACTIVE_MAX:
			break
		if worst == "":
			worst = _thinnest_group(st, r)
		var rec: PlayerRecord = _best_in(st, r.practice_ids, worst)
		if rec != null:
			r.practice_ids.erase(rec.id)
			rec.status = "active"
			r.active_ids.append(rec.id)
		else:
			rec = _sign_free_agent(st, r, worst)
			r.active_ids.append(rec.id)
		if r.active_ids.size() > ACTIVE_MAX + 12:
			break
	var g2: int = 0
	while r.practice_ids.size() < PRACTICE_MAX and g2 < 30:
		g2 += 1
		var pg: String = _thinnest_group(st, r)
		var prec: PlayerRecord = _sign_free_agent(st, r, pg)
		prec.status = "practice_squad"
		r.practice_ids.append(prec.id)
	trim_roster(st, r)
	r.auto_depth(st.players)


## More than 53 / 16: the worst non-user players are released to the free-agent pool (a hurt one goes on injured reserve instead).
static func trim_roster(st: CareerState, r: TeamRoster) -> void:
	for pass_ids in [[r.active_ids, ACTIVE_MAX, "active"], [r.practice_ids, PRACTICE_MAX, "practice_squad"]]:
		var ids: Array = pass_ids[0]
		while ids.size() > int(pass_ids[1]):
			var worst: PlayerRecord = null
			var worst_v: float = 1e9
			var counts: Dictionary = healthy_counts(st.players, r) if String(pass_ids[2]) == "active" else {}
			for id in ids:
				if id == st.user_player_id:
					continue
				var rec: PlayerRecord = st.players[id]
				if not counts.is_empty() and available(rec) and int(counts.get(cut_group_of(rec), 0)) <= int(DepthRules.MIN_ACTIVE.get(cut_group_of(rec), 0)):
					continue          # the only kicker, punter or snapper (or the last man a position needs) is never the one cut
				var v: float = TeamRoster.keep_value(rec) + (0.0 if available(rec) else -30.0)
				if v < worst_v:
					worst_v = v
					worst = rec
			if worst == null:
				break
			ids.erase(worst.id)
			if not available(worst):
				_shelve(st, r, worst, String(pass_ids[2]))      # hurt: injured reserve, not the street
				continue
			if String(pass_ids[2]) == "active":
				# a released active player may take a practice squad spot first
				if r.practice_ids.size() < PRACTICE_MAX and available(worst):
					worst.status = "practice_squad"
					r.practice_ids.append(worst.id)
					continue
			worst.status = "free_agent"
			worst.team_id = ""
			worst.slot = ""
			worst.squad_tier = "none"


## The group that is thinnest against the position targets (so the squad stays balanced).
static func _thinnest_group(st: CareerState, r: TeamRoster) -> String:
	var counts: Dictionary = {}
	for id in r.active_ids + r.practice_ids:
		var rec: PlayerRecord = st.players[id]
		var g: String = cut_group_of(rec)
		counts[g] = int(counts.get(g, 0)) + 1
	var want: Dictionary = {"QB": 4, "RB": 5, "FB": 1, "WR": 8, "TE": 5, "OL": 12, "DL": 12, "LB": 8, "CB": 8, "S": 6, "K": 1, "P": 1, "LS": 1}
	var best: String = "WR"
	var best_gap: int = -99
	for g in want:
		var gap: int = int(want[g]) - int(counts.get(g, 0))
		if gap > best_gap:
			best_gap = gap
			best = String(g)
	return best


static func _best_in(st: CareerState, ids: Array, group: String) -> PlayerRecord:
	var best: PlayerRecord = null
	var best_v: float = -1e9
	for id in ids:
		var rec: PlayerRecord = st.players[id]
		if id == st.user_player_id or not available(rec) or cut_group_of(rec) != group:
			continue
		var v: float = TeamRoster.keep_value(rec)
		if v > best_v:
			best_v = v
			best = rec
	return best


## The best healthy free agent of a group; a street free agent when the pool has nobody.
static func _sign_free_agent(st: CareerState, r: TeamRoster, group: String) -> PlayerRecord:
	var best: PlayerRecord = null
	var best_v: float = -1e9
	for id in st.players:
		var rec: PlayerRecord = st.players[id]
		if rec.status != "free_agent" or rec.id == st.user_player_id or not available(rec) or cut_group_of(rec) != group:
			continue
		var v: float = TeamRoster.keep_value(rec)
		if v > best_v:
			# a roster filler on a minimum deal is never a player who would start here (he is worth a real contract: the market signs him)
			if CareerProgression.overall(rec) - RookieStatus.weakest_starter(r, st.players, DepthRules.detail_of(rec)) >= 3.0:
				continue
			best_v = v
			best = rec
	if best == null:
		best = _street_free_agent(st, group)
	best.status = "active"
	best.team_id = r.team_id
	best.slot = ""
	best.squad_tier = "backup"
	best.contract = Contracts.rookie_deal(0, st.calendar.year(), r.team_id)      # a minimum deal (a roster-filling signing)
	best.contract["years"] = 1
	best.contract["level"] = "veteran"
	_give_number(st, r, best)
	return best


## A replacement-level player created when the free-agent pool has nobody at the position.
static func _street_free_agent(st: CareerState, group: String) -> PlayerRecord:
	var pos_detail: Dictionary = {"QB": ["QB", "QB"], "RB": ["RB", "RB"], "FB": ["FB", "FB"], "WR": ["WR", "WR"], "TE": ["TE", "TE"], "OL": ["OL", "G"], "DL": ["DL", "DE"],
			"LB": ["LB", "OLB"], "CB": ["CB", "CB"], "S": ["S", "S"], "K": ["K", "K"], "P": ["P", "P"], "LS": ["LS", "LS"]}
	var pd: Array = pos_detail.get(group, ["WR", "WR"])
	var rng: RandomNumberGenerator = st.rng()
	var used: Dictionary = {}
	for id in st.players:
		used[(st.players[id] as PlayerRecord).name] = true
	var year: int = int(st.season.get("year", 2026))
	var rec: PlayerRecord = PlayerFactory.generate_prospect(st.new_player_id(year), String(pd[0]), String(pd[1]), year, rng, used)
	rec.stats = PlayerFactory.shift_to_overall(rec.stats, String(pd[1]), float((cfg()["street_fa"] as Dictionary)["overall_below"]) - 4.0 + rng.randf() * 6.0)
	rec.age = rng.randi_range(22, 27)
	rec.potential["ceiling"] = mini(int(rec.potential.get("ceiling", 60)), 68)
	st.add_player(rec)
	return rec


static func _give_number(st: CareerState, r: TeamRoster, rec: PlayerRecord) -> void:
	var used: Dictionary = {}
	for id in r.active_ids + r.practice_ids + r.ir_ids:
		used[(st.players[id] as PlayerRecord).number] = true
	if rec.number > 0 and not used.has(rec.number):
		return
	for n in range(1, 99):
		if not used.has(n):
			rec.number = n
			return


## The yearly upkeep of the free-agent pool (called by the offseason): the pool ages and develops a little like practice squad
## players, retires its oldest and keeps a bounded number per position group so the save does not grow without end.
static func age_pool(book: Dictionary, year: int, rng: RandomNumberGenerator, user_id: String = "") -> void:
	var by_group: Dictionary = {}
	for id in book:
		var rec: PlayerRecord = book[id]
		if rec.status != "free_agent" or id == user_id:
			continue
		if not rec.injury.is_empty():
			rec.injury = {}          # (the pool does not keep an injury record)
		CareerProgression.offseason(rec, CareerProgression.auto_xp("practice_squad", rng), rng)
		var g: String = cut_group_of(rec)
		if not by_group.has(g):
			by_group[g] = []
		(by_group[g] as Array).append(rec)
	for g2 in by_group:
		var arr: Array = by_group[g2]
		arr.sort_custom(func(a, b): return TeamRoster.keep_value(a) > TeamRoster.keep_value(b))
		for i in range(POOL_CAP, arr.size()):
			(arr[i] as PlayerRecord).status = "retired"
			(arr[i] as PlayerRecord).retired_season = year
			(arr[i] as PlayerRecord).team_id = ""
