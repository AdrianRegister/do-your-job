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
var penalty_kind: String = ""     # "offside" | "pi" for defensive penalties
var penalty_def: String = ""      # defensive slot flagged (offside)
var tackler_slot: String = ""   # defender who ended a run (stats and animation agree on him); "" if not decided
var assist_slots: Array = []     # defenders credited with an assist on the tackle (NFL-style: with a partner nobody gets a solo)
var sack_credits: Dictionary = {}  # defensive slot -> sack share (1.0, or 0.5 each when two rushers share it)
var forced_by: String = ""       # defender credited with the forced fumble
var recovered_by: String = ""    # defender who recovered a fumble the defense took
var blame_slot: String = ""      # blocker blamed for a sack
var explosive: bool = false      # run of 10+ / pass of 20+ that came from a breakaway or big route win
var explosive_kind: String = ""  # "breakaway" | "deep" | "yac"
var air_yards: int = 0           # completions: where the ball was caught (yards past the line)
var yac_yards: int = 0           # completions: yards gained after the catch
var lines: Array = []        # narrative strings
var matchups: Array = []     # every Matchup that was rolled
