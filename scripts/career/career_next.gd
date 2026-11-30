class_name CareerNext
extends RefCounted
## A new player after a career ended. The world (every team, the free agents, the Hall of Fame vote, the awards) goes on; the new player
## is a draft prospect of the NEXT draft (the league draft at the start of the next season), where he is picked like any other prospect
## (his combine and his scouted potential decide where). Until then the world is simulated without him (CareerWorld).


## The draft the next player joins: this offseason's when it has not happened yet, else next year's.
static func draft_year(st: CareerState) -> int:
	var year: int = st.calendar.year()
	if st.calendar.is_phase("season_review") and int(st.settings.get("offseason_year", 0)) != year:
		return year
	return year + 1


## Creates the new player from a creation request (see PlayerFactory.create_user_player) and makes him the user's player. The old one
## stays in the world as a retired player. Returns {ok, error, record}.
static func add_player(st: CareerState, req: Dictionary) -> Dictionary:
	var made: Dictionary = PlayerFactory.create_user_player(st.new_player_id(st.calendar.year()), req, st.rng())
	if not bool(made["ok"]):
		return made
	var rec: PlayerRecord = made["record"]
	var dy: int = draft_year(st)
	DraftEngine.prepare_user(rec, st.rng())
	rec.combine["stock_before"] = Combine.stock(rec)
	rec.combine["stock"] = rec.combine["stock_before"]
	rec.draft = {"season": dy, "round": 0, "pick": 0, "team": "", "undrafted": false}
	rec.status = "prospect"
	st.add_player(rec)
	var old: String = st.user_player_id
	if old != "" and not st.user_history.has(old):
		st.user_history.append(old)
	st.user_player_id = rec.id
	for k in ["fa_offers", "user_cut", "trade_notice"]:
		st.settings.erase(k)
	st.log_event("career", "%s, a new player, enters the %d draft with %s potential." % [rec.name, dy, String(rec.potential["letter"])])
	return made


## Is the user a prospect waiting for his draft?
static func is_prospect(st: CareerState) -> bool:
	var u: PlayerRecord = st.user_player()
	return u != null and u.status == "prospect"
