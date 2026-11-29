"""Builds the career-mode roster files (data/career/rosters/<TEAM>.json) for the mini-league teams.

python tools/build_rosters.py

Inputs
  data/career/source/depth_charts_2026-11-24.txt   real depth charts (names, positions, depth order) from ESPN
  data/teams.json                                  the original six teams: real stat blocks for players already in the game
  data/career/source/player_notes.json             hand-made ovr / age / position notes for notable players (my estimates).
                                                   Keyed by name, or "Name|TEAM" when two real players share a name (the team key wins).

What is real and what is estimated (every player carries a `confidence` tag)
  "existing"   the player was already in data/teams.json: the stat block is the one the game already had
  "estimated"  a real player: name, position and depth order are real; the stat block is GENERATED from a documented
               model (below); the overall, age and number are estimates
  "generated"  a fictional practice squad / depth body filling a roster out to 53 + 16

The model: for each stat group and position detail (tackle, guard, center, edge rusher, interior lineman, ...) the stat SHAPE
(which stats are high or low for that position) is taken from the starters already in the game. A target overall is
set by tier (an explicit estimate for notable players, else the average starter of the group) and by depth rank (backups are
about 8 to 15 points below starters, as in the game's own data), the shape plus a little deterministic noise (seeded
by the player's name, so a rebuild gives the same file) is shifted to hit the target, and the block is clamped to 35..99.
"""
import hashlib
import json
import os
import random
import re
import statistics as st

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRCS = [os.path.join(ROOT, "data", "career", "source", f) for f in ("depth_charts_2026-11-24.txt", "depth_charts_2026-11-24_b.txt", "depth_charts_2026-11-24_c.txt")]
NOTES = os.path.join(ROOT, "data", "career", "source", "player_notes.json")
OUT = os.path.join(ROOT, "data", "career", "rosters")
os.makedirs(OUT, exist_ok=True)

teams_json = json.load(open(os.path.join(ROOT, "data", "teams.json"), encoding="utf-8"))
SCHEMA = teams_json["stat_schema"]
notes = json.load(open(NOTES, encoding="utf-8"))

# ------------------------------------------------------------------ what the game already knows
SLOT_DETAIL = {"LT": "T", "RT": "T", "LG": "G", "RG": "G", "C": "C", "DE_L": "DE", "DE_R": "DE", "DT_L": "DT", "DT_R": "DT",
               "LB_M": "MLB", "LB_L": "OLB", "LB_R": "OLB", "CB_L": "CB", "CB_R": "CB", "CB3": "CB", "CB4": "CB", "S_F": "S", "S_S": "S",
               "WR1": "WR", "WR2": "WR", "WR3": "WR", "TE": "TE", "TE2": "TE", "TE3": "TE", "QB": "QB", "RB": "RB", "FB": "FB"}
existing = {}          # name -> (group, number, stats list)
shape_rows = {}        # (group, detail) -> list of stat vectors
for tm in teams_json["teams"]:
    for side in ("offense", "defense"):
        for slot, row in tm[side].items():
            existing[row[0]] = (row[2], int(row[1]), list(row[3]))
            shape_rows.setdefault((row[2], SLOT_DETAIL[slot]), []).append(list(row[3]))
    for row in tm["bench"]:
        existing[row[0]] = (row[2], int(row[1]), list(row[3]))
        shape_rows.setdefault((row[2], "bench"), []).append(list(row[3]))
SHAPE = {}             # (group, detail) -> per-stat offsets from the mean of the block
START_MEAN = {}        # group -> mean overall of a starter
for (g, d), vecs in shape_rows.items():
    if d == "bench":
        continue
    means = [st.mean(v[i] for v in vecs) for i in range(len(SCHEMA[g]))]
    ovr = st.mean(means)
    SHAPE[(g, d)] = [m - ovr for m in means]
    START_MEAN.setdefault(g, []).append(ovr)
START_MEAN = {g: st.mean(v) for g, v in START_MEAN.items()}
START_MEAN["TE"] = max(START_MEAN.get("TE", 65.0), 68.0)
GROUP_SHAPE = {}
for (g, d), s in SHAPE.items():
    GROUP_SHAPE.setdefault(g, []).append(s)
GROUP_SHAPE = {g: [st.mean(v[i] for v in vs) for i in range(len(SCHEMA[g]))] for g, vs in GROUP_SHAPE.items()}
RANK_DROP = {1: 0, 2: -8, 3: -11, 4: -13}      # depth rank -> change from a starter's overall (rank 5+: -15)

# ------------------------------------------------------------------ the depth charts
LABEL_43 = {"QB": ("QB", "QB"), "RB": ("RB", "RB"), "FB": ("FB", "FB"), "WR1": ("WR", "WR"), "WR2": ("WR", "WR"), "WR3": ("WR", "WR"),
            "TE": ("TE", "TE"), "LT": ("OL", "T"), "RT": ("OL", "T"), "LG": ("OL", "G"), "RG": ("OL", "G"), "C": ("OL", "C"),
            "LDE": ("DL", "DE"), "RDE": ("DL", "DE"), "LDT": ("DL", "DT"), "RDT": ("DL", "DT"),
            "WLB": ("LB", "OLB"), "SLB": ("LB", "OLB"), "MLB": ("LB", "MLB"),
            "LCB": ("DB", "CB"), "RCB": ("DB", "CB"), "NB": ("DB", "CB"), "SS": ("DB", "S"), "FS": ("DB", "S")}
LABEL_34 = dict(LABEL_43)
LABEL_34.update({"LDE": ("DL", "DT"), "RDE": ("DL", "DT"), "NT": ("DL", "DT"), "LILB": ("LB", "MLB"), "RILB": ("LB", "MLB")})


def parse_source():
    teams = {}
    for src in SRCS:
        for line in open(src, encoding="utf-8"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            team, label, depth, name, tag = (line.split("|") + [""])[:5]
            teams.setdefault(team, []).append((label, int(depth), name, tag))
    return teams


def seeded(name):
    return random.Random(int(hashlib.md5(name.encode("utf-8")).hexdigest()[:12], 16))


def clamp(v, lo=35, hi=99):
    return max(lo, min(hi, v))


def gen_stats(name, group, detail, target, mobility_bonus=0):
    rng = seeded("stats:" + name)
    shape = SHAPE.get((group, detail)) or GROUP_SHAPE[group]
    vals = [target + shape[i] + rng.gauss(0, 3.5) for i in range(len(shape))]
    if group == "QB" and mobility_bonus:
        vals[3] += mobility_bonus
    vals = [clamp(v) for v in vals]
    delta = target - st.mean(vals)
    vals = [int(round(clamp(v + delta))) for v in vals]
    return vals


def default_age(name, rank, group):
    rng = seeded("age:" + name)
    base = {"QB": 28, "RB": 25, "WR": 26, "TE": 26, "OL": 27, "DL": 26, "LB": 26, "DB": 26, "FB": 27}[group]
    a = int(round(rng.gauss(base + (0 if rank == 1 else -1), 2.6)))
    return max(22, min(36, a))


NUMBER_RANGES = {"QB": (1, 19), "RB": (20, 39), "FB": (40, 49), "WR": (80, 89), "TE": (80, 89), "OL": (60, 79), "DL": (90, 99),
                 "LB": (40, 59), "DB": (20, 39)}
WR_ALT = (10, 19)
DL_ALT = (70, 79)

FIRST = ["Aaron", "Brandon", "Caleb", "Darnell", "Elijah", "Marcus", "Terrell", "Jaylen", "Devin", "Cole", "Trevor", "Isaiah", "Malik",
         "Tyrese", "Corey", "Jordan", "Xavier", "Damon", "Reggie", "Shawn", "Andre", "Derek", "Colin", "Jamal", "Nate", "Quincy"]
LAST = ["Brooks", "Carter", "Dawson", "Ellis", "Foster", "Grant", "Hayes", "Ingram", "Jennings", "Knox", "Lowe", "Mercer", "Nash",
        "Odom", "Pierce", "Quarles", "Reeves", "Sutton", "Tate", "Underwood", "Vance", "Whitfield", "York", "Zimmer", "Bishop", "Crane"]


def gen_name(rng, used):
    for _ in range(200):
        n = "%s %s" % (rng.choice(FIRST), rng.choice(LAST))
        if n not in used:
            used.add(n)
            return n
    return "Player %d" % rng.randint(100, 999)


# ----------------------------------------------------------------------- coordinators
COORD = {
    "BAL": {"head_coach": "Jesse Minter", "oc": ("Declan Doyle", 66, 64), "dc": ("Anthony Weaver", 70, 68)},
    "CIN": {"head_coach": "Zac Taylor", "oc": ("Dan Pitcher", 73, 70), "dc": ("Al Golden", 70, 68)},
    "PIT": {"head_coach": "Mike McCarthy", "oc": ("Brian Angelichio", 64, 62), "dc": ("Patrick Graham", 76, 74)},
    "PHI": {"head_coach": "Nick Sirianni", "oc": ("Sean Mannion", 64, 62), "dc": ("Vic Fangio", 94, 92)},
    "CLE": {"head_coach": "Todd Monken", "oc": ("Travis Switzer", 64, 62), "dc": ("Mike Rutenberg", 64, 62)},
    "DAL": {"head_coach": "Brian Schottenheimer", "oc": ("Klayton Adams", 68, 66), "dc": ("Christian Parker", 66, 64)},
    "NYG": {"head_coach": "John Harbaugh", "oc": ("Matt Nagy", 78, 76), "dc": ("Dennard Wilson", 74, 72)},
    "WAS": {"head_coach": "Dan Quinn", "oc": ("David Blough", 62, 60), "dc": ("Daronte Jones", 70, 68)},
    # second batch (AFC West, NFC South): staff names from memory of the 2026 offseason, NOT verified; ratings are estimates
    "DEN": {"head_coach": "Sean Payton", "oc": ("Joe Lombardi", 70, 68), "dc": ("Vance Joseph", 76, 72)},
    "KC": {"head_coach": "Andy Reid", "oc": ("Andy Reid", 90, 88), "dc": ("Steve Spagnuolo", 88, 86)},
    "LV": {"head_coach": "Klint Kubiak", "oc": ("Klint Kubiak", 83, 80), "dc": ("Rob Leonard", 62, 60)},
    "LAC": {"head_coach": "Jim Harbaugh", "oc": ("Mike McDaniel", 74, 74), "dc": ("Chris O'Leary", 68, 66)},
    "ATL": {"head_coach": "Kevin Stefanski", "oc": ("Tommy Rees", 64, 62), "dc": ("Jeff Ulbrich", 66, 64)},
    "CAR": {"head_coach": "Dave Canales", "oc": ("Brad Idzik", 62, 60), "dc": ("Ejiro Evero", 74, 72)},
    "NO": {"head_coach": "Kellen Moore", "oc": ("Kellen Moore", 74, 72), "dc": ("Brandon Staley", 68, 66)},
    "TB": {"head_coach": "Todd Bowles", "oc": ("Zac Robinson", 66, 64), "dc": ("Todd Bowles", 80, 78)},
    # third batch (staff names from the ESPN / Wikipedia fetch of 2026-11-24, ratings are estimates)
    "BUF": {"head_coach": "Joe Brady", "oc": ("Pete Carmichael Jr.", 66, 64), "dc": ("Jim Leonhard", 70, 68)},
    "MIA": {"head_coach": "Jeff Hafley", "oc": ("Bobby Slowik", 66, 64), "dc": ("Sean Duggan", 62, 60)},
    "NE": {"head_coach": "Mike Vrabel", "oc": ("Josh McDaniels", 76, 74), "dc": ("Zak Kuhr", 64, 62)},
    "NYJ": {"head_coach": "Aaron Glenn", "oc": ("Frank Reich", 68, 66), "dc": ("Brian Duker", 62, 60)},
    "HOU": {"head_coach": "DeMeco Ryans", "oc": ("Nick Caley", 66, 64), "dc": ("Matt Burke", 72, 70)},
    "IND": {"head_coach": "Shane Steichen", "oc": ("Jim Bob Cooter", 64, 62), "dc": ("Lou Anarumo", 78, 76)},
    "JAX": {"head_coach": "Liam Coen", "oc": ("Grant Udinski", 66, 64), "dc": ("Anthony Campanile", 66, 64)},
    "TEN": {"head_coach": "Robert Saleh", "oc": ("Brian Daboll", 78, 76), "dc": ("Gus Bradley", 70, 68)},
    "CHI": {"head_coach": "Ben Johnson", "oc": ("Press Taylor", 66, 64), "dc": ("Dennis Allen", 70, 68)},
    "DET": {"head_coach": "Dan Campbell", "oc": ("Drew Petzing", 66, 64), "dc": ("Kelvin Sheppard", 64, 62)},
    "GB": {"head_coach": "Matt LaFleur", "oc": ("Adam Stenavich", 72, 70), "dc": ("Jonathan Gannon", 72, 70)},
    "MIN": {"head_coach": "Kevin O'Connell", "oc": ("Wes Phillips", 68, 66), "dc": ("Brian Flores", 82, 80)},
    "ARI": {"head_coach": "Mike LaFleur", "oc": ("Nathaniel Hackett", 66, 64), "dc": ("Teryl Austin", 64, 62)},
    "LAR": {"head_coach": "Sean McVay", "oc": ("Nathan Scheelhaase", 70, 68), "dc": ("Chris Shula", 66, 64)},
    "SF": {"head_coach": "Kyle Shanahan", "oc": ("Klay Kubiak", 72, 70), "dc": ("Raheem Morris", 74, 72)},
    "SEA": {"head_coach": "Mike Macdonald", "oc": ("Brian Fleury", 68, 66), "dc": ("Aden Durde", 74, 72)},
}
COLORS = {"CLE": ("#311D00", "#FF3C00"), "DAL": ("#003594", "#B0B7BC"), "NYG": ("#0B2265", "#A71930"), "WAS": ("#5A1414", "#FFB612"),
          "DEN": ("#FB4F14", "#002244"), "LV": ("#000000", "#A5ACAF"), "LAC": ("#0080C6", "#FFC20E"), "ATL": ("#A71930", "#000000"),
          "CAR": ("#0085CA", "#101820"), "NO": ("#D3BC8D", "#101820"), "TB": ("#D50A0A", "#34302B"),
          "BUF": ("#00338D", "#C60C30"), "MIA": ("#008E97", "#FC4C02"), "NE": ("#002244", "#C60C30"), "NYJ": ("#125740", "#FFFFFF"),
          "HOU": ("#03202F", "#A71930"), "IND": ("#002C5F", "#A2AAAD"), "JAX": ("#006778", "#D7A22A"), "TEN": ("#4B92DB", "#0C2340"),
          "CHI": ("#0B162A", "#C83803"), "DET": ("#0076B6", "#B0B7BC"), "GB": ("#203731", "#FFB612"), "MIN": ("#4F2683", "#FFC62F"),
          "ARI": ("#97233F", "#000000"), "LAR": ("#003594", "#FFA300"), "SF": ("#AA0000", "#B3995D"), "SEA": ("#002244", "#69BE28")}
for tm in teams_json["teams"]:
    COLORS.setdefault(tm["id"], (tm["color"], tm.get("alt", "#F2F2F2")))
COORD_NOTE = ("Coordinator names from the 2026 team pages on Wikipedia (Pro Football Reference blocked the fetch); the play_calling and "
              "adaptability ratings are estimates (Vic Fangio 94/92 and Matt Nagy 78/76 are carried over from the game's earlier data).")

MIN_ACTIVE = {"QB": 2, "RB": 3, "FB": 1, "WR": 5, "TE": 3, "OL": 8, "DL": 8, "LB": 5, "CB": 5, "S": 3}
PS_PLAN = [("OL", 3), ("DL", 3), ("LB", 2), ("CB", 2), ("S", 1), ("WR", 2), ("TE", 1), ("RB", 1), ("QB", 1)]    # 16


def build_team(team_id, entries):
    is34 = any(l == "NT" for (l, d, n, t) in entries)
    labels = LABEL_34 if is34 else LABEL_43
    people = {}   # name -> dict
    for (label, depth, name, tag) in entries:
        if label not in labels:
            continue
        g, d = labels[label]
        # a 3-4 outside linebacker listed first at WLB / SLB is an edge rusher: a defensive end in this game's 4-3 slots
        if is34 and label in ("WLB", "SLB") and depth <= 2:
            g, d = "DL", "DE"
        p = people.setdefault(name, {"name": name, "slots": [], "tag": ""})
        p["slots"].append((depth, label, g, d))
        if tag:
            p["tag"] = tag
    players = []
    used_names = set(people)
    used_numbers = set()
    for name, p in people.items():
        p["slots"].sort(key=lambda x: (x[0], x[1]))
        depth, label, g, d = p["slots"][0]
        n = notes.get("%s|%s" % (name, team_id), notes.get(name, {}))
        if "position" in n:
            g = {"S": "DB", "CB": "DB", "FB": "FB", "TE": "TE", "OL": "OL", "DE": "DL", "DT": "DL", "LB": "LB", "QB": "QB", "RB": "RB", "WR": "WR"}[n["position"]]
            d = n["position"] if n["position"] in ("S", "CB", "DE", "DT", "TE", "FB") else d
        p.update({"group": g, "detail": d, "rank": depth, "alt": sorted({x[1] for x in p["slots"]})})
    existing_numbers = {}
    for name, p in people.items():
        e = existing.get(name)
        n = notes.get("%s|%s" % (name, team_id), notes.get(name, {}))
        g, d, rank = p["group"], p["detail"], p["rank"]
        if e and e[0] == g:   # already in the game: keep its stat block (my notes then only add age and position)
            stats = e[2]
            conf = "existing"
            number = e[1]
        else:
            if "ovr" in n:
                target = n["ovr"]
            else:
                target = START_MEAN[g] + RANK_DROP.get(rank, -15)
            stats = gen_stats(name, g, d, target, int(n.get("mobility_bonus", 0)))
            conf = "estimated"
            number = int(n["number"]) if "number" in n else 0
            if e and e[0] == g:
                number = number or e[1]
        age = int(n["age"]) if "age" in n else default_age(name, rank, g)
        players.append({"name": name, "number": number, "group": g, "position": d, "positions": p["alt"], "age": age,
                        "age_source": "note" if "age" in n else "estimated", "depth": rank, "stats": stats, "confidence": conf,
                        "injury_note": p["tag"]})
    # jersey numbers: keep what the game already had, give the rest a free one in the position's range
    rng = seeded("numbers:" + team_id)
    taken = set()
    for pl in players:   # two players of the old data can share a number: the second gets a new one
        if pl["number"] in taken:
            pl["number"] = 0
        elif pl["number"]:
            taken.add(pl["number"])
    for pl in players:
        if pl["number"]:
            continue
        lo, hi = NUMBER_RANGES[pl["group"]]
        pool = [x for x in range(lo, hi + 1) if x not in taken]
        if pl["group"] == "WR":
            pool = [x for x in range(10, 20) if x not in taken] + pool
        if pl["group"] == "DL":
            pool += [x for x in range(70, 80) if x not in taken]
        if not pool:
            pool = [x for x in range(1, 99) if x not in taken]
        pl["number"] = rng.choice(pool[:8] if pl["group"] != "WR" else pool[:6])
        taken.add(pl["number"])
    # position needs of the engine: a fullback, 3 tight ends, 4 corners ...
    def count(group, detail=None):
        return sum(1 for q in players if q["group"] == group and (detail is None or q["position"] == detail))

    gen_rng = seeded("gen:" + team_id)

    def add_generated(group, detail, rank, status):
        nm = gen_name(gen_rng, used_names)
        target = max(48.0, START_MEAN[group] + (-17 if status == "practice_squad" else -13) + gen_rng.gauss(0, 2.5))
        lo, hi = NUMBER_RANGES[group]
        pool = [x for x in range(lo, hi + 1) if x not in taken] or [x for x in range(1, 99) if x not in taken]
        num = gen_rng.choice(pool)
        taken.add(num)
        players.append({"name": nm, "number": num, "group": group, "position": detail, "positions": [detail], "age": gen_rng.randint(22, 25),
                        "age_source": "generated", "depth": rank, "stats": gen_stats(nm, group, detail, target), "confidence": "generated", "injury_note": ""})

    if count("FB") < 1:
        add_generated("FB", "FB", 1, "active")
    for g_, d_, need in (("OL", "C", 2), ("OL", "T", 4), ("OL", "G", 4), ("DL", "DE", 4), ("DL", "DT", 4), ("DB", "CB", 5), ("DB", "S", 3), ("LB", None, 5),
                         ("WR", None, 5), ("TE", None, 3), ("RB", None, 3), ("QB", None, 2)):
        while count(g_, d_) < need:
            add_generated(g_, d_ or {"LB": "MLB", "WR": "WR", "TE": "TE", "RB": "RB", "QB": "QB"}[g_], 3, "active")
    # choose the 53: the best of every group first (the group minimums), then the best of the rest
    def value(q):
        return sum(q["stats"]) / len(q["stats"])
    def grp_key(q):
        return "CB" if (q["group"] == "DB" and q["position"] == "CB") else ("S" if q["group"] == "DB" else q["group"])
    active, rest = [], sorted(players, key=lambda q: -value(q))
    for g_, need in MIN_ACTIVE.items():
        picked = [q for q in rest if grp_key(q) == g_][:need]
        for q in picked:
            active.append(q)
            rest.remove(q)
    for q in list(rest):
        if len(active) >= 53:
            break
        active.append(q)
        rest.remove(q)
    while len(active) < 53:
        add_generated("DL", "DT", 4, "active")
        active.append(players[-1])
        players.remove(players[-1]) if False else None
    ps = rest[:16]
    for q in active:
        q["status"] = "active"
    for q in ps:
        q["status"] = "practice_squad"
    # real players beyond the 53 + 16 are released (not kept); fill the practice squad with generated bodies
    ps_count = len(ps)
    plan = list(PS_PLAN)
    while ps_count < 16:
        for g_, k in plan:
            if ps_count >= 16:
                break
            group = {"CB": "DB", "S": "DB"}.get(g_, g_)
            detail = {"OL": "G", "DL": "DT", "LB": "MLB", "CB": "CB", "S": "S", "WR": "WR", "TE": "TE", "RB": "RB", "QB": "QB"}[g_]
            before = len(players)
            add_generated(group, detail, 5, "practice_squad")
            players[-1]["status"] = "practice_squad"
            ps.append(players[-1])
            ps_count += 1
    keep = active + ps
    keep.sort(key=lambda q: (q["status"] != "active", q["group"], q["position"], q["depth"], -value(q)))
    out = []
    for i, q in enumerate(keep):
        q = dict(q)
        q["id"] = "%s-%03d" % (team_id, i + 1)
        q["ovr"] = int(round(value(q)))
        out.append(q)
    co = COORD[team_id]
    return {
        "team": team_id, "season": 2026, "source": "ESPN depth chart 2026-11-24 (names, positions, depth order); ratings, ages and numbers estimated",
        "style": "3-4 base on the source depth chart (mapped to this game's 4-3 slots)" if is34 else "4-3 base",
        "colors": {"color": COLORS[team_id][0], "alt": COLORS[team_id][1]},
        "coordinators": {"head_coach": co["head_coach"], "oc": {"name": co["oc"][0], "play_calling": co["oc"][1], "adaptability": co["oc"][2]},
                         "dc": {"name": co["dc"][0], "play_calling": co["dc"][1], "adaptability": co["dc"][2]}, "note": COORD_NOTE},
        "players": out,
    }


def main():
    src = parse_source()
    print("%-4s %6s %6s %6s %6s | %s" % ("team", "real", "gen", "active", "ps", "mean ovr of the starters (QB RB WR TE OL DL LB DB)"))
    for team_id in ["BAL", "CIN", "PIT", "PHI", "CLE", "DAL", "NYG", "WAS", "DEN", "KC", "LV", "LAC", "ATL", "CAR", "NO", "TB",
                    "BUF", "MIA", "NE", "NYJ", "HOU", "IND", "JAX", "TEN", "CHI", "DET", "GB", "MIN", "ARI", "LAR", "SF", "SEA"]:
        roster = build_team(team_id, src[team_id])
        json.dump(roster, open(os.path.join(OUT, team_id + ".json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
        pl = roster["players"]
        real = sum(1 for q in pl if q["confidence"] != "generated")
        gen = len(pl) - real
        act = sum(1 for q in pl if q["status"] == "active")
        means = []
        for g in ("QB", "RB", "WR", "TE", "OL", "DL", "LB", "DB"):
            vals = sorted([q["ovr"] for q in pl if q["group"] == g and q["status"] == "active"], reverse=True)
            n = {"QB": 1, "RB": 1, "WR": 3, "TE": 1, "OL": 5, "DL": 4, "LB": 3, "DB": 6}[g]
            means.append(round(st.mean(vals[:n]), 1))
        print("%-4s %6d %6d %6d %6d | %s" % (team_id, real, gen, act, len(pl) - act, means))


main()
