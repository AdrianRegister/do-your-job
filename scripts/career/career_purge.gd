class_name CareerPurge
extends RefCounted
## Keeps a long career light. Every ten seasons the players who retired more than five seasons ago and have no future in the Hall of
## Fame are wiped from memory (the league history keeps their names: CareerState.fallen). Never wiped: the Hall of Famers, anybody who is
## still on (or waiting for) the ballot, and every player the user ever made. Nobody who is still in the league goes.

const EVERY_SEASONS: int = 10
const AFTER_SEASONS: int = 5


## Is this retired player gone for good (no ballot, no Hall of Fame, not the user's, retired long enough)?
static func wipeable(st: CareerState, rec: PlayerRecord, year: int, inducted: Dictionary, user_ids: Array) -> bool:
	if rec.status != "retired" or rec.retired_season <= 0 or year - rec.retired_season <= AFTER_SEASONS:
		return false
	if inducted.has(rec.id) or user_ids.has(rec.id):
		return false
	var book: Dictionary = HallOfFame.ballot_book(st)
	var entry: Dictionary = book.get(rec.id, {})
	if book.has(rec.id) and not bool(entry.get("dropped", false)) and not entry.has("elected"):
		return false          # still on the ballot: the voters may yet elect him
	if not book.has(rec.id) and float(HallOfFame.evaluate(rec)["score"]) >= float(HallOfFame.cfg()["ballot_min_score"]) and year - rec.retired_season < int(HallOfFame.cfg()["ballot_after_seasons"]) + int(HallOfFame.cfg()["max_years"]):
		return false          # good enough for the ballot and not yet through it
	return true


## Wipes them. Returns how many players were wiped.
static func run(st: CareerState, year: int) -> int:
	var inducted: Dictionary = HallOfFame.inducted_ids(st)
	var user_ids: Array = st.all_user_ids()
	var gone: Array = []
	for id in st.players:
		var rec: PlayerRecord = st.players[id]
		if wipeable(st, rec, year, inducted, user_ids):
			gone.append(id)
	var book: Dictionary = HallOfFame.ballot_book(st)
	for id2 in gone:
		var rec2: PlayerRecord = st.players[id2]
		st.fallen[String(id2)] = {"name": rec2.name, "position": rec2.position}
		st.players.erase(id2)
		book.erase(id2)
	if not gone.is_empty():
		st.log_event("league", "The league archives are cleaned out: %d long-retired players are forgotten." % gone.size())
	CoachCarousel.purge(st, year)      # (and the coaches retired long ago)
	return gone.size()
