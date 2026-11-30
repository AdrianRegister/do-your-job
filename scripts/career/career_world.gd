class_name CareerWorld
extends RefCounted
## The league without the user's player in it: while a new player waits for his draft (or after a career ends) the calendar still
## runs. Every step is the league's own business: the games of the week, the playoffs, the awards and the offseason are the same code the
## user's career uses, only nothing is played for the user and nothing is asked of him.


## Is the calendar at the offseason that holds the next draft (the season review that has not run yet)?
static func at_draft(st: CareerState) -> bool:
	var cal: CareerCalendar = st.calendar
	return cal.is_phase("season_review") and int(st.settings.get("offseason_year", 0)) != cal.year()


## One step of the calendar with no user. Returns a short text of what happened.
static func step(st: CareerState) -> String:
	CareerSeason.begin(st)
	var cal: CareerCalendar = st.calendar
	var title: String = String(cal.current()["title"])
	if cal.is_phase("regular_season"):
		CareerSeason.finish_week(st, cal.week(), true)      # (finish_week advances the calendar)
	elif cal.is_phase("playoffs"):
		CareerPlayoffs.auto(st)                              # (every round; it stops at the awards step)
	elif cal.is_phase("awards"):
		CareerSeasonEnd.run(st)
		st.advance()
	elif cal.is_phase("season_review"):
		# the offseason of a world with no user to protect: everything runs, the draft included (the prospect is in it)
		CareerOffseason.run(st, false, true)
		st.advance()
	elif cal.is_phase("preseason"):
		FreeAgency.comply(st)
		st.advance()
	else:
		st.advance()
	return title


## Runs the world until the next draft is about to happen (the season review that has not run). Returns the steps taken.
static func sim_to_draft(st: CareerState, limit: int = 600) -> int:
	var n: int = 0
	while n < limit and not at_draft(st):
		step(st)
		n += 1
	return n
