class_name PlayContext
extends RefCounted
## Everything known about a snap BEFORE it is resolved: the two calls and the
## matchups they create. The UI shows this pre-snap; the resolver rolls it.

var conversion: bool = false     # a two-point try (the snap is a scrimmage play from the 2-yard line)
var kind: String = "scrimmage"   # scrimmage | punt | field_goal | xp | kickoff (the last two only when a human kicks them)
var kick: Dictionary = {}        # a kick in a game with a human kicker or punter: {kind, user (does a human kick it), wind, hint, dist, call, rcall}
var off_team: Team
var def_team: Team
var off_call: Dictionary = {}
var def_call: Dictionary = {}
var matchups: Array = []         # Array[Matchup]
var scheme_adv: float = 0.0      # rating points the offense gains (+) / loses (-) from the call pairing
var oc_adj: float = 0.0          # coordinator game-plan bonus for offensive matchups
var dc_adj: float = 0.0          # coordinator game-plan bonus for defensive matchups
var dc_read: bool = false        # the DC read the formation and switched his call
var audible: bool = false        # the OC audibled at the line
var momentum_adj: float = 0.0    # offense momentum built by the human lineman's play (rating points)

# --- pre-snap decisions
var protection: String = "slide"   # center's pass-protection call: slide | man | max
var prot_best: String = "slide"      # the call that is actually best on this snap
var prot_best_bonus: float = 0.0     # ...and its value
var prot_rush: float = 0.0         # rating points the call currently adds to pass-protection matchups
var prot_route: float = 0.0        # rating points it currently adds to route matchups (max protect: negative)
var reads: Dictionary = {}         # read id -> {hint, correct, shown, intro}: what the human SEES (may be wrong)
var choices: Dictionary = {}       # choice group id -> option key the human selected
var choice_fx: Dictionary = {}     # choice group id -> {bonus, hold, stamina} currently applied to his matchup
var catch_fx: Dictionary = {}      # the human receiver's catch-style choice: {slot, comp_open, comp_tight, yac, exp, int}
var run_fx: Dictionary = {}        # choice group id -> {mean, sd, exp, fumble}: the human back's run-style choices
var def_momentum_adj: float = 0.0   # defense momentum built by the human defender (rating points)
var stuff: float = 0.0             # run-stuff momentum a human linebacker has built across the front
var human_slot: String = ""         # slot the human plays (for effects that only apply to him)
var avoid: float = 0.0             # target avoidance a human corner has built (0..3: the QB looks elsewhere; never negative)
var hesitate: float = 0.0          # QB hesitation a human safety has built (fewer deep completions, more picks)
var rattle: float = 0.0            # how rattled the opposing QB is (flavored channel of a human pass rusher)
var trust: float = 0.0             # QB trust in the human receiver (flavored momentum channel)
var trust_slot: String = ""
# --- personnel (offense) and package (defense). The play and call are written for the base 11 vs 4-3;
# these maps say which extra player takes which base slot this snap.
var personnel: String = "11"
var package: String = "base"
var off_map: Dictionary = {}       # base offensive slot -> slot of the player who replaces him (WR3 -> TE2)
var def_map: Dictionary = {}       # base defensive slot -> slot of the replacement (LB_R -> CB3)
var off_align: Dictionary = {}     # real slot -> Vector2 line-up spot for the extra players
var def_align: Dictionary = {}
var formation: String = "ace"       # where the offense lines up (data/playbook.json "formations")
var motion: Dictionary = {}         # pre-snap motion: {id, label, slot, from, to, tell, follow: {def, from, to}, rotate: {def, from, to}}
var shifted_from: String = ""       # the formation the offense lined up in before it shifted to `formation`
var shift_caught: bool = false      # the DC did not re-check: he is in the wrong package for the new look
var front: String = "over"          # the defense's front (data/playbook.json "fronts"): over, under, odd, bear, goal_line
var option_keep: bool = false       # a zone read where the quarterback kept it
var qb_class: String = "gun"        # quarterback depth: under | gun | pistol
var fx: Dictionary = {}             # small rating effects of the formation and the quarterback depth: run, pass_pro, route, sack
var mismatch: Dictionary = {}      # {"by": "OC"|"DC", "recv": slot, "def": slot, "text": String}
var zone_set: Dictionary = {}      # zone call: BASE defensive slot -> landmark Vector4(depth, lateral, half-depth, half-width) for this snap (rushers removed)
var tell: String = "?"             # a pre-snap tell of the offense a good reader can pick up ("run", "pass" or "" = none); "?" = not drawn yet
var dbl: Dictionary = {}           # pass protection double team: {rusher, blocker, helper, free (bool), leaked (defender real slot or "")}
var free_set: Dictionary = {}      # man call: BASE slot of a free defender (not on a man, not rushing) -> landmark where he sits (Vector4)
var double_on: String = ""         # man call: BASE slot of the receiver the DC doubles this snap ("" = nobody)
var double_by: Array = []          # ...and the BASE slots of the defenders doubling him
var zone_map: Dictionary = {}      # zone call: BASE receiver slot -> BASE slot of the zone defender who owns his route this snap
var down: int = 1
var to_go: int = 10
var ball_on: int = 25


## Total stamina cost multiplier of the human's selected choices (1.0 = normal).
func stamina_mult() -> float:
	var v: float = 1.0
	for g in choice_fx:
		v *= float(choice_fx[g].get("stamina", 1.0))
	return v


## Combined holding-flag risk multiplier of his selected choices.
func hold_mult() -> float:
	var v: float = 1.0
	for g in choice_fx:
		v *= float(choice_fx[g].get("hold", 1.0))
	return v


## Total rating points his selected choices add to his matchup.
func choice_bonus() -> float:
	var v: float = 0.0
	for g in choice_fx:
		v += float(choice_fx[g].get("bonus", 0.0))
	return v


## Is this offensive player (real slot) lined up wide of the box (a receiver, or a tight end / back split out)?
func is_detached(real_slot: String) -> bool:
	return off_align.has(real_slot) and absf((off_align[real_slot] as Vector2).y) >= 8.0


func real_o(base: String) -> String:
	return String(off_map.get(base, base))


func real_d(base: String) -> String:
	return String(def_map.get(base, base))


func base_o(real: String) -> String:
	for k in off_map:
		if String(off_map[k]) == real:
			return String(k)
	return real


func base_d(real: String) -> String:
	for k in def_map:
		if String(def_map[k]) == real:
			return String(k)
	return real


## The defender (real slot) assigned to cover this offensive slot by the call, or "".
func cover_def(real_off_slot: String) -> String:
	var cm: Dictionary = def_call.get("cover_map", {})
	var b: String = base_o(real_off_slot)
	if zone_map.has(b):
		return real_d(String(zone_map[b]))
	if not cm.has(b):
		return ""
	return real_d(String(cm[b]))


## Is the player in this base slot actually on the field this snap (not replaced by the package)?
func slot_active(is_offense: bool, slot: String) -> bool:
	return not (off_map if is_offense else def_map).has(slot)


func active_off() -> Array:
	var out: Array = []
	for s in Team.BASE_OFF:
		out.append(real_o(String(s)))
	return out


func active_def() -> Array:
	var out: Array = []
	for s in Team.BASE_DEF:
		out.append(real_d(String(s)))
	return out


func matchups_for_offense_slot(slot: String) -> Array:
	var out: Array = []
	for m in matchups:
		if m.off_slot == slot:
			out.append(m)
	return out


func matchups_for_defense_slot(slot: String) -> Array:
	var out: Array = []
	for m in matchups:
		if m.def_slot == slot:
			out.append(m)
	return out
