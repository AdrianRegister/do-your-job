# NFL league-wide benchmarks (regular seasons 2023-2025)

**Checked 2026-12-23.** Main column = mean of the 2023, 2024 and 2025 regular seasons, per team
per game unless noted. Sources:

- **nflverse** = computed from nflverse play-by-play (`pbp`, `pbp_participation`, `ftn_charting`,
  `rosters`, `stats_player_reg`) with [../scripts/nfl_bench.py](../scripts/nfl_bench.py).
- **ESPN** = mean of the 32 team rows on espn.com/nfl/stats/team pages (2024, 2025). Where ESPN
  and nflverse differ, the row says which one to use.
- Pro Football Reference refused automated fetches (HTTP 403), so it is not a source here.

Tolerance = how far the engine may sit from the value before it needs tuning. Re-run the script
each new season and update this file (see sources.md for the download commands).

## Offense — volume and efficiency

| Stat | NFL | 2023 / 2024 / 2025 | Tolerance | Source |
|---|---|---|---|---|
| Points / team / game | 22.6 | 21.8 / 22.9 / 23.0 | ±2 | nflverse (ESPN 2026 to date: 23.1) |
| Points / drive (offense) | 2.01 | 1.87 / 2.05 / 2.10 | ±0.2 | nflverse |
| Drives / team / game | 10.8 | 11.1 / 10.8 / 10.5 | ±1 | nflverse |
| Offensive plays / team / game (incl. sacks, kneels) | 62.4 | 63.3 / 62.4 / 61.5 | ±4 | nflverse |
| Yards / play | 5.32 | 5.24 / 5.41 / 5.31 | ±0.3 | nflverse |
| Total yards / team / game | 332 | 332 / 338 / 327 | ±25 | nflverse; ESPN 2026 to date 332 |
| First downs / team / game | 19.4 | 19.3 / 19.7 / 19.3 | ±2 | nflverse; ESPN 19.7 / 19.3 |
| Pass rate (dropbacks incl. scrambles and sacks / plays) | 60.6% | 61.2 / 60.4 / 60.2 | ±3 | nflverse |
| Early-down pass rate, neutral (downs 1-2, win prob 20-80%, not last 2 min of half) | 51.9% | 52.4 / 51.4 / 51.8 | ±4 | nflverse |

## Passing

| Stat | NFL | 2023 / 2024 / 2025 | Tolerance | Source |
|---|---|---|---|---|
| Completion % | 64.6% | 64.4 / 65.2 / 64.3 | ±2 | nflverse; ESPN 65.3 / 64.4 |
| Yards / attempt | 7.05 | 7.01 / 7.12 / 7.01 | ±0.4 | nflverse; ESPN 7.17 / 7.02 |
| Net yards / attempt (sacks included) | 6.10 | 6.03 / 6.18 / 6.09 | ±0.4 | nflverse |
| TD % of attempts | 4.4% | 4.1 / 4.5 / 4.7 | ±0.7 | nflverse |
| INT % of attempts | 2.2% | 2.35 / 2.17 / 2.18 | ±0.4 | nflverse |
| Sack % of (attempts + sacks) | 7.0% | 7.1 / 6.9 / 6.9 | ±1 | nflverse; ESPN 41 / 40 sacks a team a season |
| Pressure % of dropbacks (NGS `was_pressure`, scrambles excluded) | 29.3% | 28.5 / 30.1 / 29.3 | ±5 | nflverse participation (NGS). PFF's definition runs higher (~35%) |
| Blitz % (5+ pass rushers) | 26.3% | 25.3 / 26.8 / 26.8 | ±5 | nflverse (FTN charting) |
| aDOT (air yards per target) | 7.8 | 7.79 / 7.74 / 7.86 | ±0.8 | nflverse |
| YAC / completion | 5.2 | 5.22 / 5.30 / 5.14 | ±0.6 | nflverse |
| Time to throw | 2.65 s | 2.62 / 2.65 / 2.69 | ±0.15 | nflverse participation (NGS) |
| Scramble % of dropbacks | 5.2% | 5.0 / 5.3 / 5.5 | ±1.5 | nflverse |
| Scramble %, five most mobile starters (250+ dropbacks) | 9.3% | 8.7 / 9.7 / 9.5 | ±2.5 | nflverse |
| Yards / scramble | 7.5 | 7.16 / 7.85 / 7.48 | ±1.5 | nflverse |
| 20+ / 40+ yd completions, % of attempts | 8.9% / 1.37% | 20+: 9.0 / 8.9 / 8.9; 40+: 1.47 / 1.34 / 1.31 | ±1.5 / ±0.4 | nflverse |
| Catch rate WR / TE / RB | 62.6 / 71.6 / 78.1% | WR 62.7 / 63.2 / 62.0 | ±4 each | nflverse + rosters |
| Yards / target WR / TE / RB | 7.9 / 7.3 / 5.8 | WR 7.92 / 7.92 / 7.84 | ±0.8 each | nflverse + rosters |
| Passes defended / team / game | 4.3 | 4.42 / 4.20 / 4.33 | ±1 | nflverse `stats_player_reg` |
| Target share WR / TE / RB (FB counted as RB) | 59 / 23 / 18% | WR 59.7 / 60.1 / 58.0, TE 21.3 / 22.4 / 23.8 | ±5 each | nflverse + rosters |
| Drop % of targets (FTN definition) | 3.9% | 4.0 / 3.4 / 4.3 | ±1.5 | nflverse (FTN charting) |
| Passer rating (league) | 90.8 | 88.9 / 92.2 / 91.3 | ±5 | nflverse; ESPN 92.7 / 91.3 |

## Rushing

| Stat | NFL | 2023 / 2024 / 2025 | Tolerance | Source |
|---|---|---|---|---|
| Yards / carry, official (incl. scrambles, kneels) | 4.32 | 4.19 / 4.43 / 4.35 | ±0.3 | nflverse; ESPN 4.41 / 4.34 |
| Yards / carry, designed runs (no scrambles, kneels) | 4.24 | 4.13 / 4.32 / 4.27 | ±0.3 | nflverse |
| Yards / carry, RBs only | 4.28 | 4.14 / 4.35 / 4.34 | ±0.3 | nflverse |
| Stuffed (≤ 0 yds) % of designed runs | 18.5% | 19.0 / 18.6 / 18.0 | ±3 | nflverse |
| 10+ yard runs % | 10.3% | 10.2 / 10.6 / 10.0 | ±2 | nflverse |
| 20+ yard runs % | 2.2% | 2.2 / 2.2 / 2.2 | ±1 | nflverse |
| 40+ yard runs % (all carries incl. scrambles) | 0.48% | 0.38 / 0.51 / 0.55 | ±0.25 | nflverse |
| QB designed runs share of his plays — 5 most run-heavy starters (250+ dropbacks) | 11.4% | 10.9 / 13.5 / 9.7 | ±3 | nflverse |
| … same, median starting QB | 2.7% | 2.3 / 3.0 / 2.8 | ±1.5 | nflverse |
| QB sneak conversion at 1 yard to go (~250 a season) | 80.8% | 80.2 / 82.8 / 79.4 | ±7 | nflverse (FTN `is_qb_sneak`) |
| Yards before / after contact | — | — | — | not checked: PFR blocked; NGS or PFF articles needed |

## Situational and efficiency

| Stat | NFL | 2023 / 2024 / 2025 | Tolerance | Source |
|---|---|---|---|---|
| 3rd-down conversion | 39.3% | 38.8 / 39.7 / 39.5 | ±3 | nflverse; ESPN 39.8 / 39.5 |
| 4th-down conversion (go-for-its) | 54.5% | 51.6 / 56.7 / 55.2 | ±6 | nflverse; ESPN 56.6 / 55.6 |
| 4th-down attempts / team / game | 1.50 | 1.47 / 1.41 / 1.63 | ±0.5 | nflverse |
| Red-zone TD % (drives reaching the 20) | 56.6% | 55.1 / 57.6 / 57.3 | ±5 | nflverse |
| Two-point conversion | 47% | 55.1 / 40.7 / 46.1 | ±8 | nflverse (small samples, swings yearly) |
| Success rate (EPA > 0), all plays | 44.5% | 43.8 / 45.0 / 44.8 | ±3 | nflverse |
| Success rate dropbacks / designed runs | 45.8% / 42.6% | pass 45.1 / 46.4 / 45.8, run 41.6 / 42.9 / 43.3 | ±3 | nflverse |
| EPA / play | +0.007 | -0.016 / +0.020 / +0.017 | ±0.05 | nflverse |
| EPA / dropback, EPA / designed run | +0.029 / -0.027 | — | ±0.05 | nflverse |
| Explosive % of plays (10+ run or scramble, 20+ completion) | 9.7% | 9.6 / 9.8 / 9.6 | ±2 | nflverse |

## Turnovers and penalties

| Stat | NFL | 2023 / 2024 / 2025 | Tolerance | Source |
|---|---|---|---|---|
| Giveaways / team / game (scrimmage) | 1.17 | 1.28 / 1.14 / 1.10 | ±0.3 | nflverse |
| Fumbles / team / game (lost) | 0.95 (0.44) | lost 0.49 / 0.43 / 0.40 | ±0.15 | nflverse |
| Fumbles after a catch, % of completions (any recovery) | 1.0% | 1.15 / 0.96 / 0.89 | ±0.3 | nflverse |
| Fumbles lost after a catch, % of completions | 0.52% | 0.63 / 0.49 / 0.45 | ±0.25 | nflverse |
| Accepted penalties / team / game (yards) | 6.4 (51.7) | ESPN 6.44 (52.2) / 6.37 (51.2) | ±1.5 | **ESPN** (nflverse counts one penalty a play: 6.3 / 6.2) |
| False start / team / game | 1.20 | 1.14 / 1.24 / 1.21 | ±0.3 | nflverse |
| Offensive holding (accepted) / team / game | 1.15 | 1.02 / 1.23 / 1.19 | ±0.3 | nflverse |
| DPI / team / game (avg yards) | 0.51 (15.1) | 0.47 / 0.55 / 0.50 | ±0.15 | nflverse |
| OPI / team / game | 0.12 | 0.12 / 0.12 / 0.13 | ±0.06 | nflverse |
| Defensive holding / team / game | 0.32 | 0.32 / 0.31 / 0.32 | ±0.1 | nflverse |
| Def. offside + encroachment + neutral zone / team / game | 0.49 | 0.50 / 0.51 / 0.46 | ±0.15 | nflverse |
| Delay of game / team / game | 0.31 | 0.29 / 0.31 / 0.32 | ±0.1 | nflverse |
| Unnecessary roughness / team / game | 0.30 | 0.29 / 0.30 / 0.31 | ±0.1 | nflverse |

## Special teams

| Stat | NFL | 2023 / 2024 / 2025 | Tolerance | Source |
|---|---|---|---|---|
| FG % (all) | 85.2% | 85.9 / 84.0 / 85.6 | ±3 | nflverse; ESPN 84.0 / 85.5 |
| FG % 50+ yds | 69.1% | 68.7 / 69.9 / 68.8 | ±6 | nflverse; ESPN ~70 / 69 |
| FG attempts / team / season | 34.4 | ESPN 34.8 / 34.0 | ±5 | ESPN |
| Extra point % | 95.9% | 95.9 / 95.8 / 95.9 | ±2 | nflverse; ESPN 95.6 / 96.0 |
| Kickoff touchback % — **2025 rules (touchback to the 35)** | 21% | 2025 only | ±8 | nflverse. 2024 rules: 65%; old rules (2023): 74% |
| Kick return avg (2024-25 dynamic kickoff) | 26.8 | 27.5 / 25.9 | ±3 | nflverse; ESPN 27.7 / 26.0. 2023 (old rules) not comparable |
| Punt gross avg | 47.4 | 47.4 / 47.6 / 47.4 | ±2 | nflverse; ESPN 47.4 / 47.2 |
| Punt net avg | 42.8 | ESPN 43.0 / 42.6 | ±2 | **ESPN** (my nflverse calc gave 41.5: it charges blocks and touchbacks differently) |
| Punt return avg | 9.9 | 9.6 / 9.9 / 10.2 | ±2 | nflverse; ESPN 9.9 / 10.3 |
| Punts / team / game | 3.8 | 4.16 / 3.76 / 3.55 (falling) | ±0.7 | nflverse; ESPN 63.7 / 60.4 a season |
| Blocked FG + punts / team / season | 0.89 | 0.72 / 0.94 / 1.00 | ±0.5 | nflverse |

## Season leaders (17 games — multiply by 0.82 for this game's 14)

Leader / 10th place, from nflverse `stats_player_reg` (spot-checked: Barkley 2,005 rush yds,
Chase 1,708 rec yds, Burrow 4,918 pass yds in 2024; Watt 19 sacks in 2023).

| Stat | 2023 | 2024 | 2025 | Typical leader / 10th |
|---|---|---|---|---|
| Passing yards | 4,624 / 4,016 | 4,918 / 3,864 | 4,707 / 3,693 | 4,750 / 3,850 |
| Passing TD | 36 / 25 | 43 / 25 | 46 / 25 | 42 / 25 |
| Rushing yards | 1,459 / 1,012 | 2,005 / 1,122 | 1,621 / 1,140 | 1,700 / 1,090 |
| Receiving yards | 1,799 / 1,250 | 1,708 / 1,149 | 1,793 / 1,117 | 1,770 / 1,170 |
| Receptions | 135 / 103 | 127 / 100 | 129 / 88 | 130 / 97 |
| Sacks | 19 / 12.5 | 17.5 / 11 | 23 / 12 | 20 / 12 |
| Tackles (solo + assists) | 183 / 148 | 173 / 143 | 183 / 143 | 180 / 145 |
| Interceptions | 9 / 4 | 9 / 4 | 7 / 4 | 8 / 4 |

## Player-level baselines already in the repo

Grading baselines for positions (YPRR, catch rate, pressure rate, coverage yards…) live in
`data/baselines.json` with their own `source` and `confidence`. Read those instead of
duplicating them here; upgrade an `estimate` there to `sourced` when you confirm it.
