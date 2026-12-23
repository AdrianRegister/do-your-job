class_name PlayResult
extends RefCounted

## run | complete | incomplete | sack | interception | fumble_lost | penalty
## punt | field_goal_good | field_goal_miss
var outcome: String = "run"
var yards: int = 0
var return_yards: int = 0
var seconds: int = 30
var touchdown: bool = false
var target_slot: String = ""
var carrier_slot: String = ""
var penalty_slot: String = ""
var penalty_kind: String = ""     # "offside" | "pi" (defensive pass interference) on the defense; "opi" on the offense ("" = holding)
var penalty_def: String = ""      # defensive slot flagged (offside, pass interference): set only for a foul on the defense
var pi_caught: bool = false       # offensive pass interference: the receiver had caught the ball (the catch is wiped out); air_yards = the throw's depth
var tackler_slot: String = ""   # defender who ended a run (stats and animation agree on him); "" if not decided
var broken: Array = []           # defenders whose tackle the carrier / receiver broke (missed tackles), in order; each one added yards
var assist_slots: Array = []     # defenders credited with an assist on the tackle (NFL-style: with a partner nobody gets a solo)
var sack_credits: Dictionary = {}  # defensive slot -> sack share (1.0, or 0.5 each when two rushers share it)
var miss_reason: String = ""     # incomplete and nobody broke it up: "hurried", "dropped", "overthrown", "underthrown" or "wide"
var int_by: String = ""         # defensive slot credited with the interception ("" = the covering defender on the target)
var crowd: float = 0.0           # how many defenders were waiting in the window on the target (a throw into traffic)
var window_slots: Array = []     # their real slots (animation / roles)
var big_hit: String = ""         # linebacker / safety slot who knocked the ball loose with a big hit over the middle (an incompletion)
var defended_by: String = ""     # defensive slot credited with the pass defensed on an incomplete pass ("" = the QB missed, nobody broke it up)
var forced_by: String = ""       # defender credited with the forced fumble
var rec_fumble: bool = false     # a completion that was fumbled after the catch (outcome "fumble_lost" if the defense recovered, else "complete"): see pass_outcome()
var fumble_hit: String = ""      # the linebacker / safety whose big hit after the catch knocked the ball out (a real slot; see rec_fumble)
var recovered_by: String = ""    # defender who recovered a fumble the defense took
var blame_slot: String = ""      # blocker blamed for a sack
var epa: float = 0.0               # scrimmage plays: expected points added (see EpModel)
var explosive: bool = false      # run of 10+ / pass of 20+ that came from a breakaway or big route win
var explosive_kind: String = ""  # "breakaway" | "deep" | "yac"
var scramble: bool = false       # a pass play the quarterback ran himself (outcome "run", carrier "QB")
var scramble_kind: String = ""   # why he ran: "pressure" | "covered" (nobody open) | "escape" (beat the unblocked blitzer)
var scramble_by: String = ""     # the defender the log names for it (the rusher who pressured him, the blitzer he beat), a real slot; "" when covered
var scramble_spy: String = ""    # the spy the log names (a real slot): he is the tackler, unless scramble_spy_beaten (he made him miss)
var scramble_spy_beaten: bool = false
var air_yards: int = 0           # completions: where the ball was caught (yards past the line)
var yac_yards: int = 0           # completions: yards gained after the catch
var special: Dictionary = {}   # punts and field goals: what SpecialTeams decided (kind, spot, return yards, blocked, ...)
var lines: Array = []        # narrative strings
var matchups: Array = []     # every Matchup that was rolled


## The pass result for receiving and coverage credit: a catch fumbled away is still a completion (the catch, the yards, the target
## and the coverage all stand, as the NFL books it); the fumble itself is booked apart. Every other play: its outcome.
## Was the flag on the defense (offside, pass interference)? Else on the offense (holding, offensive pass interference).
func penalty_on_defense() -> bool:
	return penalty_def != "" or penalty_kind == "offside" or penalty_kind == "pi"


func pass_outcome() -> String:
	return "complete" if rec_fumble else outcome


## Who put the ball on the ground on this snap ("" = no fumble): the receiver after a catch, the ball carrier on a run, the
## quarterback on a strip sack (a real offensive slot).
func fumbler_slot() -> String:
	if rec_fumble:
		return target_slot
	if not lines.has("FUMBLE!"):
		return ""
	if not sack_credits.is_empty():
		return "QB"
	return carrier_slot
