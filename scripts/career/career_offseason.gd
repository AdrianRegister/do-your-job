class_name CareerOffseason
extends RefCounted
## What happens between two seasons (the "season review" step of the calendar): everyone ages and progresses (the user with his
## own banked experience and trained stats), some retire (the user too), every team refills its roster with rookies, and the
## user's rookie contract may expire (auto free agency). The playoffs and awards are not built yet; skip_to_review() moves the
## calendar past them so a career can be simulated season after season.

## Moves the calendar from the end of the regular season to the season review of the next season. Returns the steps skipped.
static func skip_to_review(st: CareerState) -> int:
	var n: int = 0
	while st.calendar.is_phase("playoffs") or st.calendar.is_phase("awards"):
		st.advance()
		n += 1
	return n


## Runs the offseason for the whole league. Returns {retired (the user), age, before, after, change, left (AutoFreeAgency result), news}.
static func run(st: CareerState, user_protected: bool = false, auto_fa: bool = true) -> Dictionary:
	var user: PlayerRecord = st.user_player()
	var before: float = CareerProgression.overall(user)
	var seq: Array = [st.id_seq]
	var dy: int = st.calendar.year()
	for line in GeneralManager.review(st, dy - 1):      # a front office that keeps losing is replaced
		st.log_event("front_office", String(line))
	PickBook.ensure(st)
	var slots: Array = PickBook.draft_slots(st, dy)      # the draft is made by whoever owns each pick
	var noise: Dictionary = {}
	for gtid in st.gms:
		noise[gtid] = 0.8 + GeneralManager.scout_noise(st.gms[gtid]) * 0.6
	var rep: Dictionary = TalentFlow.offseason(st.players, st.rosters, dy, st.rng(), seq, [user.id] if user_protected else [], user.id, slots, noise)
	st.id_seq = int(seq[0])
	PickBook.draft_held(st, dy)
	Contracts.ensure(st)
	var fa_news: Array = FreeAgency.offseason(st)      # every contract ages a year; AI re-signings, extensions and free agency
	for fl in fa_news:
		st.log_event("contracts", String(fl))
	TradeEngine.offseason_window(st)
	FreeAgency.comply(st)                               # a team over the cap cuts down to it
	FreeAgency.second_market(st)                        # the players cut for the cap (or priced out) find a team as their price falls
	InjuryCare.maintain_rosters(st)
	var out: Dictionary = {"retired": user.status == "retired", "before": before, "league": rep}
	out["inducted"] = HallOfFame.hold_vote(st, st.calendar.year()).map(func(r): return r.name)
	if user.status == "retired":
		st.log_event("career", "%s retires at %d." % [user.name, user.age])
		out["hof"] = HallOfFame.evaluate(user)
		return out
	var released: bool = user.team_id == "" or user.status == "free_agent"
	out["after"] = CareerProgression.overall(user)
	out["age"] = user.age
	Practice.prep_of(user)["focus"] = {}
	Practice.prep_of(user)["tier_weeks"] = 0
	if released or int(user.contract.get("years", 0)) <= 0:
		# his deal is over (or he was cut): the teams that want him make their offers; he picks one (headless runs take the best)
		FreeAgency.user_offers(st)
		out["released"] = released
		if auto_fa:
			var ftext: String = FreeAgency.user_accept(st, FreeAgency.user_best_index(st))
			out["free_agency"] = {"text": ftext}
			st.log_event("free_agency", ftext)
		else:
			out["fa_pending"] = true
	else:
		var ext: Dictionary = FreeAgency.extension_offer(st)      # a rookie after season 3: his team may offer an extension
		if not ext.is_empty():
			out["extension"] = ext
			if auto_fa:
				var etext: String = FreeAgency.user_extension(st, true)
				out["extension_text"] = etext
	# the new season's depth chart and tier are decided at the next cut-down day; until then he keeps his place
	var roster: TeamRoster = st.rosters.get(user.team_id, null)
	if roster != null:
		CoachEval.apply_depth(user, st.players, roster)
	return out
