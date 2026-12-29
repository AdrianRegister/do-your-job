extends SceneTree
## Debug: in the nickel / dime packages, does the animation ever run the nickel (CB3 / CB4) across the field (from where he lines
## up to a far-away job), or draw him rushing when the call has him dropping into coverage?
##   godot --headless --path . --script res://tools/nb_align_scan.gd [-- verbose] [quick: nickel 11 only] [heavy: 12 / 13 personnel]
func _initialize() -> void:
	var verbose: bool = OS.get_cmdline_user_args().has("verbose")
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var n: int = 0
	var cross: int = 0
	var rush_drawn: int = 0
	var by_call: Dictionary = {}
	for pkg in (["nickel"] if OS.get_cmdline_user_args().has("quick") else ["nickel", "dime"]):
		for pers in (["11"] if OS.get_cmdline_user_args().has("quick") else (["12", "13"] if OS.get_cmdline_user_args().has("heavy") else ["11", "10"])):
			for fid in pb.formations:
				if String(fid).begins_with("_"):
					continue
				for oid in pb.offense:
					var oc: Dictionary = pb.offense[oid]
					if String(oc.get("type", "")) != "pass":
						continue
					for did in pb.defense:
						var dcall: Dictionary = pb.defense[did]
						if PackageRules.rushes(dcall, "LB_R") and not PackageRules.rushes(dcall, "LB_M"):
							# the nickel blitz (PackageRules.nickel_blitz, most snaps): the Mike blitzes, the nickel takes the Mike's drop
							dcall = PackageRules.swap_pass_slots(dcall, "LB_R", "LB_M")
						var ctx: PlayContext = gs.resolver.build_context(teams["PHI"], teams["KC"], oc, dcall, 0.0, pers, pkg, 0.0, String(fid))
						var res: PlayResult = gs.execute(ctx)
						if res.scramble or res.outcome == "sack" or bool(oc.get("screen", false)):
							continue
						for nb in ["CB3", "CB4"]:
							if not ctx.def_align.has(nb):
								continue
							var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("NB", teams["KC"], nb))
							var key: String = "d:" + nb
							if not (a["tracks"] as Dictionary).has(key):
								continue
							n += 1
							var tr: Array = a["tracks"][key]
							var y0: float = (tr[0][1] as Vector2).y
							var t_catch: float = 0.6
							var y_mid: float = PlayAnimator.sample(tr, t_catch).y
							var jobs: Array = []
							var covers: bool = false
							var rushes: bool = false
							for m in ctx.matchups:
								if String(m.def_slot) == nb:
									jobs.append("%s:%s" % [m.role, m.off_slot])
									if m.role == "route" or m.role == "route_rep" or m.role == "help":
										covers = true
									if m.role == "rush" and not bool(m.meta.get("dropping", false)):
										rushes = true
							var why: String = ""
							if absf(y_mid - y0) > 14.0:
								cross += 1
								why = "cross"
							# drawn engaged with a lineman although he is in coverage and not rushing
							var near_ol: bool = false
							for ol in ["LT", "LG", "C", "RG", "RT"]:
								if (a["tracks"] as Dictionary).has("o:" + ol) and PlayAnimator.sample(a["tracks"]["o:" + ol], 0.5).distance_to(PlayAnimator.sample(tr, 0.5)) < 1.6:
									near_ol = true
							if covers and not rushes and near_ol:
								rush_drawn += 1
								why = "rush"
							if why != "":
								var k2: String = "%s %s" % [why, did]
								by_call[k2] = int(by_call.get(k2, 0)) + 1
								if verbose:
									print("%s %s %s %s %s %s y0 %.1f -> %.1f  jobs %s" % [why, pkg, pers, fid, oid, did, y0, y_mid, jobs])
	print("nickel/dime snaps %d, NB runs across the field %d, NB drawn rushing while in coverage %d" % [n, cross, rush_drawn])
	var ks: Array = by_call.keys()
	ks.sort()
	for k in ks:
		print("  ", k, " ", by_call[k])
	quit(0)
