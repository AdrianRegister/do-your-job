---
name: nfl-stats
description: Real-NFL statistical reference (ESPN, Pro Football Reference, Next Gen Stats, PFF, nflverse, FTN/DVOA, TruMedia and others) for keeping this game's engine realistic. Use BEFORE and AFTER any change to the game engine or simulation — scripts/core/* (play_resolver, game_state, injury_model, stat_tracker, coordinator, play_result, team), scripts/roles/*, data/playbook.json, data/baselines.json, special teams, penalties, fumbles, scrambles, EPA/DVOA, career season sims — and whenever tuning a rate, adding a stat, setting a grading baseline, or asking "is this number realistic?".
---

# NFL stats: the real-world reference for the engine

The engine should produce league-wide numbers that look like the real NFL. This skill gives the
reference values, where to look them up, and the workflow for checking a change against them.

## When touching engine code — the workflow

1. **Name the numbers the change can move.** A tackle change moves yards/carry, missed tackles,
   YAC; a coverage change moves completion %, Y/A, INT rate, aDOT; a penalty change moves
   penalties a game and first downs. Write the list down before coding.
2. **Get the NFL value for each.** Start with [references/benchmarks.md](references/benchmarks.md)
   (2023-2025 means from nflverse play-by-play, cross-checked against ESPN). A stat that
   isn't there: look it up at a source in [references/sources.md](references/sources.md) or
   compute it with [scripts/nfl_bench.py](scripts/nfl_bench.py), and add the row. Prefer the
   last 3 full regular seasons averaged over one season.
3. **Measure the engine before the change** with the existing headless tools (all-AI games):
   - `godot --headless --path . --script res://tools/sim.gd` — the main league-wide table
     (yards/carry, comp %, Y/A, sack %, INT %, pass rate, yards/play, 3rd down, pts/drive,
     fumbles, holds, first downs, blitz rate, target mix) next to its `NFL` constant.
   - `tools/league_stats.gd -- <games per team>` — run/pass splits, explosives, stuffs.
   - Focused checks: `explosive_rate_check`, `success_rate_check`, `pressure_rate_check`,
     `pi_check`, `scramble_check`, `qb_run_check`, `st_rates`, `st_unit_measure`,
     `cb_calibration`, `target_diag`, `pd_rate_check`, `league_sim` (season leaders).
4. **Make the change, re-measure, compare.** Report a sim-vs-NFL table for every number in
   step 1, plus any big mover you did not expect. Use enough games for the rate (rare events
   such as fumbles, DPI or blocked kicks need hundreds of games).
5. **Judge with tolerances**, not exact matches (see the tolerance column in benchmarks.md).
   Out of range → tune or say so plainly; never silently accept a drift.
6. **Record what you used.** When a number goes into code or `data/baselines.json`, keep
   the `source` text and `confidence` honest: `sourced` only for a value read from a named
   source this session (name it and the season), `estimate` otherwise. Never overwrite `model`
   entries by hand — those come from `tools/baseline_measure.gd` + `tools/baseline_apply.py`.
   If the change is large, the model baselines need a re-measure (see the project memory).

## Game-specific conversions

- **Season length:** a career season is 14 games; the NFL plays 17. Scale season totals by
  14/17 ≈ 0.82 (leaders, team totals). Rates and per-game numbers need no scaling.
- **Per team vs per game:** NFL sites mix them (ESPN team pages are per game for one team;
  penalties are often quoted per game for both teams). State which one when comparing.
- **Definitions differ by site.** Pressure rate (NGS vs PFF), explosive play (10+ run / 20+ pass
  vs 12/16), success rate (EPA > 0 vs the 40/60/100% rule), sacks in rushing or passing
  yards (ESPN/NFL: sack yards come off passing; college: off rushing). Match the game's
  definition, which lives in the stat code (`scripts/core/stat_tracker.gd`, the check tools).
- **Era:** use 2022+ seasons. Kickoff numbers changed with the 2024 dynamic kickoff (and the
  2025 touchback move to the 35); older kick data is not a valid reference.

## Fetching

- Use the `web-fetch` agent (or WebFetch) for pages; give the full URL and ask for the exact
  numbers needed. ESPN tables fetch well. Pro Football Reference returns 403 to automated
  fetches; don't try it. NGS and PFF pages are often JavaScript-heavy or paywalled, so fall
  back to their articles or to nflverse.
- For computing rates yourself (success rate, explosive rate, stuff rate, by-down splits),
  the nflverse play-by-play CSV/parquet release files are the best source: download into the
  scratchpad, in its own directory, and read with `python -I`.
- Do not send project or user details to these sites. Quote figures, not whole tables.
