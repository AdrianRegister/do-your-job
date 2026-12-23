class_name CareerOffseason
extends RefCounted
## What happens between two seasons (the "season review" step of the calendar): everyone ages and progresses (the user with his
## own banked experience and trained stats), some retire (the user too), every team refills its roster with rookies, and the
## user's rookie contract may expire (auto free agency). The playoffs and awards are not built yet; skip_to_review() moves the
## calendar past them so a career can be simulated season after season.

## A tool may set this to look at the state between the parts of run() (called with the name of the part just done).
static var debug_hook: Callable = Callable()


static func _dbg(label: String) -> void:
	if debug_hook.is_valid():
		debug_hook.call(label)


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
	var prospect: bool = user.status == "prospect"      # a new player waiting for this draft
	if prospect and not bool(user.combine.get("ran", false)):
		Combine.run(user, {"skip": [], "extra": "none"}, st.rng())       # he did not go to the combine himself: the scouts see him as he is
	var seq: Array = [st.id_seq]
	var dy: int = st.calendar.year()
	for line in GeneralManager.review(st, dy - 1):      # a front office that keeps losing is replaced
		st.log_event("front_office", String(line))
	CoachingStaff.offseason(st, dy - 1)      # every coach a year older: growth toward his ceiling, or decline
	CoachCarousel.offseason(st, dy - 1)      # owners judge their head coaches, head coaches their staffs; the jobs are filled
	for wline in GeneralManager.declare_windows(st, dy):      # each GM says where his team is: win now, balanced or a rebuild
		st.log_event("front_office", String(wline))
	PickBook.ensure(st)
	var slots: Array = PickBook.draft_slots(st, dy)      # the draft is made by whoever owns each pick
	var noise: Dictionary = {}
	for gtid in st.gms:
		noise[gtid] = 0.8 + GeneralManager.scout_noise(st.gms[gtid]) * 0.6
	var rep: Dictionary = TalentFlow.offseason(st.players, st.rosters, dy, st.rng(), seq, [user.id] if user_protected else [], user.id, slots, noise, user.id if prospect else "", GeneralManager.modes(st))
	st.id_seq = int(seq[0])
	_dbg("TalentFlow")
	PickBook.draft_held(st, dy)
	Contracts.ensure(st)
	var fa_news: Array = FreeAgency.offseason(st)      # every contract ages a year; AI re-signings, extensions and free agency
	for fl in fa_news:
		st.log_event("contracts", String(fl))
	_dbg("FreeAgency.offseason")
	TradeEngine.offseason_window(st)
	_dbg("TradeEngine")
	FreeAgency.comply(st)                               # a team over the cap cuts down to it
	FreeAgency.second_market(st)                        # the players cut for the cap (or priced out) find a team as their price falls
	_dbg("comply+second_market")
	InjuryCare.maintain_rosters(st)
	_dbg("maintain")
	var out: Dictionary = {"retired": user.status == "retired", "before": before, "league": rep}
	st.settings["offseason_year"] = dy          # this year's offseason has run (a new player created now waits for the next draft)
	if prospect:
		var dtext: String = CareerSetup._user_draft_text(user) if user.team_id != "" else "%s is not picked and no team signs him: he is a free agent." % user.name
		out["drafted"] = dtext
		st.log_event("draft", dtext)
		user.add_history(st.calendar.season, "drafted", dtext)
	if st.calendar.season % CareerPurge.EVERY_SEASONS == 0:
		out["purged"] = CareerPurge.run(st, dy)         # every ten seasons the long-retired are forgotten
	out["inducted"] = HallOfFame.hold_vote(st, st.calendar.year()).map(func(r): return r.name)
	_dbg("hall of fame")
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
	_dbg("user free agency")
	var roster: TeamRoster = st.rosters.get(user.team_id, null)
	if roster != null:
		CoachEval.apply_depth(user, st.players, roster)
	_dbg("user depth")
	return out
