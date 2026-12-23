# NFL stats sources

Ordered by how useful each is for engine tuning. "Free" = readable without an account.

## ESPN — https://www.espn.com/nfl/stats (free; primary box-score reference)

Season leaders and team tables, 2004 to now, regular season and postseason.
Path segments follow `/_/view/<group>/stat/<stat>/table/<table>/sort/<column>/dir/desc`.

Player (`/nfl/stats/player/...`):
| Page | Path |
|---|---|
| Passing | `/nfl/stats/player` |
| Rushing | `/nfl/stats/player/_/view/offense/stat/rushing/table/rushing/sort/rushingYards/dir/desc` |
| Receiving | `/nfl/stats/player/_/view/offense/stat/receiving/table/receiving/sort/receivingYards/dir/desc` |
| Touchdowns | `/nfl/stats/player/_/view/scoring/table/scoring/sort/totalTouchdowns/dir/desc` |
| Tackles | `/nfl/stats/player/_/view/defense/table/defensive/sort/totalTackles/dir/desc` |
| Sacks | `/nfl/stats/player/_/view/defense/table/defensive/sort/sacks/dir/desc` |
| Interceptions | `/nfl/stats/player/_/view/defense/table/defensiveInterceptions/sort/interceptions/dir/desc` |
| Returns | `/nfl/stats/player/_/view/special/table/returning/sort/kickReturnYards/dir/desc` |
| Kicking | `/nfl/stats/player/_/view/special/stat/kicking/table/kicking/sort/fieldGoalsMade/dir/desc` |
| Punting | `/nfl/stats/player/_/view/special/stat/punting/table/punting/sort/grossAvgPuntYards/dir/desc` |

Team (`/nfl/stats/team/...`, per-game values for one team):
| Page | Path |
|---|---|
| Total yards | `/nfl/stats/team` |
| Off. passing / rushing / receiving | `/nfl/stats/team/_/view/offense/stat/passing/table/passing/sort/netPassingYardsPerGame/dir/desc` (swap `passing` for `rushing` + `rushingYardsPerGame`, `receiving` + `receivingYardsPerGame`) |
| Off. downs (1st downs, 3rd/4th conv., penalties) | `/nfl/stats/team/_/view/offense/stat/downs/table/miscellaneous/sort/firstDowns/dir/desc` |
| Def. yards allowed | `/nfl/stats/team/_/view/defense/table/passing/sort/netTotalYards/dir/desc` |
| Def. passing / receiving / downs | same as offense with `view/defense` |
| Turnovers | `/nfl/stats/team/_/view/turnovers` |
| ST returning / kicking / punting | `/nfl/stats/team/_/view/special/stat/returning/table/returning/sort/yardsPerKickReturn/dir/desc` (`kicking` + `fieldGoalPct`, `punting` + `grossAvgPuntYards`) |

League average = mean of the 32 team rows (ESPN has no league row).
Past seasons: append `/season/<year>/seasontype/2` (2 = regular season) to the sub-page paths
above. The bare `/nfl/stats/team` page 404s with that suffix and only serves the current season.
Checked 2026-12-23: ESPN's team averages match the nflverse figures to within ~0.1-0.5%.

## Pro Football Reference — https://www.pro-football-reference.com (free in a browser)

**Returns HTTP 403 to automated fetches (checked 2026-12-23, every page).** Don't fetch it;
use nflverse or ESPN instead, or ask the user to paste a table from their browser.

- `/years/<season>/` — team offense/defense with a **League Average** row.
- `/years/<season>/passing.htm`, `rushing.htm`, `receiving.htm`, `defense.htm`, `kicking.htm`,
  `punting.htm`, `returns.htm`, `scrimmage.htm`.
- `/years/<season>/opp.htm` — defense; `/years/<season>/penalties.htm` (team penalties).
- `/years/NFL/` — league averages by season (per-game totals, comp %, Y/A, sack %), good for
  era trends. Advanced: `/years/<season>/passing_advanced.htm` (air yards, pressures, drops),
  `rushing_advanced.htm` (yards before/after contact, broken tackles),
  `receiving_advanced.htm`, `defense_advanced.htm` (missed tackles, pressures, blitzes).
- PFR rate-limits scrapers: a handful of fetches per session is fine.

## NFL Next Gen Stats — https://nextgenstats.nfl.com (free; player-tracking)

- `/stats/passing` — time to throw, aDOT, CPOE, aggressiveness (% into tight windows),
  completed air yards. `/stats/rushing` — rush yards over expected, % vs 8+ defenders,
  efficiency. `/stats/receiving` — separation, cushion, YAC over expected.
- Pass-rush/pass-block win and pressure numbers appear in nfl.com NGS articles.
- Pages are JS-rendered; if a fetch returns no table, use nflverse `load_nextgen_stats`.

## nflverse / nflfastR — https://github.com/nflverse/nflverse-data/releases (free; raw data)

- `pbp` release: every play since 1999 with EPA, WPA, success, air yards, YAC, down,
  distance, field position, pass/rush, scramble, penalty fields. The way to compute any rate
  exactly (explosive, stuff, success, by-down pass rate, red-zone TD %, 4th-down go rate).
- Also `nextgen_stats`, `pfr_advstats`, `ftn_charting` (play-action, RPO, motion, blitz),
  `participation` (personnel, defenders in box, coverage type).
- Data dictionary: https://nflreadr.nflverse.com/articles/dictionary_pbp.html
- **Re-computing benchmarks.md** (no pandas needed; ~2 min for three seasons). Download into
  a new empty scratchpad folder `<dir>`, then run the skill's script:
  ```
  B=https://github.com/nflverse/nflverse-data/releases/download
  for y in 2023 2024 2025; do
    curl -sSfL -o <dir>/pbp_$y.csv.gz    $B/pbp/play_by_play_$y.csv.gz
    curl -sSfL -o <dir>/part_$y.csv      $B/pbp_participation/pbp_participation_$y.csv
    curl -sSfL -o <dir>/ftn_$y.csv       $B/ftn_charting/ftn_charting_$y.csv
    curl -sSfL -o <dir>/roster_$y.csv    $B/rosters/roster_$y.csv
    curl -sSfL -o <dir>/pstats_$y.csv    $B/stats_player/stats_player_reg_$y.csv
  done
  python -I .claude/skills/nfl-stats/scripts/nfl_bench.py <dir> 2023 2024 2025
  ```
  It prints every row of benchmarks.md per season plus the mean, and the top penalty types.
- Summaries without downloading: https://rbsdm.com/stats/stats/ (EPA/play, success rate,
  CPOE by team and QB).

## PFF — https://www.pff.com (mostly paid; grades and charting)

- Grades, pressures, run-block/pass-block win rates, missed tackles, coverage snaps, yards per
  coverage snap, yards per route run, drop rate. Most tables need PFF+.
- Free articles quote league averages and leaders (search "PFF yards per route run leaders",
  "PFF pressure rate allowed"). Name the article and season when citing.

## FTN Data / Football Outsiders DVOA — https://ftnfantasy.com/nfl/dvoa (partly free)

- DVOA, DAVE, adjusted line yards, adjusted sack rate, stuffed %, second-level and open-field
  yards, pressure rate. The source for this game's DVOA-style model (see `tools/dvoa_calibrate.gd`).

## TruMedia — https://trumedianetworks.com (team/media platform, no public stats pages)

- Used by NFL teams and broadcasters; its numbers reach the public through ESPN, The Athletic
  and team-site articles. Treat any TruMedia figure as "via <article>".

## Others worth knowing

- **ESPN analytics**: pass-rush win rate / run-stop win rate / pass-block win rate leaderboards
  (search "ESPN pass rush win rate <season>") — closest real analogue to this game's rep wins.
- **Sumer Sports** — https://sumersports.com — free advanced team and player tables.
- **Sharp Football Analysis** — https://www.sharpfootballanalysis.com/stats-nfl/ — explosive
  rates, early-down pass rate, personnel usage, situational tendencies.
- **Sports Info Solutions** — https://www.sportsinfosolutions.com — coverage scheme shares,
  blitz rates, broken/missed tackles (articles free, data paid).
- **NFL Football Operations** — https://operations.nfl.com — official rule changes and
  league-wide kickoff/penalty summaries.
- **nflpenalties.com** — https://www.nflpenalties.com — penalty counts and yards by type and team.
- **Spotrac / Over The Cap** — contracts and cap (career mode, not the engine).
