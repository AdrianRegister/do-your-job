extends SceneTree
## What a stadium does to the kicking game: plays league games with a given site (a team id = its home stadium, "none" = neutral) and
## prints field goals by range, punts and kickoffs. Run it once per site and compare:
##   PRESET=full godot --headless --path . --script res://tools/stadium_check.gd -- <site> <games> <seed offset>


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var site: String = a[0] if a.size() > 0 else "none"
	var games: int = int(a[1]) if a.size() > 1 else 60
	var off: int = int(a[2]) if a.size() > 2 else 0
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
	var t: Dictionary = {}
	var pts: float = 0.0
	for g in games:
		var h: TeamRoster = rosters[ids[(g * 5 + off) % ids.size()]]
		var aw: TeamRoster = rosters[ids[(g * 11 + 3 + off) % ids.size()]]
		if h == aw:
			aw = rosters[ids[(g * 11 + 4 + off) % ids.size()]]
		var res: Dictionary = GameRunner.play(book, h, aw, pb, 3000 + off * 1000 + g, false, 810, true, false, "none" if site == "none" else site)
		pts += float(res["home_score"]) + float(res["away_score"])
		for uid in res["lines"]:
			var d: Dictionary = res["lines"][uid]
			for k in ["fga", "fgm", "fga_50", "fgm_50", "fga_60", "fgm_60", "punts", "punt_yds", "punt_blocked", "ko", "ko_tb", "ko_yds"]:
				t[k] = float(t.get(k, 0.0)) + float(d.get(k, 0.0))
	var gm: float = float(games)
	var pk: float = maxf(float(t.get("punts", 0.0)) - float(t.get("punt_blocked", 0.0)), 1.0)
	print("SITE %-5s games %d | pts %.1f | FG %.1f/g %.1f%% | 50+ %.2f/g %.1f%% | 60+ %.2f/g (%d made) | punt gross %.1f | KO flight %.1f, TB %.0f%%" % [site, games, pts / gm,
			float(t.get("fga", 0.0)) / gm, 100.0 * float(t.get("fgm", 0.0)) / maxf(float(t.get("fga", 0.0)), 1.0),
			float(t.get("fga_50", 0.0)) / gm, 100.0 * float(t.get("fgm_50", 0.0)) / maxf(float(t.get("fga_50", 0.0)), 1.0), float(t.get("fga_60", 0.0)) / gm, int(t.get("fgm_60", 0.0)),
			float(t.get("punt_yds", 0.0)) / pk, float(t.get("ko_yds", 0.0)) / maxf(float(t.get("ko", 0.0)), 1.0), 100.0 * float(t.get("ko_tb", 0.0)) / maxf(float(t.get("ko", 0.0)), 1.0)])
	quit(0)
