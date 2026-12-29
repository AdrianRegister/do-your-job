class_name NickelRules
extends RefCounted
## The nickel corner (finer position NB): a CB who plays the slot (CB3, CB4 in dime) and is rated like a strong safety who
## blitzes (DepthRules.WEIGHTS["NB"]). The real rosters mark him from the source depth charts (tools/build_db_pass_rush.py);
## every offseason the AI corners are relabeled by their shape (a slot-type corner becomes a nickel, a nickel who has become a
## cover corner goes back outside). The user's own player keeps the position he chose.

## pass_rush for a defensive back who has none (a save from before the stat): the anchor build_db_pass_rush.py uses plus the
## career world's offset by finer position (corners rush a little below it, nickels above, safeties at it).
const ANCHOR_W: Dictionary = {"speed": 0.35, "tackling": 0.35, "run_defense": 0.30}
const RUSH_OFFSET: Dictionary = {"CB": -2.0, "NB": 4.0, "S": 0.0}

## Relabeling: NB overall minus CB overall (the two overalls weight much the same stats, so the lean is small: -1.4..+0.5 on the
## real rosters, pass rush against speed). A corner becomes a nickel at TO_NB or more, a nickel goes back outside at TO_CB or less;
## the gap keeps players from flipping every year. Set 2026-12-28 so the source charts' labels mostly hold on the first relabel
## (3 of 193 corners become nickels, 1 of 48 nickels goes outside). Recheck when DepthRules.WEIGHTS CB or NB change.
const TO_NB: float = 0.4
const TO_CB: float = -1.2


static func anchor(stats: Dictionary) -> float:
	var t: float = 0.0
	for k in ANCHOR_W:
		t += float(stats.get(k, 50.0)) * float(ANCHOR_W[k])
	return t


## Fills in the stats a defensive back's record is missing (pass_rush, added 2026-12-28). True when it changed anything.
static func fill_missing(rec: PlayerRecord) -> bool:
	if rec.engine_group() != "DB" or rec.stats.is_empty() or rec.stats.has("pass_rush"):
		return false
	var off: float = float(RUSH_OFFSET.get(DepthRules.detail_of(rec), 0.0))
	rec.stats["pass_rush"] = CareerJson.q(clampf(anchor(rec.stats) + off, 25.0, 95.0), 2)
	return true


## How much better he is as a nickel than as an outside corner (NB overall minus CB overall).
static func slot_lean(stats: Dictionary) -> float:
	return DepthRules.overall_at(stats, "NB") - DepthRules.overall_at(stats, "CB")


## The offseason relabel of the AI corners. Returns the number of players whose finer position changed.
## `keep_ids`: the user's player (and his prospect), who keep the position they chose.
static func relabel(book: Dictionary, keep_ids: Array = []) -> int:
	var changed: int = 0
	for id in book:
		var rec: PlayerRecord = book[id]
		if keep_ids.has(rec.id) or rec.position != "CB" or rec.status == "retired":
			continue
		var lean: float = slot_lean(rec.stats)
		var d: String = DepthRules.detail_of(rec)
		if d != "NB" and lean >= TO_NB:
			rec.detail = "NB"
			changed += 1
		elif d == "NB" and lean <= TO_CB:
			rec.detail = "CB"
			changed += 1
	return changed
