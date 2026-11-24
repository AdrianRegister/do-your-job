class_name PlayerRole
extends RefCounted
## Base class for "the position the human plays". A role never rolls dice itself;
## it only answers questions about a PlayContext from its player's point of view:
## what is my assignment, who is my matchup, how did I do.
##
## To add a new position (e.g. cornerback): subclass this, set `side`, list its
## slots, override record()/recap_rows()/outcome_text(), and register it in
## RoleRegistry. Matchups already carry both slot ids, so most work is data.

var team: Team
var slot: String = ""
var me: Player                        # the human's player (may be benched by the coach)
var side: String = "offense"          # side of the ball this role plays on
var group_label: String = "Player"
var tally: Dictionary = {}            # per-game counters filled by record()


func _init(t: Team, s: String) -> void:
	team = t
	slot = s
	me = t.player_at(s)


func player() -> Player:
	return me


func on_bench() -> bool:
	return team.player_at(slot) != me


func is_on_field(ctx: PlayContext) -> bool:
	if ctx.kind != "scrimmage":
		return false
	if on_bench():
		return false
	if not ctx.slot_active(side == "offense", slot):
		return false   # the personnel / package on the field this snap replaced him
	return (ctx.off_team == team) == (side == "offense")


func _my_slot(m: Matchup) -> String:
	return m.off_slot if side == "offense" else m.def_slot


func primary_matchup(ctx: PlayContext) -> Matchup:
	if not is_on_field(ctx):
		return null
	for m in ctx.matchups:
		if _my_slot(m) == slot:
			return m
	return null


func your_player(m: Matchup) -> Player:
	return m.off_player if side == "offense" else m.def_player


func their_player(m: Matchup) -> Player:
	return m.def_player if side == "offense" else m.off_player


func their_slot(m: Matchup) -> String:
	return m.def_slot if side == "offense" else m.off_slot


func your_rating(m: Matchup) -> float:
	return m.off_rating() if side == "offense" else m.def_rating()


func their_rating(m: Matchup) -> float:
	return m.def_rating() if side == "offense" else m.off_rating()


func your_win_prob(m: Matchup) -> float:
	var p: float = m.win_prob()
	return p if side == "offense" else 1.0 - p


## Rating points you gain (+) or lose (-) from stamina in this matchup.
func your_stamina_adj(m: Matchup) -> float:
	var a: float = m.stamina_adj()
	return a if side == "offense" else -a


func you_won(m: Matchup) -> bool:
	return m.won if side == "offense" else not m.won


func your_stat_keys(m: Matchup) -> Array:
	return (m.off_weights if side == "offense" else m.def_weights).keys()


func their_stat_keys(m: Matchup) -> Array:
	return (m.def_weights if side == "offense" else m.off_weights).keys()


func assignment_text(ctx: PlayContext) -> String:
	var m: Matchup = primary_matchup(ctx)
	if m == null:
		return ""
	if m.text == "":
		var foe: String = their_player(m).full_name
		if m.role == "route" or m.role == "route_rep":
			return "Run your route against %s: win the rep and get open." % foe
		return "Win your rep against %s." % foe
	return m.text


## Flavour line for how the rep went. Subclasses override with position-specific wording.
func outcome_text(m: Matchup) -> String:
	if you_won(m):
		return "You won the rep."
	return "You lost the rep."


## Called by GameState for every resolved snap, BEFORE fatigue is applied.
func record(_ctx: PlayContext, _res: PlayResult) -> void:
	pass


## Did this rep actually affect the play? A screen block only matters if the screen was completed;
## losing one on a throw-away or incompletion must not hurt (or help) the player.
func rep_mattered(m: Matchup, res: PlayResult) -> bool:
	if m != null and m.role == "screen":
		return res.outcome == "complete"
	return true


## NFL-style tackle credit for THIS snap: {solo, ast, tfl, sack}. A shared tackle gives the tackler and his
## partner an assist each (no solo); a sack is a solo tackle (or an assist each when shared) and half sacks split.
func tackle_credit(ctx: PlayContext, res: PlayResult) -> Dictionary:
	var out: Dictionary = {"solo": 0, "ast": 0, "tfl": 0.0, "sack": 0.0}
	if ctx.kind != "scrimmage":
		return out
	var shared: bool = not res.assist_slots.is_empty()
	var tackled: bool = ["run", "fumble_lost", "complete"].has(res.outcome) and not res.touchdown
	if tackled and res.tackler_slot == slot:
		out["solo"] = 0 if shared else 1
		out["ast"] = 1 if shared else 0
		if res.yards < 0:
			out["tfl"] = 0.5 if shared else 1.0
	elif tackled and res.assist_slots.has(slot):
		out["ast"] = 1
		if res.yards < 0:
			out["tfl"] = 0.5
	if res.sack_credits.has(slot):
		var v: float = float(res.sack_credits[slot])
		out["sack"] = v
		out["tfl"] = float(out["tfl"]) + v
		if v >= 1.0:
			out["solo"] = int(out["solo"]) + 1
		else:
			out["ast"] = int(out["ast"]) + 1
	return out


## Adds this snap's tackle / sack / forced-fumble / recovery credit to the role's tally.
func apply_defense_credit(ctx: PlayContext, res: PlayResult) -> void:
	var c: Dictionary = tackle_credit(ctx, res)
	tally["solo"] = int(tally.get("solo", 0)) + int(c["solo"])
	tally["assists"] = int(tally.get("assists", 0)) + int(c["ast"])
	tally["tackles"] = int(tally.get("solo", 0)) + int(tally.get("assists", 0))
	tally["tfl"] = float(tally.get("tfl", 0.0)) + float(c["tfl"])
	tally["sacks"] = float(tally.get("sacks", 0.0)) + float(c["sack"])
	if res.forced_by == slot:
		tally["ff"] = int(tally.get("ff", 0)) + 1
	if res.recovered_by == slot:
		tally["fr"] = int(tally.get("fr", 0)) + 1


## "8 tackles (3 solo)" - the NFL way of writing a defender's total.
func tackle_line() -> String:
	var tot: int = int(tally.get("tackles", 0))
	return "%d tackle%s (%d solo, %d assist%s)" % [tot, "" if tot == 1 else "s", int(tally.get("solo", 0)),
			int(tally.get("assists", 0)), "" if int(tally.get("assists", 0)) == 1 else "s"]


## The grade word of a rep from the human's point of view (the matchup grade is the offense's).
func grade_text(m: Matchup) -> String:
	if side == "defense":
		return String({"DOMINANT WIN": "BEATEN BADLY", "WIN": "LOSS", "LOSS": "WIN", "BEATEN BADLY": "DOMINANT WIN"}.get(m.grade, m.grade))
	return m.grade


## A short caption for the human's own pre-snap choice, shown on the field (animation).
func choice_caption(_ctx: PlayContext) -> String:
	return ""


## Short lines for the live stats panel: only what matters for THIS position.
func live_stat_lines() -> Array:
	return []


## Rows of [label, value] for the recap screen.
func recap_rows() -> Array:
	return []


## 0-99 grade for the recap, or -1 if you never played.
func grade() -> float:
	return -1.0


# ---------------------------------------------------------------- pre-snap decisions

## Read ids (see data/choices.json) this player gets a hint of on this snap, e.g. ["defense_look"].
func read_ids(_ctx: PlayContext) -> Array:
	return []


## The choice groups available to the player on this snap. Each group is a Dictionary:
## {id, handler, head, default, read, selected, options: [{key, label, desc, bonus, hold, stamina}]}
## Built from data/choices.json via ChoiceBook; options carry their bonus against THIS opponent.
func choice_groups(_ctx: PlayContext, _m: Matchup) -> Array:
	return []


func find_group(ctx: PlayContext, m: Matchup, group_id: String) -> Dictionary:
	for g in choice_groups(ctx, m):
		if String(g["id"]) == group_id:
			return g
	return {}


## The option the player currently has selected in a group (the default until he picks).
func selected_option(ctx: PlayContext, group: Dictionary) -> String:
	return String(ctx.choices.get(String(group["id"]), group["default"]))


## How this snap moved the unit's momentum: {"delta": float, "note": String}.
func momentum_delta(_ctx: PlayContext, _res: PlayResult) -> Dictionary:
	return {"delta": 0.0, "note": ""}


## Title of the matchup on the pre-snap card (a role can hide what the player is not supposed to know yet).
func matchup_label(m: Matchup) -> String:
	return m.label


func momentum_label() -> String:
	return "Offense momentum from your play"


## Name of the role's flavored momentum channel ("" = none), and the hook GameState calls with its value.
func flavor_label() -> String:
	return ""


func note_flavor(_delta: float, _level: float) -> void:
	pass


## How much faster the opposing unit tires because of this role's flavored channel (1.0 = no effect).
func defense_drain_mult(_flavor: float) -> float:
	return 1.0


## Called by GameState with the delta and the resulting momentum level (for stat tracking).
func note_momentum(_delta: float, _level: float) -> void:
	pass
