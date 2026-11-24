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
var garbage_time: bool = false   # a huge lead late: the coach pulls the starters
const BASE_OFF: Array = ["QB", "RB", "TE", "WR1", "WR2", "WR3", "LT", "LG", "C", "RG", "RT"]
const BASE_DEF: Array = ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R", "S_F", "S_S"]
var off_slots: Array = []
var def_slots: Array = []

# Coordinators: play_calling = quality of counter-picks, adaptability = pre-snap reads/audibles
var oc_name: String = ""
var oc_calling: float = 70.0
var oc_adapt: float = 70.0
var dc_name: String = ""
var dc_calling: float = 70.0
var dc_adapt: float = 70.0

## A coordinator at this level is "average"; above/below shifts the whole unit's matchups.
const COORD_REFERENCE: float = 78.0


func oc_rating() -> float:
	return (oc_calling + oc_adapt) / 2.0


func dc_rating() -> float:
	return (dc_calling + dc_adapt) / 2.0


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
	return out


func reset() -> void:
	for slot in starters:
		players[slot] = starters[slot]
		(starters[slot] as Player).slot = String(slot)
	bench = bench_all.duplicate()
	for p in bench:
		(p as Player).slot = ""
	for p in all_players():
		(p as Player).energy = 100.0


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
	for slot in active:
		var cur: Player = players[slot]
		var starter: Player = starters[slot]
		if garbage_time:
			# game in hand: backups play (the freshest same-position player on the bench)
			if cur == starter:
				var rep: Player = null
				for b in bench:
					if b.pos == cur.pos and (rep == null or b.energy > rep.energy):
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
				if best == null or b.energy > best.energy:
					best = b
		if best != null:
			events.append(_swap(String(slot), best, "tired"))
	if events.is_empty():
		return []
	return ["%s sub: %s" % [nickname, ", ".join(events)]]


func _swap(slot: String, incoming: Player, why: String) -> String:
	var out: Player = players[slot]
	bench.erase(incoming)
	bench.append(out)
	players[slot] = incoming
	incoming.slot = slot
	out.slot = ""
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
	t.oc_calling = float(oc.get("play_calling", 70))
	t.oc_adapt = float(oc.get("adaptability", 70))
	var dc: Dictionary = d.get("dc", {})
	t.dc_name = String(dc.get("name", "Defensive Coordinator"))
	t.dc_calling = float(dc.get("play_calling", 70))
	t.dc_adapt = float(dc.get("adaptability", 70))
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
	for i in keys.size():
		p.stats[String(keys[i])] = float(vals[i])
	return p
