extends SceneTree
## GM ages and retirement: every GM has an age; the owner-GM in Dallas is never fired but steps down with age, and his successor (Stephen
## Jones, also the owner) takes over; other GMs retire from 65 (certain at 78); a save from before the ages gets them. Runs the owners'
## review over 25 offseasons on fake .500 standings (no games: the firing rules have nothing to say about a .500 team).
##   CAREER_SLOT=zz_gmage PRESET=full godot --headless --path . --script res://tools/gm_age_check.gd

var fails: int = 0


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 9)
	CareerSetup.start_league(st)
	var aged: int = 0
	for tid in st.gms:
		if (st.gms[tid] as Dictionary).has("age"):
			aged += 1
	_check(aged == st.gms.size(), "every GM has an age (%d of %d)" % [aged, st.gms.size()])
	_check(int(st.gms["DAL"]["age"]) == 84 and GeneralManager.is_owner(st.gms["DAL"], "DAL"), "Jerry Jones is 84 and the owner")
	var ids: Array = st.rosters.keys()
	var jerry_gone: int = 0
	var retired: int = 0
	var fired: int = 0
	for season in range(2026, 2051):
		var s := Standings.new(ids, season, 1)
		for tid in ids:      # a .500 record for everyone
			s.teams[tid]["w"] = 8
			s.teams[tid]["l"] = 8
		st.standings[str(season)] = s.to_dict()
		for line in GeneralManager.review(st, season):
			var ln: String = String(line)
			if ln.contains("retires") or ln.contains("steps down"):
				retired += 1
				if retired <= 12 or ln.contains("Jones"):
					print("   %d: %s" % [season, ln])
			elif ln.contains("fire"):
				fired += 1
			if ln.contains("Jerry Jones steps down"):
				jerry_gone = season
	_check(jerry_gone > 0 and jerry_gone <= 2026 + (92 - 84), "Jerry Jones steps down by 92 (after the %d season)" % jerry_gone)
	var dal: Dictionary = st.gms["DAL"]
	_check(String(dal["name"]) != "Jerry Jones", "Dallas has a new GM (%s, %d)" % [dal["name"], int(dal.get("age", 0))])
	if String(dal["name"]) == "Stephen Jones":
		_check(GeneralManager.is_owner(dal, "DAL"), "Stephen Jones is the owner too (never fired)")
	var oldest: int = 0
	for tid2 in st.gms:
		oldest = maxi(oldest, int(st.gms[tid2]["age"]) if not GeneralManager.is_owner(st.gms[tid2], String(tid2)) else 0)
	_check(oldest <= 78, "no GM (but an owner) is older than 78 after 25 seasons (oldest %d)" % oldest)
	_check(retired >= 15, "GMs retire over 25 seasons (%d retired or stepped down, %d fired)" % [retired, fired])
	# a save from before the ages
	var d: Dictionary = JSON.parse_string(JSON.stringify(st.to_dict()))
	for tid3 in d["gms"]:
		(d["gms"][tid3] as Dictionary).erase("age")
	var back: CareerState = CareerState.from_dict(d)
	var aged2: int = 0
	for tid4 in back.gms:
		if (back.gms[tid4] as Dictionary).has("age"):
			aged2 += 1
	_check(aged2 == back.gms.size(), "an old save's GMs get ages (%d)" % aged2)
	print("FAILS: %d" % fails)
	quit(0 if fails == 0 else 1)
