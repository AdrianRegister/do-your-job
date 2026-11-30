"""Adds up several st_effect_check.gd runs (one "SUMS {json}" line per file) and prints the coordinator effect.
   python tools/st_effect_combine.py out1.txt out2.txt ...
"""
import json
import sys

tot = {"n": 0.0, "sx": 0.0, "sy": 0.0, "sxy": 0.0, "sxx": 0.0}
tiers = {}
for path in sys.argv[1:]:
    for line in open(path, encoding="utf-8", errors="replace"):
        if line.startswith("SUMS "):
            d = json.loads(line[5:])
            for k in tot:
                tot[k] += d[k]
            for t, st in d["tiers"].items():
                tt = tiers.setdefault(t, {})
                for k, v in st.items():
                    tt[k] = tt.get(k, 0.0) + v
n = tot["n"]
mx = tot["sx"] / n
my = tot["sy"] / n
slope = (tot["sxy"] - n * mx * my) / (tot["sxx"] - n * mx * mx)
print("games %d: home margin %+.2f per +50 coordinator rating (45 -> 95 is %+.2f)" % (n, slope, slope))
for t in sorted(tiers, key=float):
    s = tiers[t]
    g = s.get("g", 1.0)
    punts = max(s.get("punts", 0.0) - s.get("punt_blocked", 0.0), 1.0)
    print("coordinator %s (%d team-games): net punt %.1f | blocked punts %.3f/g, blocked FG %.3f/g | punt returns %.1f yds | kick returns %.1f yds, TD %.3f/g | onside %.2f/g, won %.2f" % (
        t, g, s.get("punt_net", 0) / punts, s.get("punt_blocked", 0) / g, s.get("fg_blocked", 0) / g,
        s.get("pr_yds", 0) / max(s.get("pr", 0), 1), s.get("kr_yds", 0) / max(s.get("kr", 0), 1), s.get("kr_td", 0) / g,
        s.get("onside", 0) / g, s.get("onside_won", 0) / g))
