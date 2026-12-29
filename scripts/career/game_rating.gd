class_name GameRating
extends RefCounted
## FALLBACK game rating, used only for players without a role (quarterbacks). Everyone else is graded by his position's PlayerRole in
## GameLedger (the same grade the human gets). A game rating (0-99, an average player about 65) from what the ledger counted in ONE game: how he did in his reps
## against what an average player of his position does, plus his box score. It is the league-wide counterpart of the grade the user's
## own role gets (the user's games use his real grade instead). Season average = rating_t / 10 / rating_n (rating_t = the ratings in tenths, so whole numbers add up exactly) in the ledger.
## Tune the constants with tools/rating_check.gd (mean about 65 and a spread of about 9 at every position).

const MIN_SNAPS: float = 8.0


static func _v(d: Dictionary, k: String) -> float:
	return float(d.get(k, 0.0))


static func _pct(d: Dictionary, w: String, n: String) -> float:
	var reps: float = _v(d, n)
	return -1.0 if reps <= 0.0 else _v(d, w) / reps * 100.0


## `pos` is the engine stat group (QB, RB, WR, TE, OL, DL, LB, DB); `d` one game's counters. -1.0 = not enough play to rate.
static func rate(pos: String, d: Dictionary) -> float:
	if _v(d, "snaps") < MIN_SNAPS:
		return -1.0
	var r: float = 65.0
	match pos:
		"QB":
			var att: float = _v(d, "pass_att")
			if att < 5.0:
				return -1.0
			var a: float = clampf((_v(d, "pass_cmp") / att - 0.3) * 5.0, 0.0, 2.375)
			var b: float = clampf((_v(d, "pass_yds") / att - 3.0) * 0.25, 0.0, 2.375)
			var c: float = clampf(_v(d, "pass_td") / att * 20.0, 0.0, 2.375)
			var e: float = clampf(2.375 - _v(d, "ints") / att * 25.0, 0.0, 2.375)
			var pr: float = (a + b + c + e) / 6.0 * 100.0
			r = 65.0 + (pr - 100.0) * 0.5 - 1.5 * _v(d, "sacked") - 4.0 * _v(d, "fum_lost")      # (100: about this league's passer rating, so an average game is 65)
			# what he did with his legs (designed runs and scrambles): only a gain, so a pocket passer who never runs is not marked down
			r += 0.06 * maxf(_v(d, "rush_yds") - 10.0, 0.0) + 4.0 * _v(d, "rush_td")
		"RB", "FB":
			var carries: float = _v(d, "rush_att")
			if carries + _v(d, "tgt") < 3.0:
				return -1.0
			var ypc: float = _v(d, "rush_yds") / maxf(carries, 1.0)
			r = 65.0 + 4.0 * (ypc - 4.3) * minf(carries / 12.0, 1.0) + 5.0 * _v(d, "rush_td") + 5.0 * _v(d, "rec_td") + 0.12 * (_v(d, "rec_yds") - 20.0) - 6.0 * _v(d, "fum_lost")
			var cw: float = _pct(d, "o_carry_w", "o_carry")
			if cw >= 0.0 and _v(d, "o_carry") >= 5.0:
				r += 0.18 * (cw - 58.0)
		"WR", "TE":
			var tgt: float = _v(d, "tgt")
			var base_rw: float = 57.7 if pos == "WR" else 47.7
			r = 63.0 + 0.12 * (_v(d, "rec_yds") - (45.0 if pos == "WR" else 30.0)) + 6.0 * _v(d, "rec_td") - 4.0 * _v(d, "drops") - 6.0 * _v(d, "fum_lost")
			if tgt >= 3.0:
				r += 10.0 * (_v(d, "rec") / tgt - 0.68)
			var rw: float = _pct(d, "o_route_w", "o_route")
			if rw >= 0.0 and _v(d, "o_route") >= 8.0:
				r += 0.22 * (rw - base_rw)
			if pos == "TE":
				r += 2.5
				var bw: float = _pct(d, "o_block_w", "o_block")
				if bw >= 0.0 and _v(d, "o_block") >= 6.0:
					r += 0.12 * (bw - 53.0)
		"OL":
			var pw: float = _pct(d, "o_rush_w", "o_rush")
			var bw2: float = _pct(d, "o_block_w", "o_block")
			var np: float = _v(d, "o_rush")
			var nb: float = _v(d, "o_block")
			if np + nb < 10.0:
				return -1.0
			var comp: float = 0.0
			if np > 0.0:
				comp += (pw - 90.5) * 1.2 * np
			if nb > 0.0:
				comp += (bw2 - 63.4) * 0.4 * nb
			r = 71.0 + comp / (np + nb) * 1.0 - 2.5 * _v(d, "pressures_allowed")
		"DL":
			r = 57.0 + 3.0 * _v(d, "pressures") + 10.5 * _v(d, "sacks") + 3.5 * _v(d, "tfl") + 0.6 * (_v(d, "solo") + _v(d, "ast") - 3.0) + 3.0 * _v(d, "pd") + 4.0 * _v(d, "ff")
			var dw: float = _pct(d, "d_block_w", "d_block")
			if dw >= 0.0 and _v(d, "d_block") >= 6.0:
				r += 0.18 * (dw - 39.0)
		"LB":
			r = 59.0 + 0.8 * (_v(d, "solo") + _v(d, "ast") - 5.0) + 10.5 * _v(d, "sacks") + 3.5 * _v(d, "tfl") + 6.0 * _v(d, "def_ints") + 3.0 * _v(d, "pd") + 3.0 * _v(d, "ff")
			var lw: float = _pct(d, "d_block_w", "d_block")
			if lw >= 0.0 and _v(d, "d_block") >= 5.0:
				r += 0.2 * (lw - 29.0)
			r += _coverage(d)
		"DB":
			r = 62.5 + 0.7 * (_v(d, "solo") + _v(d, "ast") - 3.5) + 7.0 * _v(d, "def_ints") + 3.0 * _v(d, "pd") + 3.0 * _v(d, "ff")      # TFLs and sacks are tracked for DBs but not graded
			r += _coverage(d)
	return clampf(r, 25.0, 99.0)


## Coverage part: completions and yards allowed on the throws that went at him.
static func _coverage(d: Dictionary) -> float:
	var tgt: float = _v(d, "cov_tgt")
	if tgt < 1.0:
		return 0.0
	var ypt: float = _v(d, "cov_yds") / tgt
	return clampf((7.0 - ypt) * 0.8 * minf(tgt / 3.0, 1.0), -8.0, 6.0) + clampf((0.6 - _v(d, "cov_rec") / tgt) * 6.0 * minf(tgt / 3.0, 1.0), -4.0, 3.0)
