class_name CareerSetup
extends RefCounted
## The steps that turn a fresh career (just a created player) into a league: load the real rosters, prepare the draft class,
## run the combine for the user, run the draft, and (later, after the rookie contract) auto free agency.

const CLASS_PER_TEAM: int = 15


## Loads the league's rosters into the career (all players into state.players, a TeamRoster per team) and gives the real
## players their hidden potential. Skips teams that have no roster data. Returns the team ids that loaded.
static func start_league(st: CareerState) -> Array:
	var loaded: Array = []
	for tid in st.league.team_ids():
		var info: Dictionary = st.league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), st.players, String(info["city"]), String(info["nickname"]))
		if r == null:
			continue
		st.rosters[String(tid)] = r
		loaded.append(String(tid))
	TalentFlow.prepare_book(st.players, st.rng())
	for tid2 in loaded:
		(st.rosters[tid2] as TeamRoster).auto_depth(st.players)
	Contracts.ensure(st)      # every player's contract and the league's salary level
	PickBook.ensure(st)
	GeneralManager.ensure(st)
	GeneralManager.declare_windows(st, st.calendar.year())
	CoachingStaff.ensure(st)      # the coaches as people
	CoachContracts.ensure(st)     # their deals (paid by the owners, outside the cap)
	return loaded


## Generates the draft class (every prospect runs the combine), adds the user's player to it, sets the order and stores the
## draft in the state. Returns the DraftEngine.
static func prepare_draft(st: CareerState) -> DraftEngine:
	var year: int = st.calendar.year()
	var yr: int = year
	var ids: Array = DraftEngine.generate_class(st.players, year, CLASS_PER_TEAM * st.league.team_count(), st.rng(), func() -> String: return st.new_player_id(yr))
	var eng := DraftEngine.new(st.players, st.rosters, year)
	eng.modes = GeneralManager.modes(st)
	eng.class_ids = ids
	var user: PlayerRecord = st.user_player()
	if user != null:
		DraftEngine.prepare_user(user, st.rng())
		eng.class_ids.append(user.id)
		eng.user_id = user.id
		user.draft = {"season": year, "round": 0, "pick": 0, "team": "", "undrafted": false}
	eng.order = DraftEngine.order_by_strength(st.players, st.rosters, st.rng())
	# the user's stock before he runs the combine (an average grade), so the news can say how he moved
	if user != null:
		user.combine["stock_before"] = Combine.stock(user)
		user.combine["stock"] = user.combine["stock_before"]
	st.draft = eng.to_dict()
	return eng


static func engine(st: CareerState) -> DraftEngine:
	var eng: DraftEngine = DraftEngine.from_dict(st.draft, st.players, st.rosters)
	eng.modes = GeneralManager.modes(st)
	return eng


## Runs the user's combine with his choices and refreshes his draft stock.
static func run_user_combine(st: CareerState, choices: Dictionary) -> Dictionary:
	var user: PlayerRecord = st.user_player()
	var before: float = float(user.combine.get("stock_before", Combine.stock(user)))
	var res: Dictionary = Combine.run(user, choices, st.rng())
	user.combine["stock_before"] = before
	user.combine["stock"] = Combine.stock(user)
	return res


## Risers and fallers: the prospects whose combine moved their stock most (stock after vs a grade-50 stock before).
static func combine_news(st: CareerState, count: int = 3) -> Dictionary:
	var rows: Array = []
	for id in (st.draft.get("class", []) as Array):
		var rec: PlayerRecord = st.players[id]
		var grade: float = float(rec.combine.get("grade", 50.0))
		var move: float = Combine.data()["stock"]["combine"] * (grade - 50.0)
		rows.append([float(move), id])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var risers: Array = rows.slice(0, count)
	rows.reverse()
	var fallers: Array = rows.slice(0, count)
	return {"risers": risers, "fallers": fallers}


## Runs the whole draft for the stored engine and saves the result back into the state. Returns the engine.
static func run_draft(st: CareerState) -> DraftEngine:
	var eng: DraftEngine = engine(st)
	eng.run(st.rng())
	st.draft = eng.to_dict()
	var user: PlayerRecord = st.user_player()
	if user != null:
		st.log_event("draft", _user_draft_text(user))
		user.add_history(st.calendar.season, "drafted", _user_draft_text(user))
	return eng


static func _user_draft_text(user: PlayerRecord) -> String:
	var d: Dictionary = user.draft
	if bool(d.get("undrafted", false)):
		return "%s goes undrafted and signs with %s." % [user.name, String(d.get("team", ""))]
	return "%s is picked #%d overall (round %d) by %s." % [user.name, int(d["pick"]), int(d["round"]), String(d["team"])]
