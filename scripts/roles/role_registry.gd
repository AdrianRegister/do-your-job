class_name RoleRegistry
extends RefCounted
## Every position in the game. A position is PLAYABLE once a PlayerRole subclass exists for it and it
## is listed in create(); planned positions show up in the menu as "coming soon" with their slots.
## See docs/position_plan.md for the order they are being built in.

const ORDER: Array = ["OL", "TE", "WR", "RB", "DL", "LB", "CB", "NB", "S", "K", "P", "LS"]

## Positions with a role implementation.
const AVAILABLE: Array = ["OL", "TE", "WR", "RB", "DL", "LB", "CB", "NB", "S", "K", "P", "LS"]


static func all_positions() -> Dictionary:
	return {
		"OL": {"label": "Offensive Lineman", "side": "offense", "slots": OffensiveLinemanRole.SLOTS},
		"TE": {"label": "Tight End", "side": "offense", "slots": TightEndRole.SLOTS},
		"WR": {"label": "Wide Receiver", "side": "offense", "slots": WideReceiverRole.SLOTS},
		"RB": {"label": "Running Back", "side": "offense", "slots": RunningBackRole.SLOTS},
		"DL": {"label": "Defensive Lineman", "side": "defense", "slots": DefensiveLinemanRole.SLOTS},
		"LB": {"label": "Linebacker", "side": "defense", "slots": LinebackerRole.SLOTS},
		"CB": {"label": "Cornerback", "side": "defense", "slots": CornerbackRole.SLOTS},
		"NB": {"label": "Nickel Corner", "side": "defense", "slots": NickelRole.SLOTS},
		"S": {"label": "Safety", "side": "defense", "slots": SafetyRole.SLOTS},
		"K": {"label": "Kicker", "side": "offense", "slots": KickerRole.SLOTS},
		"P": {"label": "Punter", "side": "offense", "slots": PunterRole.SLOTS},
		"LS": {"label": "Long Snapper", "side": "offense", "slots": LongSnapperRole.SLOTS},
	}


static func is_available(group: String) -> bool:
	return AVAILABLE.has(group)


## Playable positions only (what the game can start with).
static func groups() -> Dictionary:
	var out: Dictionary = {}
	var all: Dictionary = all_positions()
	for g in ORDER:
		if is_available(g):
			out[g] = all[g]
	return out


## The role group of a field slot for a career player: the slot decides (a corner playing the nickel spot is graded as a nickel, a
## nickel starting outside as a corner); a slot of no role (or none yet) falls back to his position.
static func group_for(position: String, slot: String) -> String:
	if slot == "CB3" or slot == "CB4":
		return "NB"
	if (slot == "CB_L" or slot == "CB_R") and position == "CB":
		return "CB"
	return position


static func create(group: String, team: Team, slot: String) -> PlayerRole:
	match group:
		"OL":
			return OffensiveLinemanRole.new(team, slot)
		"TE":
			return TightEndRole.new(team, slot)
		"WR":
			return WideReceiverRole.new(team, slot)
		"RB":
			return RunningBackRole.new(team, slot)
		"DL":
			return DefensiveLinemanRole.new(team, slot)
		"LB":
			return LinebackerRole.new(team, slot)
		"CB":
			return CornerbackRole.new(team, slot)
		"NB":
			return NickelRole.new(team, slot)
		"S":
			return SafetyRole.new(team, slot)
		"K":
			return KickerRole.new(team, "K")
		"P":
			return PunterRole.new(team, "P")
		"LS":
			return LongSnapperRole.new(team, "LS")
	push_error("Unknown or unavailable role group: %s" % group)
	return null
