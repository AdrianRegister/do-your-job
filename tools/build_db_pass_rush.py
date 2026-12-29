"""Adds the defensive backs' pass_rush rating (and the nickel corner position, NB) to the career rosters in place.

python tools/build_db_pass_rush.py [path/to/advstats_season_def.csv]

With the CSV (nflverse's PFR advanced defense stats, release pfr_advstats/advstats_season_def.csv) the real blitz numbers of every
corner and safety of the 2023-2026 seasons are pooled and written to data/career/source/db_blitz_pfr.json; without it that file
is read. Then every DB of data/career/rosters/*.json gets an 8th stat (pass_rush, the last of the DB schema in data/teams.json):

  pass_rush = anchor + rate_pts + volume_pts (+ NB_BONUS for a nickel), 35..95
    anchor      ANCHOR_W of speed, tackling and run defense, minus ANCHOR_DROP (before the stat the engine used 0.5 speed + 0.25
                tackling + 0.25 run defense for a DB's rush, rules.db_remap; that leaned too much on speed for a rating a player sees)
    rate_pts    RATE_SCALE x (his pressures per blitz - the DB average), shrunk toward the average by SHRINK blitzes
                (PFR, 2023-25: DBs 0.172 pressures a blitz)
    volume_pts  VOL_SCALE x log2 of his blitzes a game against the average (coaches send the men who get there), capped
  A player PFR does not know (a generated depth body, a rookie with no snaps) gets the anchor plus a little seeded noise.

Nickel corners: a corner listed first at NB on the source depth chart (and not also first at LCB / RCB) is position NB. The second
NB of the chart is one too when he has no outside spot. Rerunning is safe: an existing 8th stat is recomputed.
"""
import csv
import glob
import re
import hashlib
import json
import math
import os
import random
import sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROSTERS = os.path.join(ROOT, "data", "career", "rosters")
SRC_DIR = os.path.join(ROOT, "data", "career", "source")
PFR_OUT = os.path.join(SRC_DIR, "db_blitz_pfr.json")
DEPTH = [os.path.join(SRC_DIR, f) for f in ("depth_charts_2026-11-24.txt", "depth_charts_2026-11-24_b.txt", "depth_charts_2026-11-24_c.txt")]
SEASONS = ("2023", "2024", "2025", "2026")
DB_POS = ("CB", "LCB", "RCB", "DB", "S", "FS", "SS")

LEAGUE_RATE = 0.172     # PFR 2023-25, corners and safeties: pressures per blitz
SHRINK = 30.0           # blitzes of the league average mixed into his own rate
RATE_SCALE = 120.0      # rating points per unit of pressure rate (sd of the shrunk rate ~0.028 -> ~3.4 points)
VOL_SCALE = 3.0         # rating points per doubling of blitzes a game
VOL_CAP = 8.0
NB_BONUS = 3.0          # a nickel's rush is part of his job (practised every week)
NOISE = 3.0             # sd of the seeded noise for a player without a record
ANCHOR_W = {"speed": 0.35, "tackling": 0.35, "run_defense": 0.30}   # the anchor: getting there (speed) and finishing (tackling, taking on a back)
ANCHOR_DROP = 0.0       # points below the anchor a DB rushes at. Measured 2026-12-28 (tools/db_blitz_check.gd, PRESET=full): 0 keeps a
                        # DB blitz at the NFL's sack rate (CB 4.4% a blitz vs PFR 4.8%); 8 gave 3.6%, 16 gave 3.0%


def pfr_table(csv_path):
    agg = defaultdict(Counter)
    for r in csv.DictReader(open(csv_path, encoding="utf-8")):
        if r["season"] not in SEASONS or r["pos"] not in DB_POS:
            continue
        for k in ("bltz", "prss", "sk", "g"):
            try:
                agg[r["player"]][k] += float(r[k])
            except ValueError:
                pass
    out = {n: {k: round(c[k], 1) for k in ("bltz", "prss", "sk", "g")} for n, c in agg.items() if c["g"] > 0}
    return {"_note": "PFR advanced defense (nflverse pfr_advstats, advstats_season_def.csv), corners and safeties, seasons %s pooled: blitzes, pressures, sacks, games." % ", ".join(SEASONS),
            "players": dict(sorted(out.items()))}


def depth_nb():
    """name|TEAM -> True for the corners the source charts list as the nickel (NB) and not as a starting outside corner."""
    spots = defaultdict(dict)    # (team, name) -> {label: depth}
    for src in DEPTH:
        for line in open(src, encoding="utf-8"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            team, label, depth, name = (line.split("|") + ["", ""])[:4]
            spots[(team, name)][label] = min(int(depth), spots[(team, name)].get(label, 99))
    out = {}
    for (team, name), sp in spots.items():
        if "NB" not in sp:
            continue
        outside = min(sp.get("LCB", 99), sp.get("RCB", 99))
        if sp["NB"] <= 2 and outside > 1 and (sp["NB"] == 1 or outside == 99):
            out["%s|%s" % (name, team)] = True
    return out


NICK = {"pat": "patrick", "sauce": "ahmad", "dax": "daxton", "cam": "camryn", "kam": "kamren", "joshua": "josh", "riq": "tariq",
        "quan": "jartavius", "dru": "andru", "juju": "julius"}


def norm(name):
    n = name.lower().replace(".", "").replace("'", "").replace("-", " ")
    n = re.sub(r"\b(jr|sr|ii|iii|iv|v)\b", "", n).split()
    if n and n[0] in NICK:
        n[0] = NICK[n[0]]
    return " ".join(n)


def matcher(table):
    """roster name -> his PFR record or None: the exact name, then the normalized name (no suffix or punctuation, a few
    nicknames), then a unique first initial + last name."""
    by_norm, by_init = {}, {}
    for k, c in table.items():
        nk = norm(k)
        by_norm.setdefault(nk, []).append(c)
        parts = nk.split()
        if len(parts) >= 2:
            by_init.setdefault((parts[0][0], parts[-1]), []).append(c)

    def find(name):
        if name in table:
            return table[name]
        nk = norm(name)
        if len(by_norm.get(nk, [])) == 1:
            return by_norm[nk][0]
        parts = nk.split()
        if len(parts) >= 2 and len(by_init.get((parts[0][0], parts[-1]), [])) == 1:
            return by_init[(parts[0][0], parts[-1])][0]
        return None
    return find


def seeded(name):
    return random.Random(int(hashlib.md5(("rush:" + name).encode("utf-8")).hexdigest()[:12], 16))


def main():
    if len(sys.argv) > 1:
        table = pfr_table(sys.argv[1])
        json.dump(table, open(PFR_OUT, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    table = json.load(open(PFR_OUT, encoding="utf-8"))["players"]
    games = [c["bltz"] / c["g"] for c in table.values() if c["g"] >= 8]
    vol_avg = sum(games) / len(games)
    schema = json.load(open(os.path.join(ROOT, "data", "teams.json"), encoding="utf-8"))["stat_schema"]["DB"]
    idx = {k: i for i, k in enumerate(schema)}
    nb = depth_nb()
    find = matcher(table)
    rows = []
    for fn in sorted(glob.glob(os.path.join(ROSTERS, "*.json"))):
        roster = json.load(open(fn, encoding="utf-8"))
        tid = roster["team"]
        for p in roster["players"]:
            if p["group"] != "DB":
                continue
            st = p["stats"][:len(schema) - 1]
            blend = ANCHOR_W["speed"] * st[idx["speed"]] + ANCHOR_W["tackling"] * st[idx["tackling"]] + ANCHOR_W["run_defense"] * st[idx["run_defense"]] - ANCHOR_DROP
            c = find(p["name"])
            if c and c["g"] >= 4 and p["confidence"] != "generated":
                rate = (c["prss"] + LEAGUE_RATE * SHRINK) / (c["bltz"] + SHRINK)
                rate_pts = RATE_SCALE * (rate - LEAGUE_RATE)
                vol_pts = max(-VOL_CAP, min(VOL_CAP, VOL_SCALE * math.log2((c["bltz"] / c["g"] + 0.15) / (vol_avg + 0.15))))
                src = "pfr"
            else:
                rate_pts = 0.0
                vol_pts = seeded(p["name"]).gauss(0.0, NOISE)
                src = "blend"
            is_nb = p["position"] in ("CB", "NB") and nb.get("%s|%s" % (p["name"], tid), False)
            if p["position"] in ("CB", "NB"):
                p["position"] = "NB" if is_nb else "CB"
            val = blend + rate_pts + vol_pts + (NB_BONUS if is_nb else 0.0)
            p["stats"] = st + [int(round(max(35.0, min(95.0, val))))]
            rows.append((tid, p["name"], p["position"], src, round(blend, 1), p["stats"][-1]))
        json.dump(roster, open(fn, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    for pos in ("CB", "NB", "S"):
        vals = [r for r in rows if r[2] == pos]
        if vals:
            print("%-2s %3d players  mean blend %.1f  mean pass_rush %.1f  (%d from PFR)" % (pos, len(vals), sum(r[4] for r in vals) / len(vals),
                  sum(r[5] for r in vals) / len(vals), sum(1 for r in vals if r[3] == "pfr")))
    print("best pass rushers:")
    for r in sorted(rows, key=lambda x: -x[5])[:12]:
        print("  %-4s %-24s %-2s %-5s blend %.0f -> %d" % r)


main()
