"""Turns the BASELINE_ROW lines printed by tools/baseline_measure.gd into baseline values.

python tools/baseline_apply.py <dir with ol.txt dl.txt wr.txt te.txt rb.txt lb.txt cb.txt s.txt> [--write] [--note "how it was measured"]

Without --write it only prints old -> new. With --write it updates the "model" entries of data/baselines.json
(average, and elite where the entry has one: the old elite / average ratio is kept) and stamps the source text.
"""
import json
import os
import sys
import datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(ROOT, "data", "baselines.json")


def rows(d):
    out = {}
    for fn in os.listdir(d):
        if not fn.endswith(".txt"):
            continue
        for ln in open(os.path.join(d, fn), encoding="utf-8", errors="ignore"):
            if ln.startswith("BASELINE_ROW "):
                r = json.loads(ln[len("BASELINE_ROW "):])
                out[(r["group"], r["slot"])] = r
    return out


def pool(rs, group, keys):
    tot = {k: 0.0 for k in keys}
    games = 0
    for (g, s), r in rs.items():
        if g != group:
            continue
        games += r["games"]
        for k in keys:
            tot[k] += float(r["tally"].get(k, 0.0))
    return tot, games


def ratio(a, b):
    return a / b if b > 0 else float("nan")


def main():
    d = sys.argv[1]
    write = "--write" in sys.argv
    rs = rows(d)
    base = json.load(open(BASE, encoding="utf-8"))
    new = {}   # (position, stat) -> average

    t, n = pool(rs, "OL", ["run_wins", "run_reps", "pass_reps", "pressures"])
    new[("OL", "run_block_win_rate")] = ratio(t["run_wins"], t["run_reps"])
    ref = {"OL pass pressure rate (estimate, not changed)": ratio(t["pressures"], t["pass_reps"])}
    for grp in ("TE", "WR"):
        t, n = pool(rs, grp, ["route_wins", "route_reps", "block_wins", "block_reps", "rec_yards", "targets", "catches"])
        new[(grp, "route_win_rate")] = ratio(t["route_wins"], t["route_reps"])
        new[(grp, "block_win_rate")] = ratio(t["block_wins"], t["block_reps"])
        ref[grp + " yards per route run (estimate, not changed)"] = ratio(t["rec_yards"], t["route_reps"])
        ref[grp + " catch rate (estimate, not changed)"] = ratio(t["catches"], t["targets"])
    t, n = pool(rs, "RB", ["carries", "carry_wins", "pickup_reps", "pickup_wins", "lead_reps", "lead_wins", "rush_yds", "rec_yards", "route_reps"])
    new[("RB", "carry_win_rate")] = ratio(t["carry_wins"], t["carries"])
    new[("RB", "block_win_rate")] = ratio(t["pickup_wins"] + t["lead_wins"], t["pickup_reps"] + t["lead_reps"])
    ref["RB yards per carry (estimate, not changed)"] = ratio(t["rush_yds"], t["carries"])
    ref["RB yards per route run (estimate, not changed)"] = ratio(t["rec_yards"], t["route_reps"])
    t, n = pool(rs, "DL", ["run_wins", "run_reps", "rush_wins", "rush_reps"])
    new[("DL", "run_stop_win_rate")] = ratio(t["run_wins"], t["run_reps"])
    ref["DL pressure rate (sourced, not changed)"] = ratio(t["rush_wins"], t["rush_reps"])
    t, n = pool(rs, "LB", ["fit_wins", "fit_reps", "cov_yards", "cov_snaps", "tackles", "missed"])
    new[("LB", "run_stop_win_rate")] = ratio(t["fit_wins"], t["fit_reps"])
    new[("LB", "yards_per_coverage_snap")] = ratio(t["cov_yards"], t["cov_snaps"])
    new[("LB", "missed_tackle_rate")] = ratio(t["missed"], t["tackles"] + t["missed"])
    for grp in ("CB", "S"):
        # what the plays on the ball are worth per coverage snap (the grade's event points: INT +5, PBU +2, PI -3, TD allowed -2)
        t, n = pool(rs, grp, ["ints", "pbu", "pi", "tds", "cov_snaps"])
        new[(grp, "event_points_per_cov_snap")] = ratio(5.0 * t["ints"] + 2.0 * t["pbu"] - 3.0 * t["pi"] - 2.0 * t["tds"], t["cov_snaps"])
    t, n = pool(rs, "CB", ["completions", "targets", "cov_yards", "cov_snaps", "support_wins", "support_reps"])
    new[("CB", "completion_pct_allowed")] = ratio(t["completions"], t["targets"])
    new[("CB", "yards_per_coverage_snap")] = ratio(t["cov_yards"], t["cov_snaps"])
    new[("CB", "wr_block_win_rate")] = ratio(t["support_wins"], t["support_reps"])
    t, n = pool(rs, "S", ["help_wins", "help_reps", "run_wins", "run_reps", "cov_yards", "cov_snaps", "tackles", "missed"])
    new[("S", "help_win_rate")] = ratio(t["help_wins"], t["help_reps"])
    new[("S", "run_stop_win_rate")] = ratio(t["run_wins"], t["run_reps"])
    new[("S", "yards_per_coverage_snap")] = ratio(t["cov_yards"], t["cov_snaps"])
    new[("S", "missed_tackle_rate")] = ratio(t["missed"], t["tackles"] + t["missed"])
    # the nickel and dime corners (NickelRole, slots CB3 / CB4, pooled)
    t, n = pool(rs, "NB", ["completions", "targets", "cov_yards", "cov_snaps", "cov_wins", "fit_wins", "fit_reps", "support_wins", "support_reps",
            "tackles", "missed", "blitz_reps", "blitz_wins", "ints", "pbu", "pi", "tds"])
    if n > 0:
        new[("NB", "yards_per_coverage_snap")] = ratio(t["cov_yards"], t["cov_snaps"])
        new[("NB", "completion_pct_allowed")] = ratio(t["completions"], t["targets"])
        new[("NB", "cov_win_rate")] = ratio(t["cov_wins"], t["cov_snaps"])
        new[("NB", "run_stop_win_rate")] = ratio(t["fit_wins"] + t["support_wins"], t["fit_reps"] + t["support_reps"])
        new[("NB", "missed_tackle_rate")] = ratio(t["missed"], t["tackles"] + t["missed"])
        new[("NB", "blitz_pressure_rate")] = ratio(t["blitz_wins"], t["blitz_reps"])
        new[("NB", "event_points_per_cov_snap")] = ratio(5.0 * t["ints"] + 2.0 * t["pbu"] - 3.0 * t["pi"] - 2.0 * t["tds"], t["cov_snaps"])
    # per-slot missed tackle rates (floored where the slot has few attempts)
    for (g, s), r in sorted(rs.items()):
        if g in ("LB", "S"):
            tk = float(r["tally"].get("tackles", 0.0))
            ms = float(r["tally"].get("missed", 0.0))
            rate = ratio(ms, tk + ms)
            if tk + ms < 150.0:
                rate = max(rate, 0.08)   # few attempts: do not trust the rate (the grade term is capped, but a floor keeps it sane)
            rate = max(rate, 0.01)
            new[(g, "missed_tackle_rate_" + s)] = rate
            ref[s + " attempts"] = tk + ms
            if g == "LB":
                # a linebacker's coverage load depends on his slot (the Mike is rarely targeted, the strong side backer often)
                cyds = float(r["tally"].get("cov_yards", 0.0))
                csn = float(r["tally"].get("cov_snaps", 0.0))
                new[("LB", "yards_per_coverage_snap_" + s)] = max(ratio(cyds, csn), 0.15)
                new[("LB", "run_stop_win_rate_" + s)] = ratio(float(r["tally"].get("fit_wins", 0.0)), float(r["tally"].get("fit_reps", 0.0)))

    print("%-4s %-34s %9s %9s" % ("pos", "stat", "old avg", "new avg"))
    for (pos, stat), v in new.items():
        e = base.get(pos, {}).get(stat)
        old = e.get("average") if isinstance(e, dict) else None
        print("%-4s %-34s %9s %9.3f" % (pos, stat, "-" if old is None else "%.3f" % old, v))
    print("\nfor reference (not written):")
    for k, v in ref.items():
        print("  %-52s %.3f" % (k, v))
    if not write:
        return
    for (pos, stat), v in new.items():
        if stat.startswith("run_stop_win_rate_") and stat not in base[pos]:
            base[pos][stat] = {"average": 0.4, "unit": "run reps the defender wins / run reps (model, this slot)",
                    "source": "model", "confidence": "model"}
        if stat.startswith("yards_per_coverage_snap_") and stat not in base[pos]:
            base[pos][stat] = {"average": 1.0, "elite": 0.4, "unit": "receiving yards allowed / coverage snap (lower is better; this slot)",
                    "source": "model", "confidence": "model"}
    if ("NB", "yards_per_coverage_snap") in new and "NB" not in base:
        # first measurement: the entries are created here (the averages are filled in below) with an elite set as the corners' and
        # safeties' entries set theirs (the elite / average ratio, or a fixed step for the rates)
        nb = {"confidence": "model"}
        def ent(unit, avg, elite=None):
            e = {"average": avg, "unit": unit, "source": "model: NickelRole (CB3 / CB4, pooled)", "confidence": "model"}
            if elite is not None:
                e["elite"] = round(elite, 3)
            return e
        y = new[("NB", "yards_per_coverage_snap")]
        nb["yards_per_coverage_snap"] = ent("yards allowed / coverage snap (lower is better)", y, y * float(base["CB"]["yards_per_coverage_snap"]["elite"]) / float(base["CB"]["yards_per_coverage_snap"]["average"]))
        c = new[("NB", "completion_pct_allowed")]
        nb["completion_pct_allowed"] = ent("completions / targets (lower is better)", c, c - (float(base["CB"]["completion_pct_allowed"]["average"]) - float(base["CB"]["completion_pct_allowed"]["elite"])))
        nb["cov_win_rate"] = ent("coverage reps won / coverage snaps", new[("NB", "cov_win_rate")])
        nb["run_stop_win_rate"] = ent("run reps won (blocks taken on in the box or a receiver's block) / those reps", new[("NB", "run_stop_win_rate")])
        m = new[("NB", "missed_tackle_rate")]
        nb["missed_tackle_rate"] = ent("missed tackles / tackle attempts (lower is better)", m, m * float(base["S"]["missed_tackle_rate"]["elite"]) / float(base["S"]["missed_tackle_rate"]["average"]))
        b = new[("NB", "blitz_pressure_rate")]
        nb["blitz_pressure_rate"] = ent("blitz reps won (a pressure) / blitz reps; elite = average + 0.15", b, b + 0.15)
        nb["event_points_per_cov_snap"] = ent("grade event points (INT +5, PBU +2, PI -3, TD allowed -2) / coverage snap; subtracted so an average defender nets zero", 0.0)
        base["NB"] = nb
    for pos in ("CB", "S"):
        if "event_points_per_cov_snap" not in base[pos]:
            base[pos]["event_points_per_cov_snap"] = {"average": 0.0, "unit": "grade event points (INT +5, PBU +2, PI -3, TD allowed -2) / coverage snap; subtracted so an average defender nets zero",
                    "source": "model", "confidence": "model"}
    note = sys.argv[sys.argv.index("--note") + 1] if "--note" in sys.argv else "over all six teams, 8 games per team per slot, no human choices"
    stamp = "re-measured " + datetime.date.today().isoformat() + " " + note
    for (pos, stat), v in new.items():
        e = base.get(pos, {}).get(stat)
        if not isinstance(e, dict) or e.get("confidence") != "model" or v != v:
            continue
        old = float(e["average"])
        e["average"] = round(v, 4) if stat == "event_points_per_cov_snap" else round(v, 3 if v < 1.0 else 2)
        if stat == "blitz_pressure_rate" and "elite" in e:
            e["elite"] = round(v + 0.15, 3)
        elif "elite" in e and old > 0:
            ratio_e = float(e["elite"]) / old
            if stat == "completion_pct_allowed":
                e["elite"] = round(max(v - (old - float(e["elite"])), 0.3), 3)
            else:
                e["elite"] = round(float(e["average"]) * ratio_e, 3 if v < 1.0 else 2)
        src = str(e.get("source", ""))
        e["source"] = (src.split(" | ")[0] + " | " + stamp) if src else stamp
    json.dump(base, open(BASE, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
    print("\nwritten to", BASE)


main()
