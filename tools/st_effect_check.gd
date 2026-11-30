extends SceneTree
## What a special teams coordinator is worth. Plays league games with the two coordinators' ratings set at random (45 / 70 / 95)
## and reports, by rating tier, the kicking-game results that follow from him, plus the points per game a 50-point edge is worth
## (a regression of the margin on the rating gap). Meant to be run in several processes with different seeds and combined:
##   godot --headless --path . --script res://tools/st_effect_check.gd -- <games> <seed offset>
## The last line starts with "SUMS" (parseable). tools/st_effect_combine.py adds several runs together.

const TIERS: Array = [45.0, 70.0, 95.0]


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 40
	var off: int = int(a[1]) if a.size() > 1 else 0
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var ids: Array = rosters.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + off
	var n: float = 0.0
	var sx: float = 0.0
	var sy: float = 0.0
	var sxy: float = 0.0
	var sxx: float = 0.0
	var tier_stats: Dictionary = {}
	for t in TIERS:
		tier_stats[t] = {}
	for g in games:
		var h: TeamRoster = rosters[ids[rng.randi_range(0, ids.size() - 1)]]
		var aw: TeamRoster = rosters[ids[rng.randi_range(0, ids.size() - 1)]]
		if h == aw:
			continue
		var th: float = TIERS[rng.randi_range(0, 2)]
		var ta: float = TIERS[rng.randi_range(0, 2)]
		h.coordinators["st"] = {"name": "Test", "play_calling": th, "adaptability": th}
		aw.coordinators["st"] = {"name": "Test", "play_calling": ta, "adaptability": ta}
		var res: Dictionary = GameRunner.play(book, h, aw, pb, 50000 + off * 100000 + g, false, 810, true, false)
		var x: float = (th - ta) / 50.0
		var y: float = float(res["home_score"]) - float(res["away_score"])
		n += 1.0
		sx += x
		sy += y
		sxy += x * y
		sxx += x * x
		for uid in res["lines"]:
			if not book.has(String(uid)):
				continue
			var tid2: String = (book[String(uid)] as PlayerRecord).team_id
			var tier: float = th if tid2 == h.team_id else ta
			var d: Dictionary = res["lines"][uid]
			var ts: Dictionary = tier_stats[tier]
			for k in ["punts", "punt_net", "punt_blocked", "pr", "pr_yds", "kr", "kr_yds", "kr_td", "ko", "ko_tb", "fga", "fgm", "fg_blocked", "onside", "onside_won"]:
				ts[k] = float(ts.get(k, 0.0)) + float(d.get(k, 0.0))
			ts["games"] = float(ts.get("games", 0.0)) + 0.0
		tier_stats[th]["g"] = float(tier_stats[th].get("g", 0.0)) + 1.0
		tier_stats[ta]["g"] = float(tier_stats[ta].get("g", 0.0)) + 1.0
	print("SUMS ", JSON.stringify({"n": n, "sx": sx, "sy": sy, "sxy": sxy, "sxx": sxx, "tiers": tier_stats}))
	quit(0)
