class_name Player
extends RefCounted
## One player. All behaviour is driven by the `stats` dictionary (0-99 ratings)
## plus a running `energy` (stamina) value that coaches manage via rotation.

## Energy lost per snap on the field, by stat group.
const DRAIN := {"OL": 3.5, "QB": 1.2, "RB": 5.6, "WR": 4.0, "TE": 4.5, "DL": 4.8, "LB": 4.2, "DB": 3.8}

## Global stamina pace. Tuned so starter snap shares match NFL usage over a ~125-snap game.
const DRAIN_SCALE: float = 0.88

var full_name: String = ""
var pos: String = ""       # stat group: OL, QB, RB, WR, TE, DL, LB, DB
var slot: String = ""      # field slot while on the field ("" on the bench)
var bench_reason: String = ""   # why the coach took him out (the last substitution's reason; "" when he never played this game)
var number: int = 0
var team_id: String = ""
var uid: String = ""       # the career record id (empty in Quick Game)
var stats: Dictionary = {}
var energy: float = 100.0
var drain_mult: float = 1.0     # one-shot extra cost for the next snap (e.g. an aggressive technique)
var stamina_mult: float = 1.0   # career: conditioning slows the drain a little (below 1.0)
var depth_rank: int = 0         # career: the coaches' order among the bench players of a position (0 = first off the bench)
var age: int = 25               # career: for the injury hazard
var fragility: float = 1.0      # career: how injury-prone he is (hidden; 1.0 = the league average)
var reinjury_mult: float = 1.0  # career: extra injury risk for the first games after coming back from an injury
var injury_text: String = ""    # hurt in THIS game: what it is ("" = healthy)


func stat(key: String) -> float:
	return float(stats.get(key, 50.0))


## Weighted average of stats. Missing stats count as 50 (league-average).
func weighted(weights: Dictionary) -> float:
	var total: float = 0.0
	var wsum: float = 0.0
	for k in weights:
		var w: float = float(weights[k])
		total += stat(String(k)) * w
		wsum += w
	if wsum <= 0.0:
		return 50.0
	return total / wsum


func last_name() -> String:
	var parts: PackedStringArray = full_name.split(" ")
	if parts.size() > 2:
		return parts[parts.size() - 2] + " " + parts[parts.size() - 1]
	return parts[parts.size() - 1]


func drain(mult: float = 1.0) -> void:
	energy = maxf(0.0, energy - float(DRAIN.get(pos, 3.5)) * DRAIN_SCALE * mult * drain_mult * stamina_mult)
	drain_mult = 1.0


func recover(amount: float) -> void:
	energy = minf(100.0, energy + amount)


## Extra rating loss once a player is truly gassed (below 35% energy).
func tired_penalty() -> float:
	return maxf(0.0, 35.0 - energy) * 0.3
