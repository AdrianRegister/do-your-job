extends SceneTree
## Defensive-back blitzes: how often corners and safeties rush, how often they pressure the quarterback (the blocker or the
## quarterback lost the rep) and how often they get the sack, next to PFR's advanced defense numbers (2023-25: a DB blitz is a
## pressure about 17% of the time, a sack about 4.8%; corners blitz ~1.7 times a team-game, safeties ~2.4).
## Also the mean pass-rush rating the engine uses for each group's blitzers (a real `pass_rush` stat, else the old blend).
## PRESET=full godot --headless --path . --script res://tools/db_blitz_check.gd -- [games per team]

const WorldTeams = preload("res://tools/world_teams.gd")

const NFL := {"CB": {"press": 0.170, "sack": 0.048, "per_game": 1.70}, "S": {"press": 0.175, "sack": 0.048, "per_game": 2.40}}


func _group(slot: String) -> String:
	if slot.begins_with("CB"):
		return "CB"
	if slot.begins_with("S_"):
		return "S"
	return ""


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var per_team: int = int(cl[0]) if cl.size() > 0 else 4
	var teams: Dictionary = WorldTeams.load_teams()
	var ids: Array = teams.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var tot: Dictionary = {}
	for g0 in ["CB", "S", "CB3"]:
		tot[g0] = {"reps": 0, "rolled": 0, "press": 0, "sacks": 0.0, "rating": 0.0}
	var team_games: int = 0
	var seed: int = 7000
	for i in ids.size():
		for g in per_team:
			var a: Team = teams[ids[i]]
			var b: Team = teams[WorldTeams.opponent(ids, i, g)]
			var gs := GameState.new()
			seed += 1
			gs.start(a, b, pb, WorldTeams.game_options().merged({"seed": seed}))
			WorldTeams.set_site(gs, a.id)
			var guard: int = 0
			while not gs.game_over and guard < 400:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				for m in ctx.matchups:
					var mm: Matchup = m
					if mm.role != "rush" or bool(mm.meta.get("dropping", false)):
						continue      # (a zone drop is not a blitz)
					var grp: String = _group(mm.def_slot)
					if grp == "":
						continue
					for key in ([grp, "CB3"] if (mm.def_slot == "CB3" or mm.def_slot == "CB4") else [grp]):
						var t: Dictionary = tot[key]
						t["reps"] += 1
						t["rating"] += mm.def_player.weighted(mm.def_weights)
						if mm.rolled:
							t["rolled"] += 1
							if not mm.won:
								t["press"] += 1
						t["sacks"] += float(res.sack_credits.get(mm.def_slot, 0.0))
				gs.apply_result(ctx, res)
			team_games += 2
	print("DB blitzes, %s, %d team-games" % [WorldTeams.label(), team_games])
	print("%-4s %8s %10s %10s %9s %9s %9s %9s %8s" % ["grp", "reps", "per tm-gm", "NFL", "press%", "NFL", "sack%", "NFL", "rating"])
	for key in ["CB", "S", "CB3"]:
		var t2: Dictionary = tot[key]
		var reps: float = maxf(float(t2["reps"]), 1.0)
		var nf: Dictionary = NFL.get(key, {"press": 0.0, "sack": 0.0, "per_game": 0.0})
		print("%-4s %8d %10.2f %10.2f %8.1f%% %8.1f%% %8.1f%% %8.1f%% %8.1f" % [key, int(t2["reps"]), float(t2["reps"]) / float(team_games),
				float(nf["per_game"]), 100.0 * float(t2["press"]) / reps, 100.0 * float(nf["press"]), 100.0 * float(t2["sacks"]) / reps,
				100.0 * float(nf["sack"]), float(t2["rating"]) / reps])
	quit()
