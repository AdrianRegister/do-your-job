class_name Team
extends RefCounted

## Coach pulls a starter under this energy (by stat group)... 
const SUB_OUT_BELOW := {"OL": 38.0, "QB": 0.0, "RB": 76.0, "WR": 60.0, "TE": 70.0, "DL": 72.0, "LB": 50.0, "DB": 45.0}
const SUB_NEEDS_GAIN: float = 15.0    # ...if the backup is at least this much fresher
const STARTER_BACK_AT := {"OL": 70.0, "QB": 0.0, "RB": 88.0, "WR": 80.0, "TE": 85.0, "DL": 86.0, "LB": 75.0, "DB": 70.0}

var id: String = ""
var city: String = ""
var nickname: String = ""
var color: Color = Color.WHITE          # color used this game (may switch to alt_color on a clash)
var base_color: Color = Color.WHITE
var alt_color: Color = Color.WHITE
var players: Dictionary = {}    # slot -> Player currently on the field
var starters: Dictionary = {}   # slot -> starting Player
var bench: Array = []           # Players currently on the sideline (backups, or starters being rested)
var bench_all: Array = []       # original backups (for reset)
var hurt: Array = []                # players out of this game with an injury (neither on the field nor on the bench)
var stinger_wait: Dictionary = {}   # Player -> {slot, series}: a stinger sits out a few series, then comes back
var returning: Dictionary = {}      # slot -> the stinger who goes back in at the next snap
var rest_in_blowouts: bool = false  # career teams: backups and role players come in during low-leverage moments (see GameState)
var blowout: bool = false           # this snap: the game is lopsided enough for this team to rest people (a 1st down only stops NEW substitutions)
var low_leverage: float = 0.0        # this snap: the chance each starter sits (set by GameState; 0 = everybody plays)
var lowlev_slots: Dictionary = {}    # slots whose starter sat for leverage reasons and must come back when the game tightens
var sub_rng: RandomNumberGenerator
var depth_ordered: bool = false   # career teams: substitutes come off the bench in the coaches' depth order, not by freshness alone
var plan_open: bool = false          # this snap: a planned rotation snap is allowed (not a 1st down, not a tight game, not the 2-minute drill)
var plan_budget: Dictionary = {}     # stat group -> planned rotation snaps left this game for the first man off the bench
var plan_stint: Dictionary = {}      # slot -> snaps the planned substitute still stays in
const PLAN_CHANCE: float = 0.10      # per eligible snap, per slot
var garbage_time: bool = false   # a huge lead late: the coach pulls the starters
const BASE_OFF: Array = ["QB", "RB", "TE", "WR1", "WR2", "WR3", "LT", "LG", "C", "RG", "RT"]
const BASE_DEF: Array = ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R", "S_F", "S_S"]
var off_slots: Array = []
var def_slots: Array = []

# Coordinators: play_calling = quality of counter-picks, adaptability = pre-snap reads/audibles. oc_* / dc_* are the side's PLAY-CALLER:
# the coordinator, or the head coach when he calls it himself (oc_title / dc_title "HC").
var oc_title: String = "OC"
var dc_title: String = "DC"
var oc_name: String = ""
var oc_calling: float = 70.0
var oc_adapt: float = 70.0
var dc_name: String = ""
var dc_calling: float = 70.0
var dc_adapt: float = 70.0
var dc_nickel_lean: float = 0.0     # the defensive play-caller's style: + plays more nickel and dime, - more base (PackageRules)
# The special teams coordinator: play_calling = the kick, punt and return calls, adaptability = reading the other team's look.
# His rating also sets how well drilled the coverage and return units are (see unit_edge).
var st_name: String = ""
var st_calling: float = 70.0
var st_adapt: float = 70.0
var st_depth: float = 0.0       # the quality of the role players and backups on the units, -1 to +1 (TeamRoster.st_depth_edge)

# Special teams:the specialists and the two returners (null = a league-average stand-in plays; see special())
var kicker: Player
var punter: Player
var long_snapper: Player
var kick_returner: Player
var punt_returner: Player
var gunners: Array = []             # the two gunners on the punt team (Player objects; role players or backups at receiver and defensive back)
var _stand_ins: Dictionary = {}


## The man for a special-teams job ("K", "P", "LS", "KR", "PR"): the team's own, else a league-average stand-in (quick games, or a team
## that has not got one yet). The stand-in is the same man every time, so his counters add up.
func special(job: String) -> Player:
	var p: Player = null
	match job:
		"K":
			p = kicker
		"P":
			p = punter
		"LS":
			p = long_snapper
		"KR":
			p = kick_returner
		"PR":
			p = punt_returner
	if p != null:
		return p
	if not _stand_ins.has(job):
		var s := Player.new()
		s.full_name = {"K": "Kicker", "P": "Punter", "LS": "Long snapper", "KR": "Returner", "PR": "Returner"}.get(job, "Specialist")
		s.pos = job
		s.team_id = id
		var base: float = SpecialTeams.AVERAGE
		match job:
			"K":
				s.stats = {"kick_power": base, "kick_accuracy": base, "kickoff": base}
			"P":
				s.stats = {"punt_power": base, "punt_accuracy": base, "hang_time": base}
			"LS":
				s.stats = {"snap_accuracy": base, "snap_speed": base, "blocking": base}
			_:
				s.stats = {"speed": 72.0, "elusiveness": 70.0, "vision": 70.0, "hands": 70.0}
		_stand_ins[job] = s
	return _stand_ins[job]


## A coordinator at this level is "average"; above/below shifts the whole unit's matchups.
const COORD_REFERENCE: float = 78.0


func oc_rating() -> float:
	return (oc_calling + oc_adapt) / 2.0


func dc_rating() -> float:
	return (dc_calling + dc_adapt) / 2.0


func st_rating() -> float:
	return (st_calling + st_adapt) / 2.0


## How well drilled the kicking, punting and return units are, from -1 (a neglected unit, a 45) to +1 (an elite coordinator's, a 95):
## the coverage and blocking, the number of breakdowns and big returns. SpecialTeams turns it into yards, blocks and long returns.
func unit_edge() -> float:
	return clampf(coord_edge() + 0.35 * st_depth, -1.0, 1.0)


## The coordinator's part of the unit: how well he coaches and drills it.
func coord_edge() -> float:
	return clampf((st_rating() - 70.0) / 25.0, -1.0, 1.0)


## Game-plan bonus (rating points, +/-2.2) applied to every matchup on that side of the ball.
func coord_adj(side: String) -> float:
	var r: float = oc_rating() if side == "offense" else dc_rating()
	return clampf((r - COORD_REFERENCE) * 0.055, -2.2, 2.2)


func display_name() -> String:
	return "%s %s" % [city, nickname]


func player_at(slot: String) -> Player:
	return players.get(slot)


func unit_slots(side: String) -> Array:
	return off_slots if side == "offense" else def_slots


func all_players() -> Array:
	var out: Array = players.values()
	out.append_array(bench)
	out.append_array(hurt)
	return out


## A player hurt in this game leaves the field: a bench player of his position takes his place (a stinger comes back after
## `series` more of his unit's series; series < 0 = out for the game). Returns the substitution line.
func injure(p: Player, series: int, text: String) -> String:
	p.injury_text = text
	var slot: String = p.slot
	var line: String = ""
	var rep: Player = null
	if slot != "":
		for b in bench:
			if b.pos == p.pos and (rep == null or _better_sub(b, rep)):
				rep = b
		if rep == null:
			for b2 in bench:
				if rep == null or _better_sub(b2, rep):
					rep = b2      # nobody of his position is left: the best man on the bench plays out of position
		if rep != null:
			line = _swap(slot, rep, "injured")
			bench.erase(p)
	else:
		bench.erase(p)
	if series < 0:
		if slot != "" and starters.get(slot) == p and rep != null:
			starters[slot] = rep
		hurt.append(p)
	else:
		stinger_wait[p] = {"slot": slot, "series": series}
		hurt.append(p)
	return line


## One of a unit's series starts: the stingers of that unit wait one less (and come back when it is their turn).
func series_tick(side: String) -> void:
	for p in stinger_wait.keys():
		var w: Dictionary = stinger_wait[p]
		var is_off: bool = (p as Player).pos in ["QB", "RB", "WR", "TE", "OL"]
		if (side == "offense") != is_off:
			continue
		if int(w["series"]) <= 0:
			hurt.erase(p)
			stinger_wait.erase(p)
			(p as Player).injury_text = ""
			var slot: String = String(w["slot"])
			if slot != "" and players.get(slot) != p and starters.get(slot) == p:
				returning[slot] = p
			else:
				bench.append(p)
		else:
			w["series"] = int(w["series"]) - 1


## The dime with the third linebacker at the dime spot: he and the dime corner trade slots (LB_R and CB4) for the snap. Neither slot
## is on the field in the base or the nickel, so the trade is undone before the next call; reset() undoes it too.
var dime_swapped: bool = false


func dime_swap(on: bool) -> void:
	if on == dime_swapped or not players.has("LB_R") or not players.has("CB4"):
		return
	dime_swapped = on
	for d in [players, starters]:
		var a: Player = d.get("LB_R")
		d["LB_R"] = d.get("CB4")
		d["CB4"] = a
	for s in ["LB_R", "CB4"]:
		if players[s] != null:
			(players[s] as Player).slot = s


func reset() -> void:
	dime_swap(false)
	for slot in starters:
		players[slot] = starters[slot]
		(starters[slot] as Player).slot = String(slot)
	hurt = []
	stinger_wait = {}
	returning = {}
	bench = bench_all.duplicate()
	for p in bench:
		(p as Player).slot = ""
	for p in all_players():
		(p as Player).energy = 100.0
		(p as Player).injury_text = ""


# ---------------------------------------------------------------- ratings
# Team ratings (0-100) are weighted averages of the STARTERS' stats, using
# stat weights in the same spirit as the matchup kinds in playbook.json.

const W_OL_RUN := {"run_block": 0.3, "zone_block": 0.25, "gap_block": 0.25, "strength": 0.2}
const W_OL_PASS := {"pass_block": 0.65, "strength": 0.15, "awareness": 0.2}
const W_RB_RUN := {"vision": 0.4, "elusiveness": 0.3, "power": 0.3}
const W_TE_RUN := {"run_block": 1.0}
const W_QB := {"accuracy": 0.35, "processing": 0.35, "power": 0.15, "mobility": 0.15}
const W_RECEIVER := {"route_zone": 0.3, "route_man": 0.3, "hands": 0.25, "speed": 0.15}
const W_DL_RUN := {"run_defense": 0.4, "block_shed": 0.35, "strength": 0.25}
const W_LB_RUN := {"run_defense": 0.4, "tackling": 0.35, "block_shed": 0.25}
const W_DB_RUN := {"run_defense": 0.5, "tackling": 0.5}
const W_RUSH := {"pass_rush": 0.7, "speed": 0.15, "strength": 0.15}
const W_COVER := {"man_coverage": 0.4, "zone_coverage": 0.4, "speed": 0.1, "awareness": 0.1}

const OL_SLOTS: Array = ["LT", "LG", "C", "RG", "RT"]
const RECEIVER_SLOTS: Array = ["WR1", "WR2", "WR3", "TE"]
const DL_SLOTS: Array = ["DE_L", "DT_L", "DT_R", "DE_R"]
const LB_SLOTS: Array = ["LB_L", "LB_M", "LB_R"]
const DB_SLOTS: Array = ["CB_L", "CB_R", "S_F", "S_S"]


func _avg(slots: Array, weights: Dictionary) -> float:
	var total: float = 0.0
	for s in slots:
		total += (starters[s] as Player).weighted(weights)
	return total / float(slots.size())


## Returns {"off_run", "off_pass", "def_run", "def_pass", "overall"}, each 0-100.
func ratings() -> Dictionary:
	var off_run: float = 0.60 * _avg(OL_SLOTS, W_OL_RUN) \
			+ 0.30 * (starters["RB"] as Player).weighted(W_RB_RUN) \
			+ 0.10 * (starters["TE"] as Player).weighted(W_TE_RUN)
	var off_pass: float = 0.30 * _avg(OL_SLOTS, W_OL_PASS) \
			+ 0.35 * (starters["QB"] as Player).weighted(W_QB) \
			+ 0.35 * _avg(RECEIVER_SLOTS, W_RECEIVER)
	var def_run: float = 0.45 * _avg(DL_SLOTS, W_DL_RUN) \
			+ 0.30 * _avg(LB_SLOTS, W_LB_RUN) \
			+ 0.25 * _avg(DB_SLOTS, W_DB_RUN)
	var rush: float = 0.75 * _avg(DL_SLOTS, W_RUSH) + 0.25 * _avg(LB_SLOTS, W_RUSH)
	var cover: float = 0.75 * _avg(DB_SLOTS, W_COVER) + 0.25 * _avg(LB_SLOTS, W_COVER)
	var def_pass: float = 0.45 * rush + 0.55 * cover
	var out: Dictionary = {"off_run": off_run, "off_pass": off_pass, "def_run": def_run, "def_pass": def_pass,
			"oc": oc_rating(), "dc": dc_rating()}
	out["overall"] = (off_run + off_pass + def_run + def_pass) / 4.0
	return out


## Coach logic for the unit about to take the field. Returns at most ONE log line.
func rotate_unit(side: String, active: Array = []) -> Array:
	var events: Array = []
	if active.is_empty():
		active = BASE_OFF if side == "offense" else BASE_DEF
	if rest_in_blowouts and sub_rng != null and plan_budget.is_empty():
		for g in ["RB", "WR", "TE", "OL", "DL", "LB", "DB"]:
			plan_budget[g] = sub_rng.randi_range(4, 6)      # the first man off the bench at each position gets a few planned snaps a game
	for slot in active:
		var cur: Player = players[slot]
		var starter: Player = starters[slot]
		if returning.has(slot):
			var back: Player = returning[slot]
			returning.erase(slot)
			events.append(_swap(String(slot), back, "back from a stinger"))
			continue
		if hurt.has(starter):
			continue     # the starter is hurt and still out: his replacement stays
		if rest_in_blowouts and sub_rng != null:
			# planned rotation: the first man off the bench gets a short stint (two snaps) in a low-leverage moment
			if plan_stint.has(slot):
				if cur != starter and plan_open and int(plan_stint[slot]) > 0 and int(plan_budget.get(cur.pos, 0)) > 0:
					plan_stint[slot] = int(plan_stint[slot]) - 1
					plan_budget[cur.pos] = int(plan_budget[cur.pos]) - 1
					continue
				plan_stint.erase(slot)
				if cur != starter:
					events.append(_swap(String(slot), starter, "rotation over"))
					continue
			elif plan_open and cur == starter and cur.pos != "QB" and int(plan_budget.get(cur.pos, 0)) > 0 and not lowlev_slots.has(slot) and sub_rng.randf() < PLAN_CHANCE:
				var first: Player = null
				for b0 in bench:
					if b0.pos == cur.pos and b0.energy >= 55.0 and (first == null or _better_sub(b0, first)):
						first = b0
				if first != null and (not depth_ordered or first.depth_rank == 0):
					events.append(_swap(String(slot), first, "planned rotation"))
					plan_stint[slot] = 1
					plan_budget[cur.pos] = int(plan_budget[cur.pos]) - 1
					continue
		if rest_in_blowouts and not garbage_time:
			if blowout:
				if low_leverage > 0.0 and cur == starter and cur.pos != "QB" and sub_rng != null and sub_rng.randf() < low_leverage:
					var cands: Array = []
					for b2 in bench:
						if b2.pos == cur.pos and b2.energy >= 55.0:
							cands.append(b2)
					cands.sort_custom(func(x, y): return _better_sub(x, y))
					if not cands.is_empty():
						# usually the first man off the bench, sometimes the second or third
						var pick: int = 0
						var r: float = sub_rng.randf()
						if r > 0.6 and cands.size() > 1:
							pick = 1 if r < 0.95 or cands.size() < 3 else 2
						events.append(_swap(String(slot), cands[pick], "comfortable lead"))
						lowlev_slots[slot] = true
						continue
				# a starter the rest roll skipped is still pulled when he is spent: fall through to the tired check
				if cur != starter or cur.energy >= float(SUB_OUT_BELOW.get(cur.pos, 48.0)):
					continue
			elif lowlev_slots.has(slot):
				lowlev_slots.erase(slot)
				if cur != starter:
					events.append(_swap(String(slot), starter, "back in, the game is close"))
					continue
		if garbage_time:
			# game in hand: backups play (the freshest same-position player on the bench)
			if cur == starter:
				var rep: Player = null
				for b in bench:
					if b.pos == cur.pos and (rep == null or _better_sub(b, rep)):
						rep = b
				if rep != null:
					events.append(_swap(String(slot), rep, "game in hand"))
			continue
		if cur != starter and starter.energy >= float(STARTER_BACK_AT.get(starter.pos, 80.0)) and starter.energy > cur.energy + 8.0:
			events.append(_swap(String(slot), starter, "rested"))
			continue
		if cur.pos == "QB" or cur.energy >= float(SUB_OUT_BELOW.get(cur.pos, 48.0)):
			continue
		var best: Player = null
		for b in bench:
			if b.pos == cur.pos and b.energy > cur.energy + SUB_NEEDS_GAIN:
				if best == null or _better_sub(b, best):
					best = b
		if best != null:
			events.append(_swap(String(slot), best, "tired"))
	if events.is_empty():
		return []
	return ["%s sub: %s" % [nickname, ", ".join(events)]]


## Which of two bench candidates the coach sends in: the fresher one, or (career teams) the one higher in his depth order.
func _better_sub(a: Player, b: Player) -> bool:
	if depth_ordered:
		return a.depth_rank < b.depth_rank
	return a.energy > b.energy


func _swap(slot: String, incoming: Player, why: String) -> String:
	var out: Player = players[slot]
	bench.erase(incoming)
	if not hurt.has(out):
		bench.append(out)
	players[slot] = incoming
	incoming.slot = slot
	incoming.bench_reason = ""
	out.slot = ""
	out.bench_reason = why
	return "%s in for %s (%s, %d%%)" % [incoming.full_name, out.full_name, why, roundi(out.energy)]


## After a snap: the active unit loses energy, everyone else (other unit + bench) recovers.
func tick(active_side: String, rest_amount: float, drain_mult: float, active_slots: Array = []) -> void:
	var active: Array = []
	var slots: Array = active_slots
	if slots.is_empty():
		slots = BASE_OFF if active_side == "offense" else BASE_DEF
	for s in slots:
		active.append(players[s])
	for p in all_players():
		if active.has(p):
			(p as Player).drain(drain_mult)
		else:
			(p as Player).recover(rest_amount)


func recover_all(amount: float) -> void:
	for p in all_players():
		(p as Player).recover(amount)


static func from_dict(d: Dictionary, schema: Dictionary) -> Team:
	var t := Team.new()
	t.id = String(d["id"])
	t.city = String(d["city"])
	t.nickname = String(d["nickname"])
	t.color = Color.html(String(d["color"]))
	t.base_color = t.color
	t.alt_color = Color.html(String(d.get("alt", "#F2F2F2")))
	var oc: Dictionary = d.get("oc", {})
	t.oc_name = String(oc.get("name", "Offensive Coordinator"))
	t.oc_title = String(oc.get("title", "OC"))
	t.oc_calling = float(oc.get("play_calling", 70))
	t.oc_adapt = float(oc.get("adaptability", 70))
	var dc: Dictionary = d.get("dc", {})
	t.dc_name = String(dc.get("name", "Defensive Coordinator"))
	t.dc_title = String(dc.get("title", "DC"))
	t.dc_calling = float(dc.get("play_calling", 70))
	t.dc_adapt = float(dc.get("adaptability", 70))
	t.dc_nickel_lean = float(dc.get("nickel_lean", PackageRules.default_lean(t.dc_name)))
	var stc: Dictionary = d.get("st", {})
	t.st_name = String(stc.get("name", "Special Teams Coordinator"))
	t.st_calling = float(stc.get("play_calling", 70))
	t.st_adapt = float(stc.get("adaptability", 70))
	for side in ["offense", "defense"]:
		var roster: Dictionary = d[side]
		for slot in roster:
			var p: Player = _make_player(roster[slot], schema, t.id)
			p.slot = String(slot)
			t.players[p.slot] = p
			t.starters[p.slot] = p
			if side == "offense":
				t.off_slots.append(p.slot)
			else:
				t.def_slots.append(p.slot)
	for row in d.get("bench", []):
		t.bench_all.append(_make_player(row, schema, t.id))
	t.bench = t.bench_all.duplicate()
	return t


static func _make_player(row: Array, schema: Dictionary, team_id: String) -> Player:
	var p := Player.new()
	p.full_name = String(row[0])
	p.number = int(row[1])
	p.pos = String(row[2])
	p.team_id = team_id
	var keys: Array = schema[p.pos]
	var vals: Array = row[3]
	for i in mini(keys.size(), vals.size()):      # (a Quick Game block without the newer stats: the engine falls back for them)
		p.stats[String(keys[i])] = float(vals[i])
	return p
