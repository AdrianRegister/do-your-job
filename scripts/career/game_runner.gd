class_name GameRunner
extends RefCounted
## Plays one league game between two AI teams with the real engine, no human: builds both engine teams from the depth
## charts, runs every play, and returns the result with the ledger lines of everyone who played. Pure function of the rosters
## and the seed, so a season can be replayed exactly and run on a background thread.

const MAX_PLAYS: int = 900


## Plays several independent games at once on at most `max_threads` worker threads (never more than the machine can spare) and
## returns their results in the order of the jobs, so the outcome is the same as playing them one after another. A job is
## {book, home, away, pb, seed, playoff?}. The games must not share a team (each team plays once a week): they only read the
## shared data, which is loaded before the threads start.
static func play_many(jobs: Array, max_threads: int = 4) -> Array:
	var n: int = jobs.size()
	var out: Array = []
	out.resize(n)
	var workers: int = mini(mini(max_threads, maxi(1, OS.get_processor_count() - 1)), n)
	if workers <= 1:
		for i in n:
			out[i] = _play_job(jobs[i])
		return out
	warm_up()
	var state: Dictionary = {"next": 0}
	var lock := Mutex.new()
	var work: Callable = func() -> void:
		while true:
			lock.lock()
			var i: int = int(state["next"])
			state["next"] = i + 1
			lock.unlock()
			if i >= n:
				return
			out[i] = _play_job(jobs[i])      # (each worker writes only its own slot)
	var threads: Array = []
	for w in workers:
		var t := Thread.new()
		t.start(work)
		threads.append(t)
	for t in threads:
		(t as Thread).wait_to_finish()
	return out


static func _play_job(j: Dictionary) -> Dictionary:
	return play(j["book"], j["home"], j["away"], j["pb"], int(j["seed"]), bool(j.get("playoff", false)))


## Loads every lazily built table a game reads, so the worker threads only ever read them.
static func warm_up() -> void:
	ChoiceBook.shared()
	Baselines.shared()
	Stadiums.cfg()
	Weather.cfg()
	InjuryModel.data()
	SpecialTeams.average_fg(40)
	EpModel.model()
	DvoaModel.model()


## Returns {home, away, home_score, away_score, ot, plays, winner ("" = tie), lines (uid -> counters), team_stats}.
static func play(book: Dictionary, home: TeamRoster, away: TeamRoster, pb: Playbook, game_seed: int, playoff: bool = false,
		quarter_seconds: int = 810, track: bool = true, injuries: bool = true, site: String = "") -> Dictionary:
	var ht: Team = home.build_engine_team(book)
	var at: Team = away.build_engine_team(book)
	var gs := GameState.new()
	var ledger := GameLedger.new()
	if track:
		gs.observer = Callable(ledger, "observe")
	gs.start(ht, at, pb, {"seed": game_seed, "overtime": true if playoff else "regular", "quarter_seconds": quarter_seconds, "injuries": injuries})
	gs.set_stadium(home.team_id if site == "" else ("" if site == "none" else site))        # (site "none": a neutral, calm field)
	var guard: int = 0
	while not gs.game_over and guard < MAX_PLAYS:
		guard += 1
		var ctx: PlayContext = gs.prepare_play()
		var res: PlayResult = gs.execute(ctx)
		gs.apply_result(ctx, res)
	if track:
		ledger.absorb_box(gs)
	var hs: int = int(gs.score[ht.id])
	var a_s: int = int(gs.score[at.id])
	return {
		"home": home.team_id, "away": away.team_id, "home_score": hs, "away_score": a_s, "ot": gs.ended_in_ot,
		"plays": ledger.plays, "winner": home.team_id if hs > a_s else (away.team_id if a_s > hs else ""),
		"lines": ledger.lines, "injuries": gs.injury_events,
		"team_stats": {home.team_id: (gs.tracker.teams[ht.id] as Dictionary).duplicate(), away.team_id: (gs.tracker.teams[at.id] as Dictionary).duplicate()},
	}
