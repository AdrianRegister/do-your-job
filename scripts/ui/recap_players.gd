class_name RecapPlayers
extends RefCounted
## Position labels for the recap's player stats table (see RecapTable). Data comes from GameLedger.preview().

## Display position of a field slot (a safety is FS / SS, a backer MLB / OLB, the guards and tackles by side).
static func pos_label(slot: String, pos: String) -> String:
	match slot:
		"S_F":
			return "FS"
		"S_S":
			return "SS"
		"LB_M":
			return "MLB"
		"LB_L", "LB_R":
			return "OLB"
		"CB_L", "CB_R":
			return "CB"
		"DE_L", "DE_R":
			return "DE"
		"DT_L", "DT_R":
			return "DT"
		"WR1", "WR2", "WR3":
			return "WR"
	if slot == "":
		return pos
	var base: String = slot.rstrip("0123456789")      # CB3, TE2, WR3 ... are extra bodies at that position
	return base if base != "" else pos


const ORDER: Array = ["QB", "RB", "FB", "WR", "TE", "LT", "LG", "C", "RG", "RT", "DE", "DT", "OLB", "MLB", "CB", "FS", "SS"]


static func order_of(label: String) -> int:
	var i: int = ORDER.find(label)
	return i if i >= 0 else 99
