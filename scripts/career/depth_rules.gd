class_name DepthRules
extends RefCounted
## How a roster becomes a depth chart: which engine slots a position can fill, what it costs to play a man out of position, and
## the per-position "overall" (the engine's own stat weights, so a rating means what it does on the field).

## Slot -> {kind, prefer: {detail position: penalty (0 = natural)}}. Fill order matters (the most specific slots first).
const SLOTS: Dictionary = {
	"QB": {"kind": "QB", "prefer": {"QB": 0}},
	"C": {"kind": "OL_C", "prefer": {"C": 0, "G": 3, "T": 8}},
	"LT": {"kind": "OL_T", "prefer": {"T": 0, "G": 4, "C": 6}},
	"RT": {"kind": "OL_T", "prefer": {"T": 0, "G": 4, "C": 6}},
	"LG": {"kind": "OL_G", "prefer": {"G": 0, "C": 2, "T": 4}},
	"RG": {"kind": "OL_G", "prefer": {"G": 0, "C": 2, "T": 4}},
	"RB": {"kind": "RB", "prefer": {"RB": 0, "FB": 6}},
	"FB": {"kind": "FB", "prefer": {"FB": 0, "RB": 10}},
	"TE": {"kind": "TE", "prefer": {"TE": 0}},
	"TE2": {"kind": "TE", "prefer": {"TE": 0}},
	"TE3": {"kind": "TE", "prefer": {"TE": 0}},
	"WR1": {"kind": "WR", "prefer": {"WR": 0}},
	"WR2": {"kind": "WR", "prefer": {"WR": 0}},
	"WR3": {"kind": "WR", "prefer": {"WR": 0}},
	"DE_L": {"kind": "DE", "prefer": {"DE": 0, "DT": 5}},
	"DE_R": {"kind": "DE", "prefer": {"DE": 0, "DT": 5}},
	"DT_L": {"kind": "DT", "prefer": {"DT": 0, "DE": 4}},
	"DT_R": {"kind": "DT", "prefer": {"DT": 0, "DE": 4}},
	"LB_M": {"kind": "LB", "prefer": {"MLB": 0, "OLB": 3}},
	"LB_L": {"kind": "LB", "prefer": {"OLB": 0, "MLB": 2}},
	"LB_R": {"kind": "LB", "prefer": {"OLB": 0, "MLB": 2}},
	"CB_L": {"kind": "CB", "prefer": {"CB": 0, "NB": 0, "S": 7}},     # a nickel may start outside with no penalty: his stats decide
	"CB_R": {"kind": "CB", "prefer": {"CB": 0, "NB": 0, "S": 7}},
	"S_F": {"kind": "S", "prefer": {"S": 0, "CB": 5}},
	"S_S": {"kind": "S", "prefer": {"S": 0, "CB": 5}},
	# the nickel and dime corners are graded at the NB kind (a slot corner who tackles and rushes), and a nickel specialist is
	# favoured there by FAVOR points over an outside corner with the same NB overall
	"CB3": {"kind": "NB", "prefer": {"NB": 0, "CB": 0, "S": 7}, "favor": {"NB": 3.0}},
	"CB4": {"kind": "NB", "prefer": {"NB": 0, "CB": 0, "S": 7}, "favor": {"NB": 3.0}},
}

## The order slots are filled in (a position with few candidates first, so the natural center is not taken for a guard).
const FILL_ORDER: Array = ["QB", "C", "LT", "RT", "LG", "RG", "RB", "FB", "TE", "TE2", "TE3", "WR1", "WR2", "WR3",
		"DE_L", "DE_R", "DT_L", "DT_R", "LB_M", "LB_L", "LB_R", "CB_L", "CB_R", "S_F", "S_S", "CB3", "CB4"]

## The eleven base slots on each side; the others (TE2, TE3, FB, CB3, CB4) are the role players of the formations.
const BASE_SLOTS: Array = ["QB", "RB", "TE", "WR1", "WR2", "WR3", "LT", "LG", "C", "RG", "RT", "DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R", "S_F", "S_S"]
const OFFENSE_SLOTS: Array = ["QB", "RB", "TE", "WR1", "WR2", "WR3", "LT", "LG", "C", "RG", "RT", "TE2", "TE3", "FB"]
const DEFENSE_SLOTS: Array = ["DE_L", "DT_L", "DT_R", "DE_R", "LB_L", "LB_M", "LB_R", "CB_L", "CB_R", "S_F", "S_S", "CB3", "CB4"]

## kind -> stat weights.
const WEIGHTS: Dictionary = {
	"QB": {"accuracy": 0.35, "processing": 0.35, "power": 0.15, "mobility": 0.15},
	"RB": {"vision": 0.35, "elusiveness": 0.25, "power": 0.2, "speed": 0.1, "hands": 0.1},
	"FB": {"run_block": 0.4, "power": 0.3, "pass_block": 0.15, "hands": 0.15},
	"WR": {"route_zone": 0.25, "route_man": 0.25, "hands": 0.25, "speed": 0.15, "elusiveness": 0.1},
	"TE": {"route_man": 0.15, "route_zone": 0.15, "hands": 0.2, "run_block": 0.25, "pass_block": 0.1, "speed": 0.1, "elusiveness": 0.05},
	"OL_T": {"pass_block": 0.35, "run_block": 0.2, "zone_block": 0.1, "gap_block": 0.1, "strength": 0.1, "awareness": 0.1, "speed": 0.05},
	"OL_G": {"run_block": 0.25, "pass_block": 0.2, "zone_block": 0.15, "gap_block": 0.15, "strength": 0.15, "awareness": 0.1},
	"OL_C": {"run_block": 0.2, "pass_block": 0.2, "zone_block": 0.15, "gap_block": 0.15, "strength": 0.1, "awareness": 0.2},
	"DE": {"pass_rush": 0.35, "speed": 0.1, "run_defense": 0.2, "block_shed": 0.15, "tackling": 0.1, "strength": 0.1},   # the pass and run sides count equally (0.45 each)
	"DT": {"pass_rush": 0.35, "speed": 0.05, "run_defense": 0.2, "block_shed": 0.15, "tackling": 0.05, "strength": 0.2},   # (0.40 each, the rest is strength)
	"LB": {"run_defense": 0.2, "tackling": 0.2, "block_shed": 0.1, "zone_coverage": 0.15, "man_coverage": 0.1, "pass_rush": 0.05, "speed": 0.1, "awareness": 0.1},
	# CB: measured in the engine 2026-12-28 (tools/stat_effect.gd, PRESET=full, -10 on both starting corners, 100 games a team):
	# the points and yards a play each stat is worth, averaged. Man coverage is light because a corner sees ~21 man reps a game
	# to ~71 zone reps (man is 27% of dropbacks, tools/cb_rep_mix.gd); run defense counts the ~43 receiver blocks a game.
	"CB": {"speed": 0.22, "zone_coverage": 0.19, "tackling": 0.18, "run_defense": 0.14, "awareness": 0.13, "man_coverage": 0.08, "ball_skills": 0.06},
	# NB (the nickel / dime corner, CB3 and CB4): weighted like a strong safety, with the blitz. Starting weights 2026-12-28; see
	# NICKEL_CORNER notes in the plan for the engine measurement (tools/stat_effect.gd on CB3).
	"NB": {"zone_coverage": 0.18, "man_coverage": 0.12, "tackling": 0.17, "run_defense": 0.13, "pass_rush": 0.10, "speed": 0.14, "awareness": 0.10, "ball_skills": 0.06},
	"S": {"zone_coverage": 0.25, "man_coverage": 0.15, "tackling": 0.15, "run_defense": 0.15, "ball_skills": 0.1, "speed": 0.1, "awareness": 0.1},
	"K": {"kick_accuracy": 0.5, "kick_power": 0.4, "kickoff": 0.1},
	"P": {"punt_power": 0.4, "punt_accuracy": 0.3, "hang_time": 0.3},
	"LS": {"snap_accuracy": 0.5, "snap_speed": 0.3, "blocking": 0.2},
}

## The specialists: they are not on the engine's 27 slots; the roster keeps them apart (TeamRoster.specials) with the two returners.
const SPECIALISTS: Array = ["K", "P", "LS"]
## What makes a returner (any of these the player has counts, so a back, a receiver and a defensive back can all be rated).
const RETURN_WEIGHTS: Dictionary = {"speed": 0.35, "elusiveness": 0.25, "vision": 0.15, "hands": 0.1, "ball_skills": 0.1, "power": 0.05}
const RETURN_GROUPS: Array = ["RB", "WR", "DB"]

## The smallest number of ACTIVE players per position the cut-down must keep.
const MIN_ACTIVE: Dictionary = {"QB": 2, "RB": 3, "FB": 1, "WR": 5, "TE": 3, "OL": 8, "DL": 8, "LB": 5, "CB": 5, "S": 3, "K": 1, "P": 1, "LS": 1}


## The finer position of a record (T, G, C, DE, DT, MLB, OLB, CB, NB, S, QB, RB, FB, WR, TE).
static func detail_of(rec: PlayerRecord) -> String:
	return rec.detail if rec.detail != "" else rec.position


## The counting group for the cut-down minimums: CB and S are separate, OL and DL are not split.
static func cut_group(rec: PlayerRecord) -> String:
	var d: String = detail_of(rec)
	match d:
		"T", "G", "C":
			return "OL"
		"DE", "DT":
			return "DL"
		"MLB", "OLB":
			return "LB"
		"NB":
			return "CB"
	return d


## The 0-100 overall of a player AT a kind of slot (the kinds in WEIGHTS), from his stat block.
static func overall_at(stats: Dictionary, kind: String) -> float:
	var w: Dictionary = WEIGHTS[kind]
	var total: float = 0.0
	var wsum: float = 0.0
	for k in w:
		total += float(stats.get(k, 50.0)) * float(w[k])
		wsum += float(w[k])
	return total / wsum


## How good a man is as a returner, 0-100, from the stats he has (a defensive back has no elusiveness, so only what he has counts).
static func return_rating(stats: Dictionary) -> float:
	var total: float = 0.0
	var wsum: float = 0.0
	for k in RETURN_WEIGHTS:
		if stats.has(k):
			total += float(stats[k]) * float(RETURN_WEIGHTS[k])
			wsum += float(RETURN_WEIGHTS[k])
	return total / wsum if wsum > 0.0 else 50.0


## His overall at his own natural slot kind.
static func natural_overall(rec: PlayerRecord) -> float:
	return overall_at(rec.stats, natural_kind(rec))


static func natural_kind(rec: PlayerRecord) -> String:
	return kind_for_detail(detail_of(rec))


static func kind_for_detail(detail: String) -> String:
	match detail:
		"T":
			return "OL_T"
		"G":
			return "OL_G"
		"C":
			return "OL_C"
		"MLB", "OLB":
			return "LB"
	return detail


## How good he is at this slot, with the out-of-position cost; -1000 when the slot is not for him at all.
static func fit(rec: PlayerRecord, slot: String) -> float:
	var spec: Dictionary = SLOTS[slot]
	var prefer: Dictionary = spec["prefer"]
	var d: String = detail_of(rec)
	if not prefer.has(d):
		return -1000.0
	if rec.engine_group() != _slot_group(slot):
		return -1000.0
	return overall_at(rec.stats, String(spec["kind"])) - float(prefer[d]) + float((spec.get("favor", {}) as Dictionary).get(d, 0.0))


static func _slot_group(slot: String) -> String:
	var kind: String = String(SLOTS[slot]["kind"])
	match kind:
		"OL_T", "OL_G", "OL_C":
			return "OL"
		"DE", "DT":
			return "DL"
		"CB", "NB", "S":
			return "DB"
	return kind


## The slots whose men a team measures when it asks how badly it needs a player at `det`: the starting slots he plays naturally,
## or for the nickel his package slot (CB3).
static func need_slots(det: String) -> Array:
	if det == "NB":
		return ["CB3"]
	var out: Array = []
	for slot in BASE_SLOTS:
		if int(SLOTS[slot]["prefer"].get(det, 1)) == 0:
			out.append(slot)
	return out


## The finer position a slot's man counts for in the league's "good starter" bars: the nickel slot counts for NB whoever plays
## it, and a nickel starting outside counts as a corner.
static func bar_key(slot: String, rec: PlayerRecord) -> String:
	if slot == "CB3":
		return "NB"
	var d: String = detail_of(rec)
	return "CB" if d == "NB" else d
