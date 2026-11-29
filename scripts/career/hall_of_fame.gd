class_name HallOfFame
extends RefCounted
## The Hall of Fame (data/career/awards.json "hall_of_fame"). A retired player's score comes from his accolades (OPOY and DPOY
## most, then All-Pro, Pro Bowl, rookie awards, championships), his length of career and how high his rating peaked. Five seasons
## after he retires he is on the ballot: a panel of voters backs the players whose story clears their bar, and a player with 80% of the
## votes is inducted (at most five a year; the others stay on the ballot for up to ten years). For the user's own player the score and
## the projected verdict are shown at once.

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
	var share: float = share_for(score)
	var verdict: String = "Hall of Famer" if share >= float(c["elect_share"]) else ("on the bubble" if share >= 0.4 else "not a Hall of Famer")
	return {"score": CareerJson.q(score, 1), "parts": parts, "seasons": seasons, "peak": roundi(peak), "extra_seasons": extra_seasons, "peak_bonus": CareerJson.q(peak_bonus, 1), "verdict": verdict, "share": CareerJson.q(share, 3)}


## The share of the voters a player would get on his first ballot (the voters' own taste alone; the story and the crowd move it a little).
static func share_for(score: float) -> float:
	var c: Dictionary = cfg()
	var z: float = (score - float(c["support_line"])) / float(c["voter_sd"])
	return 1.0 / (1.0 + exp(-1.702 * z))


static func inducted_ids(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	for e in (st.hall["inducted"] as Array):
		out[String(e["id"])] = int(e["year"])
	return out


static func ballot_book(st: CareerState) -> Dictionary:
	if not st.hall.has("ballot"):
		st.hall["ballot"] = {}
	return st.hall["ballot"]


## This season's vote. Everyone eligible who is not yet in or off the ballot is a candidate; returns the inducted records.
## The result of the vote is kept in st.hall["votes"] (the last 30 years) for the Hall of Fame screen.
static func hold_vote(st: CareerState, year: int) -> Array:
	var c: Dictionary = cfg()
	var book: Dictionary = ballot_book(st)
	var in_ids: Dictionary = inducted_ids(st)
	var cands: Array = []
	var ids: Array = st.players.keys()
	ids.sort()
	for id in ids:
		var rec: PlayerRecord = st.players[id]
		if rec.status != "retired" or rec.retired_season <= 0 or id == st.user_player_id or in_ids.has(id):
			continue
		if year - rec.retired_season < int(c["ballot_after_seasons"]):
			continue
		var entry: Dictionary = book.get(id, {})
		if bool(entry.get("dropped", false)):
			continue
		var ev: Dictionary = evaluate(rec)
		if not book.has(id) and float(ev["score"]) < float(c["ballot_min_score"]):
			continue
		cands.append({"id": id, "rec": rec, "score": float(ev["score"]), "years": int(entry.get("years", 0))})
	if cands.is_empty():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("hof|%d|%d" % [st.seed_value, year])
	var story: Array = []
	for i in cands.size():
		story.append(rng.randfn(0.0, float(c["narrative_sd"])))
	var votes: Array = []
	votes.resize(cands.size())
	votes.fill(0)
	for v in int(c["voters"]):
		var picks: Array = []
		for i2 in cands.size():
			var cd: Dictionary = cands[i2]
			var seen: float = float(cd["score"]) + float(c["years_bonus"]) * float(cd["years"]) + float(story[i2]) + rng.randfn(0.0, float(c["voter_sd"]))
			if seen >= float(c["support_line"]):
				picks.append([seen, i2])
		picks.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
		for k in mini(picks.size(), int(c["votes_per_voter"])):
			votes[int(picks[k][1])] += 1
	var order: Array = range(cands.size())
	order.sort_custom(func(a, b):
		if votes[a] != votes[b]:
			return votes[a] > votes[b]
		return float(cands[a]["score"]) > float(cands[b]["score"]))
	var inducted: Array = []
	var rows: Array = []
	var class_names: Array = []
	for oi in order:
		var cd2: Dictionary = cands[oi]
		var rec2: PlayerRecord = cd2["rec"]
		var share: float = float(votes[oi]) / float(c["voters"])
		var elected: bool = share >= float(c["elect_share"]) and inducted.size() < int(c["max_class"])
		var yrs: int = int(cd2["years"]) + 1
		var entry2: Dictionary = book.get(rec2.id, {"first": year})
		entry2["years"] = yrs
		entry2["share"] = CareerJson.q(share, 3)
		entry2["last_vote"] = year
		var fell: bool = false
		if elected:
			entry2["elected"] = year
			rec2.add_accolade(year, "Hall of Fame", "", "")
			(st.hall["inducted"] as Array).append({"id": String(rec2.id), "name": rec2.name, "year": year, "score": CareerJson.q(float(cd2["score"]), 1), "position": rec2.position,
					"share": CareerJson.q(share, 3), "years": yrs})
			inducted.append(rec2)
			class_names.append("%s (%s)" % [rec2.name, rec2.position])
		elif yrs >= int(c["max_years"]):
			entry2["dropped"] = true
			fell = true
		book[rec2.id] = entry2
		rows.append({"id": String(rec2.id), "name": rec2.name, "position": rec2.position, "score": CareerJson.q(float(cd2["score"]), 1), "years": yrs,
				"share": CareerJson.q(share, 3), "elected": elected, "fell_off": fell})
	if not st.hall.has("votes"):
		st.hall["votes"] = []
	var hist: Array = st.hall["votes"]
	hist.append({"year": year, "rows": rows.slice(0, 20), "candidates": cands.size(), "class": class_names})
	while hist.size() > 30:
		hist.pop_front()
	if inducted.is_empty():
		st.log_event("hall_of_fame", "Hall of Fame vote %d: nobody reached %d%% of the votes." % [year, roundi(100.0 * float(c["elect_share"]))])
	else:
		st.log_event("hall_of_fame", "Hall of Fame class of %d: %s." % [year, ", ".join(class_names)])
	return inducted


# ------------------------------------------------------------------------------------------------- lists for the screen

## A one-line summary of what he won ("MVP x1, 1st-team All-Pro x3, ...").
static func accolade_text(rec: PlayerRecord) -> String:
	var counts: Dictionary = {}
	for a in rec.accolades:
		var k: String = String(a["award"])
		if k == "Hall of Fame":
			continue
		counts[k] = int(counts.get(k, 0)) + 1
	var order: Array = ["MVP", "OPOY", "DPOY", "All-Pro (1st team)", "All-Pro (2nd team)", "Pro Bowl", "Super Bowl champion", "OROY", "DROY"]
	var parts: Array = []
	for k2 in order:
		if counts.has(k2):
			parts.append("%s x%d" % [String(k2).replace("All-Pro (1st team)", "1st-team All-Pro").replace("All-Pro (2nd team)", "2nd-team All-Pro").replace("Super Bowl champion", "Super Bowl"), int(counts[k2])])
	return ", ".join(parts) if not parts.is_empty() else "-"


static func _row(rec: PlayerRecord) -> Dictionary:
	var ev: Dictionary = evaluate(rec)
	return {"id": rec.id, "name": rec.name, "position": rec.position, "score": float(ev["score"]), "seasons": int(ev["seasons"]), "peak": int(ev["peak"]),
			"retired": rec.retired_season, "accolades": accolade_text(rec)}


## The Hall of Famers, newest class first.
static func inducted_rows(st: CareerState) -> Array:
	var out: Array = []
	for e in (st.hall["inducted"] as Array):
		var rec: PlayerRecord = st.players.get(String(e["id"]))
		if rec == null:
			continue
		var r: Dictionary = _row(rec)
		r["year"] = int(e["year"])
		r["share"] = float(e.get("share", 0.0))
		r["years"] = int(e.get("years", 1))
		r["score"] = float(e["score"])
		out.append(r)
	out.sort_custom(func(a, b): return int(a["year"]) > int(b["year"]) if int(a["year"]) != int(b["year"]) else float(a["score"]) > float(b["score"]))
	return out


## Everyone still on the ballot (voted on at least once, not in, not off), by their last vote.
static func ballot_rows(st: CareerState) -> Array:
	var out: Array = []
	var book: Dictionary = ballot_book(st)
	for id in book:
		var e: Dictionary = book[id]
		if e.has("elected") or bool(e.get("dropped", false)):
			continue
		var rec: PlayerRecord = st.players.get(String(id))
		if rec == null:
			continue
		var r: Dictionary = _row(rec)
		r["years"] = int(e.get("years", 0))
		r["share"] = float(e.get("share", 0.0))
		r["first"] = int(e.get("first", 0))
		out.append(r)
	out.sort_custom(func(a, b): return float(a["share"]) > float(b["share"]))
	return out


## Retired players who are not on the ballot yet but will be: the year they become eligible and the first-ballot share their score projects.
static func waiting_rows(st: CareerState, year: int) -> Array:
	var c: Dictionary = cfg()
	var out: Array = []
	var in_ids: Dictionary = inducted_ids(st)
	var book: Dictionary = ballot_book(st)
	for id in st.players:
		var rec: PlayerRecord = st.players[id]
		if rec.status != "retired" or rec.retired_season <= 0 or id == st.user_player_id or in_ids.has(id) or book.has(id):
			continue
		var r: Dictionary = _row(rec)
		if float(r["score"]) < float(c["ballot_min_score"]):
			continue
		r["eligible"] = rec.retired_season + int(c["ballot_after_seasons"])
		r["share"] = share_for(float(r["score"]))
		out.append(r)
	out.sort_custom(func(a, b): return int(a["eligible"]) < int(b["eligible"]) if int(a["eligible"]) != int(b["eligible"]) else float(a["score"]) > float(b["score"]))
	return out
