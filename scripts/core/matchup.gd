class_name Matchup
extends RefCounted
## One player-vs-player contest inside a play. `won` always means "the OFFENSE won".
## Win probability is a logistic curve over the weighted-stat rating gap, clamped so
## nothing is ever guaranteed (8% - 92%).

const SCALE: float = 12.0
const MIN_P: float = 0.08
const MAX_P: float = 0.92

var kind: String = ""
var label: String = ""
var role: String = "block"   # block | rush | screen | route | carry | yac
var off_slot: String = ""
var def_slot: String = ""
var off_player: Player
var def_player: Player
var off_weights: Dictionary = {}
var def_weights: Dictionary = {}
var edge: float = 0.0        # scheme-level offensive advantage (see playbook.json)
var max_p: float = MAX_P     # per-kind ceiling (pass protection can exceed 92%)
var hold_mult: float = 1.0   # technique effect on the chance this blocker draws a holding flag
var off_bonus: float = 0.0   # play-specific offense bonus (combo block, quick game...)
var def_bonus: float = 0.0   # defense-call bonus (blitz, coverage shell...)
var weight: float = 1.0      # contribution to the blocking-share of a run
var dom_share: float = 0.35  # the share of the offense's winning rolls that grade dominant; a kind can make them rarer
var def_dom_share: float = 0.35  # the share of the defense's winning rolls that grade dominant (the offense "beaten badly")
var text: String = ""        # assignment text shown to the player
var meta: Dictionary = {}    # route data (depth, class, yac)

var rolled: bool = false
var roll: float = 0.0
var p_roll: float = 0.0       # the win chance the roll was made against
var won: bool = false
var grade: String = ""


func off_rating() -> float:
	return off_player.weighted(off_weights) + off_bonus


func def_rating() -> float:
	return def_player.weighted(def_weights) + def_bonus


## Offense-perspective rating shift from relative stamina (fresher side gains up to 10)
## plus a penalty for anyone who is truly gassed.
func stamina_adj() -> float:
	var gap: float = clampf((off_player.energy - def_player.energy) * 0.2, -10.0, 10.0)
	return gap - off_player.tired_penalty() + def_player.tired_penalty()


func win_prob() -> float:
	var diff: float = off_rating() + edge - def_rating() + stamina_adj()
	var p: float = 1.0 / (1.0 + exp(-diff / SCALE))
	return clampf(p, MIN_P, max_p)


func do_roll(rng: RandomNumberGenerator) -> void:
	if rolled:
		return
	rolled = true
	var p: float = win_prob()
	roll = rng.randf()
	p_roll = p
	won = roll < p
	if won:
		grade = "DOMINANT WIN" if roll < p * dom_share else "WIN"
	else:
		grade = "BEATEN BADLY" if roll > p + (1.0 - p) * (1.0 - def_dom_share) else "LOSS"


## Ball carrier vs tackler contests (missed / broken tackles come from these).
func is_tackle() -> bool:
	return kind == "rb_run" or kind == "rb_open" or kind == "wr_carry" or kind == "qb_run" or kind == "yac"


## A pancake: a block won by a wide margin (the best 7% of the winning rolls; the NFL's rate is about one a game for a starter).
## The engine's DOMINANT WIN (best 35%) still drives the knocked-down defender and the run; this is the stat and the call-out.
const PANCAKE_SHARE: float = 0.07


func is_pancake() -> bool:
	return rolled and won and grade == "DOMINANT WIN" and roll < p_roll * PANCAKE_SHARE


func is_blocking() -> bool:
	return role == "block" or role == "rush" or role == "screen"


func beaten_badly() -> bool:
	return rolled and grade == "BEATEN BADLY"
