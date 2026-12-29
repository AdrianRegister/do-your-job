class_name Slots
extends RefCounted
## Human-readable names for the field "slots" shared by every team.
## Offense and defense slots are named by alignment relative to the OFFENSE's left/right.

const LABELS := {
	"QB": "Quarterback", "RB": "Running Back", "TE": "Tight End",
	"WR1": "Wide Receiver (left)", "WR2": "Wide Receiver (right)", "WR3": "Slot Receiver",
	"LT": "Left Tackle", "LG": "Left Guard", "C": "Center", "RG": "Right Guard", "RT": "Right Tackle",
	"DE_L": "Left Defensive End", "DT_L": "Left Defensive Tackle",
	"DT_R": "Right Defensive Tackle", "DE_R": "Right Defensive End",
	"LB_L": "Left Linebacker", "LB_M": "Middle Linebacker", "LB_R": "Right Linebacker",
	"CB_L": "Left Cornerback", "CB_R": "Right Cornerback", "CB3": "Nickel Corner", "CB4": "Dime Corner",
	"S_F": "Free Safety", "S_S": "Strong Safety", "K": "Kicker", "P": "Punter", "LS": "Long Snapper",
}


static func label(slot: String) -> String:
	return String(LABELS.get(slot, slot))
