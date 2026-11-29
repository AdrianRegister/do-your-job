extends SceneTree
## How opponents split into speed / balanced / power types by position (speed minus strength), in the 32-team league.
##   PRESET=full godot --headless --path . --script res://tools/style_dist.gd
func _initialize() -> void:
	var st: CareerState = CareerState.new_career("full", 3)
	var req: Dictionary = {"position": "S", "slot": "S_F", "archetype": PlayerFactory.archetype_list("S")[0]["id"], "points": {}, "letter": "B", "name": "Style Tester", "number": 12, "college": "Test State", "height_in": 72, "weight_lb": 205}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	var by: Dictionary = {}
	var counts: Dictionary = {}
	for tid in st.rosters:
		var t: Team = (st.rosters[tid] as TeamRoster).build_engine_team(st.players)
		for p in t.all_players():
			var pl: Player = p
			var k: String = pl.pos
			if not by.has(k):
				by[k] = []
			by[k].append(pl.stat("speed") - pl.stat("strength"))
			var cnt: Dictionary = counts.get(k, {"speed": 0, "balanced": 0, "power": 0})
			cnt[ChoiceBook.shared().style_of(pl)] += 1
			counts[k] = cnt
	for k in by:
		var arr: Array = by[k]
		arr.sort()
		var n: int = arr.size()
		var mean: float = 0.0
		for v in arr:
			mean += float(v)
		mean /= float(n)
		var sq: float = 0.0
		for v2 in arr:
			sq += (float(v2) - mean) * (float(v2) - mean)
		var sp: int = arr.filter(func(x): return float(x) >= 8.0).size()
		var pw: int = arr.filter(func(x): return float(x) <= -8.0).size()
		print("%-3s n %4d mean %+6.1f sd %5.1f  speed-type %4.1f%%  power-type %4.1f%%  balanced %4.1f%%   p10 %+.0f p50 %+.0f p90 %+.0f" % [k, n, mean, sqrt(sq / n), 100.0 * sp / n, 100.0 * pw / n, 100.0 * (n - sp - pw) / n, arr[int(n * 0.1)], arr[n / 2], arr[int(n * 0.9)]])
	print("NEW TYPES (relative to his own position):")
	for k2 in counts:
		var c: Dictionary = counts[k2]
		var tot: float = float(c["speed"] + c["balanced"] + c["power"])
		print("  %-3s speed %4.1f%%  balanced %4.1f%%  power %4.1f%%" % [k2, 100.0 * c["speed"] / tot, 100.0 * c["balanced"] / tot, 100.0 * c["power"] / tot])
	quit(0)
