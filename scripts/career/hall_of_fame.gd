class_name HallOfFame
extends RefCounted
## The Hall of Fame (data/career/awards.json "hall_of_fame"). A retired player's score comes from his accolades (OPOY and DPOY
## most, then All-Pro, Pro Bowl, rookie awards, championships), his length of career and how high his rating peaked. Five seasons
## after he retires he is on the ballot and is inducted if the score clears the line. For the user's own player the score and the
## verdict are shown at once (a projection, since the real vote comes five seasons later).

static func cfg() -> Dictionary:
	return CareerAwards.data()["hall_of_fame"]


static func award_key(a: String) -> String:
	match a:
		"All-Pro (1st team)":
			return "AllPro1"
		"All-Pro (2nd team)":
			return "AllPro2"
		"Super Bowl champion":
			return "Champion"
	return a


## {score, parts{}, seasons, peak, verdict}
static func evaluate(rec: PlayerRecord) -> Dictionary:
	var c: Dictionary = cfg()
	var pts: Dictionary = c["points"]
	var parts: Dictionary = {}
	var score: float = 0.0
	for a in rec.accolades:
		var k: String = award_key(String(a["award"]))
		if pts.has(k):
			parts[k] = int(parts.get(k, 0)) + 1
			score += float(pts[k])
	var seasons: int = 0
	var peak: float = 0.0
	for y in rec.career_stats:
		var row: Dictionary = rec.career_stats[y]
		if int(row.get("games", 0)) > 0:
			seasons += 1
		peak = maxf(peak, float(row.get("ovr", 0)))
	var extra_seasons: int = maxi(0, seasons - int(c["season_bonus_after"]))
	score += float(c["per_extra_season"]) * float(extra_seasons)
	var peak_bonus: float = maxf(0.0, peak - float(c["peak_overall_bonus_above"])) * float(c["per_peak_point"])
	score += peak_bonus
	var verdict: String = "Hall of Famer" if score >= float(c["induct_at"]) else ("on the bubble" if score >= 0.7 * float(c["induct_at"]) else "not a Hall of Famer")
	return {"score": CareerJson.q(score, 1), "parts": parts, "seasons": seasons, "peak": roundi(peak), "extra_seasons": extra_seasons, "peak_bonus": CareerJson.q(peak_bonus, 1), "verdict": verdict}


## Players whose ballot year is this season: inducts those who clear the line. Returns the inducted records.
static func hold_vote(st: CareerState, year: int) -> Array:
	var c: Dictionary = cfg()
	var inducted: Array = []
	for id in st.players:
		var rec: PlayerRecord = st.players[id]
		if rec.status != "retired" or rec.retired_season <= 0 or id == st.user_player_id:
			continue
		if year - rec.retired_season != int(c["ballot_after_seasons"]):
			continue
		var ev: Dictionary = evaluate(rec)
		if float(ev["score"]) >= float(c["induct_at"]):
			rec.add_accolade(year, "Hall of Fame", "", "")
			(st.hall["inducted"] as Array).append({"id": String(id), "name": rec.name, "year": year, "score": ev["score"], "position": rec.position})
			inducted.append(rec)
			st.log_event("hall_of_fame", "%s (%s) is inducted into the Hall of Fame." % [rec.name, rec.position])
	return inducted
