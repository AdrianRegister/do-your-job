"""League-wide NFL benchmarks from nflverse files (regular season). Usage: python -I nfl_bench.py <data dir> 2023 2024 2025"""
import csv, gzip, os, sys, statistics as st
from collections import defaultdict

csv.field_size_limit(10**8)
D = sys.argv[1]
YEARS = sys.argv[2:]


def rows(path, opener=open):
    with opener(path, "rt", encoding="utf-8", newline="") as f:
        r = csv.reader(f)
        h = next(r)
        ix = {k: i for i, k in enumerate(h)}
        for row in r:
            yield ix, row


def f(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def tb(v):
    return v in ("1", "1.0", "TRUE", "True", "true")


out = {}
for y in YEARS:
    pos = {}
    for ix, r in rows(os.path.join(D, f"roster_{y}.csv")):
        pos[r[ix["gsis_id"]]] = r[ix["position"]]
    part = {}
    for ix, r in rows(os.path.join(D, f"part_{y}.csv")):
        part[(r[ix["nflverse_game_id"]], r[ix["play_id"]])] = (
            r[ix["was_pressure"]], f(r[ix["time_to_throw"]]), f(r[ix["number_of_pass_rushers"]]))
    ftn = {}
    for ix, r in rows(os.path.join(D, f"ftn_{y}.csv")):
        ftn[(r[ix["nflverse_game_id"]], r[ix["nflverse_play_id"]])] = (
            tb(r[ix["is_drop"]]), tb(r[ix["is_qb_sneak"]]), f(r[ix["n_pass_rushers"]]))

    c = defaultdict(float)
    team_games = set()
    final = {}
    drives = {}  # (game, drive) -> dict
    qb = defaultdict(lambda: [0, 0])  # passer id -> [dropbacks, designed runs]
    ttt, dpi_yds = [], []
    for ix, r in rows(os.path.join(D, f"pbp_{y}.csv.gz"), gzip.open):
        g = lambda k: r[ix[k]]
        if g("season_type") != "REG":
            continue
        gid, pt, pos_t = g("game_id"), g("play_type"), g("posteam")
        final[gid] = (f(g("total_home_score")) or 0, f(g("total_away_score")) or 0)
        if pos_t:
            team_games.add((gid, pos_t))
        desc = g("desc")
        yds = f(g("yards_gained")) or 0.0
        # drives
        dk = (gid, g("fixed_drive"))
        if pos_t and g("fixed_drive") and pt not in ("kickoff",):
            d = drives.setdefault(dk, {"team": pos_t, "pts": 0, "in20": False, "res": g("fixed_drive_result")})
            if tb(g("drive_inside20")):
                d["in20"] = True
            if g("td_team") == pos_t and (tb(g("pass_touchdown")) or tb(g("rush_touchdown"))):
                d["pts"] += 6
            if g("extra_point_result") == "good":
                d["pts"] += 1
            if g("two_point_conv_result") == "success":
                d["pts"] += 2
            if g("field_goal_result") == "made":
                d["pts"] += 3
        # first downs
        for k in ("first_down_rush", "first_down_pass", "first_down_penalty"):
            c["first_downs"] += 1 if tb(g(k)) else 0
        # penalties
        if tb(g("penalty")) and g("penalty_type"):
            dl = desc.lower()
            if "declined" not in dl and "offsetting" not in dl:
                c["pen"] += 1
                c["pen_yds"] += f(g("penalty_yards")) or 0
                ptype = g("penalty_type")
                c["pen:" + ptype] += 1
                if ptype == "Defensive Pass Interference":
                    dpi_yds.append(f(g("penalty_yards")) or 0)
        # special teams
        if g("field_goal_result") in ("made", "missed", "blocked"):
            c["fg_att"] += 1
            c["fg_made"] += g("field_goal_result") == "made"
            c["fg_blk"] += g("field_goal_result") == "blocked"
            if (f(g("kick_distance")) or 0) >= 50:
                c["fg50_att"] += 1
                c["fg50_made"] += g("field_goal_result") == "made"
        if g("extra_point_result") in ("good", "failed", "blocked"):
            c["xp_att"] += 1
            c["xp_good"] += g("extra_point_result") == "good"
        if g("two_point_conv_result") in ("success", "failure"):
            c["two_att"] += 1
            c["two_ok"] += g("two_point_conv_result") == "success"
        if pt == "kickoff" and "onside" not in desc.lower():
            c["ko"] += 1
            if tb(g("touchback")):
                c["ko_tb"] += 1
            elif g("kickoff_returner_player_id"):
                c["kr"] += 1
                c["kr_yds"] += f(g("return_yards")) or 0
        if pt == "punt":
            c["punts"] += 1
            if tb(g("punt_blocked")):
                c["punt_blk"] += 1
            else:
                c["punt_gross"] += f(g("kick_distance")) or 0
                c["punt_ret_yds_all"] += f(g("return_yards")) or 0
                c["punt_tb"] += 1 if tb(g("touchback")) else 0
                c["punt_nb"] += 1
                if g("punt_returner_player_id") and not tb(g("punt_fair_catch")):
                    c["pr"] += 1
                    c["pr_yds"] += f(g("return_yards")) or 0
        # scrimmage
        if pt not in ("pass", "run", "qb_kneel", "qb_spike"):
            continue
        c["plays"] += 1
        c["tot_yds"] += yds
        dn = g("down")
        if tb(g("third_down_converted")): c["3c"] += 1
        if tb(g("third_down_failed")): c["3f"] += 1
        if tb(g("fourth_down_converted")): c["4c"] += 1
        if tb(g("fourth_down_failed")): c["4f"] += 1
        drop, rush, scr, sack = tb(g("qb_dropback")), tb(g("rush")), tb(g("qb_scramble")), tb(g("sack"))
        kneel = pt == "qb_kneel"
        key = (gid, g("play_id"))
        if tb(g("interception")): c["int"] += 1
        if tb(g("fumble_lost")) and g("fumbled_1_team") == pos_t: c["fum_lost"] += 1
        if tb(g("fumble")) and g("fumbled_1_team") == pos_t: c["fum"] += 1
        if tb(g("rush_attempt")):
            c["rush_off"] += 1
            c["rush_off_yds"] += yds
        if drop or rush:
            if not kneel:
                c["dr_rush"] += 1
                c["drop_n"] += drop
                if dn in ("1", "2") and 0.2 <= (f(g("wp")) or 0) <= 0.8 and (f(g("half_seconds_remaining")) or 0) > 120:
                    c["neu"] += 1
                    c["neu_pass"] += drop
                e = f(g("epa"))
                if e is not None:
                    c["epa_n"] += 1; c["epa"] += e; c["succ"] += e > 0
                    if drop:
                        c["epa_dn"] += 1; c["epa_d"] += e; c["succ_d"] += e > 0
                    elif rush:
                        c["epa_rn"] += 1; c["epa_r"] += e; c["succ_r"] += e > 0
                comp = tb(g("complete_pass"))
                if (rush and not drop and yds >= 10) or (drop and comp and yds >= 20) or (scr and yds >= 10):
                    c["expl"] += 1
        if drop:
            pid = g("passer_player_id") or g("rusher_player_id")
            qb[pid][0] += 1
            c["scr"] += scr
            c["dropbacks"] += 1
            p = part.get(key)
            if p and not scr:
                if p[0] in ("TRUE", "FALSE", "1", "0"):
                    c["pr_n"] += 1; c["pr_yes"] += tb(p[0])
                if p[1]:
                    ttt.append(p[1])
            ft = ftn.get(key)
            nr = (ft[2] if ft else None) or (p[2] if p else None)
            if nr and not tb(g("qb_spike")):
                c["rush_n"] += 1; c["blitz"] += nr >= 5
        if tb(g("pass_attempt")) and not scr:
            if sack:
                c["sacks"] += 1
                c["sack_yds"] += yds
            elif pt != "qb_spike":
                c["att"] += 1
                comp = tb(g("complete_pass"))
                c["comp"] += comp
                c["pass_yds"] += yds if comp else 0
                c["pass_td"] += tb(g("pass_touchdown"))
                rec = g("receiver_player_id")
                if rec:
                    c["tgt"] += 1
                    pp = pos.get(rec, "?")
                    grp = "RB" if pp in ("RB", "FB") else pp if pp in ("WR", "TE") else "other"
                    c["tgt:" + grp] += 1
                    ay = f(g("air_yards"))
                    if ay is not None:
                        c["ay_n"] += 1; c["ay"] += ay
                    ft = ftn.get(key)
                    if ft:
                        c["ftn_tgt"] += 1; c["drops"] += ft[0]
                if comp:
                    yac = f(g("yards_after_catch"))
                    if yac is not None:
                        c["yac_n"] += 1; c["yac"] += yac
                    if tb(g("fumble_lost")) and g("fumbled_1_player_id") == rec:
                        c["catch_fum_lost"] += 1
        if rush and not scr and not kneel:
            rid = g("rusher_player_id")
            rp = pos.get(rid, "?")
            c["drun"] += 1
            c["drun_yds"] += yds
            c["stuff"] += yds <= 0
            c["r10"] += yds >= 10
            c["r20"] += yds >= 20
            if rp in ("RB", "FB"):
                c["rb_n"] += 1; c["rb_yds"] += yds
            if rp == "QB":
                qb[rid][1] += 1
                ft = ftn.get(key)
                if ft and ft[1] and (f(g("ydstogo")) or 9) <= 1:
                    c["sneak1"] += 1
                    c["sneak1_ok"] += tb(g("first_down_rush")) or tb(g("rush_touchdown"))

    tg = len(team_games)
    dv = list(drives.values())
    rz = [d for d in dv if d["in20"]]
    pr = lambda n, d: c[n] / c[d] if c[d] else float("nan")
    att, comp = c["att"], c["comp"]
    a = ((comp / att) - 0.3) * 5; b = ((c["pass_yds"] / att) - 3) * 0.25
    cc = (c["pass_td"] / att) * 20; dd = 2.375 - (c["int"] / att * 25)
    clamp = lambda v: max(0, min(2.375, v))
    rating = (clamp(a) + clamp(b) + clamp(cc) + clamp(dd)) / 6 * 100
    duals = sorted([v[1] / (v[0] + v[1]) for v in qb.values() if v[0] >= 250], reverse=True)
    pen = {k[4:]: v / tg for k, v in c.items() if k.startswith("pen:")}
    o = {
        "team_games": tg,
        "points_tg": sum(h + a_ for h, a_ in final.values()) / tg,
        "drives_tg": len(dv) / tg,
        "pts_drive": sum(d["pts"] for d in dv) / len(dv),
        "plays_tg": c["plays"] / tg,
        "ypp": c["tot_yds"] / c["plays"],
        "yds_tg": c["tot_yds"] / tg,
        "first_downs_tg": c["first_downs"] / tg,
        "pass_rate": pr("drop_n", "dr_rush"),
        "neutral_early_pass_rate": pr("neu_pass", "neu"),
        "comp_pct": comp / att,
        "ypa": c["pass_yds"] / att,
        "nypa": (c["pass_yds"] + c["sack_yds"]) / (att + c["sacks"]),
        "td_pct": c["pass_td"] / att,
        "int_pct": c["int"] / att,
        "sack_pct": c["sacks"] / (att + c["sacks"]),
        "pressure_pct_ngs": pr("pr_yes", "pr_n"),
        "pressure_sample": c["pr_n"],
        "blitz_pct": pr("blitz", "rush_n"),
        "adot": pr("ay", "ay_n"),
        "yac_per_comp": pr("yac", "yac_n"),
        "time_to_throw": st.mean(ttt) if ttt else float("nan"),
        "scramble_pct": pr("scr", "dropbacks"),
        "tgt_WR": pr("tgt:WR", "tgt"), "tgt_TE": pr("tgt:TE", "tgt"), "tgt_RB": pr("tgt:RB", "tgt"),
        "drop_pct_ftn": pr("drops", "ftn_tgt"),
        "passer_rating": rating,
        "ypc_official": pr("rush_off_yds", "rush_off"),
        "ypc_designed": pr("drun_yds", "drun"),
        "ypc_rb": pr("rb_yds", "rb_n"),
        "stuff_pct": pr("stuff", "drun"),
        "run10_pct": pr("r10", "drun"),
        "run20_pct": pr("r20", "drun"),
        "qb_designed_run_share_top5": st.mean(duals[:5]),
        "qb_designed_run_share_median": st.median(duals),
        "sneak_1yd_conv": pr("sneak1_ok", "sneak1"), "sneak_1yd_n": c["sneak1"],
        "third_conv": c["3c"] / (c["3c"] + c["3f"]),
        "fourth_conv": c["4c"] / (c["4c"] + c["4f"]),
        "fourth_att_tg": (c["4c"] + c["4f"]) / tg,
        "rz_td_pct": sum(d["res"] == "Touchdown" for d in rz) / len(rz),
        "two_pt": pr("two_ok", "two_att"),
        "success": pr("succ", "epa_n"), "success_pass": pr("succ_d", "epa_dn"), "success_run": pr("succ_r", "epa_rn"),
        "epa_play": pr("epa", "epa_n"), "epa_dropback": pr("epa_d", "epa_dn"), "epa_rush": pr("epa_r", "epa_rn"),
        "explosive_pct": pr("expl", "dr_rush"),
        "giveaways_tg": (c["int"] + c["fum_lost"]) / tg,
        "fumbles_tg": c["fum"] / tg, "fum_lost_tg": c["fum_lost"] / tg,
        "catch_fum_lost_pct": pr("catch_fum_lost", "comp"),
        "pen_tg": c["pen"] / tg, "pen_yds_tg": c["pen_yds"] / tg,
        "hold_off_tg": pen.get("Offensive Holding", 0),
        "dpi_tg": pen.get("Defensive Pass Interference", 0), "dpi_avg": st.mean(dpi_yds),
        "opi_tg": pen.get("Offensive Pass Interference", 0),
        "false_start_tg": pen.get("False Start", 0),
        "def_offside_tg": pen.get("Defensive Offside", 0) + pen.get("Encroachment", 0) + pen.get("Neutral Zone Infraction", 0),
        "fg_pct": pr("fg_made", "fg_att"), "fg50_pct": pr("fg50_made", "fg50_att"), "xp_pct": pr("xp_good", "xp_att"),
        "ko_tb_pct": pr("ko_tb", "ko"), "kr_avg": pr("kr_yds", "kr"),
        "punt_gross": pr("punt_gross", "punt_nb"),
        "punt_net": (c["punt_gross"] - c["punt_ret_yds_all"] - 20 * c["punt_tb"]) / c["punts"],
        "pr_avg": pr("pr_yds", "pr"), "punts_tg": c["punts"] / tg,
        "blocks_team_season": (c["fg_blk"] + c["punt_blk"]) / 32,
        "top_penalties": sorted(pen.items(), key=lambda kv: -kv[1])[:8],
    }
    # leaders
    ps = defaultdict(list)
    for ix, r in rows(os.path.join(D, f"pstats_{y}.csv")):
        g = lambda k: f(r[ix[k]]) or 0
        ps["pass_yds"].append(g("passing_yards")); ps["pass_td"].append(g("passing_tds"))
        ps["rush_yds"].append(g("rushing_yards")); ps["rec_yds"].append(g("receiving_yards"))
        ps["rec"].append(g("receptions")); ps["sacks"].append(g("def_sacks"))
        ps["tackles"].append(g("def_tackles_solo") + g("def_tackles_with_assist") + g("def_tackle_assists"))
        ps["tackles_alt"].append(g("def_tackles_solo") + g("def_tackle_assists"))
        ps["ints"].append(g("def_interceptions"))
    for k, v in ps.items():
        v.sort(reverse=True)
        o["lead_" + k] = (v[0], v[9])
    out[y] = o

keys = [k for k in out[YEARS[0]] if k != "top_penalties"]
print("%-30s" % "stat" + "".join("%12s" % y for y in YEARS) + "%12s" % "mean")
for k in keys:
    vals = [out[y][k] for y in YEARS]
    if isinstance(vals[0], tuple):
        print("%-30s" % k + "".join("%12s" % ("%g/%g" % v) for v in vals))
    else:
        print("%-30s" % k + "".join("%12.4f" % v for v in vals) + "%12.4f" % st.mean(vals))
for y in YEARS:
    print(y, "top penalties/team game:", ", ".join("%s %.2f" % kv for kv in out[y]["top_penalties"]))
