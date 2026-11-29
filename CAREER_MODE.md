# Career Mode: proposal

Status: DRAFT for your review. Nothing in this document is built yet.

Goal: take the player through a whole football career: create a player, combine, draft, practice squad, bench, role player, starter, playoffs, awards, retirement and possibly the Hall of Fame, inside a living league in which every other game is really simulated and every player's stats are tracked.

---

## 1. What you decided

| Topic | Decision |
|---|---|
| League data | Real rosters for all 32 teams in the end, but build a **minimal 8-team mini-league first** and fill in the other 24 teams into the same structure once everything works. |
| Mini-league | **AFC North + NFC East**: BAL, CIN, PIT, CLE (the "AFC") and PHI, DAL, NYG, WAS (the "NFC"). Two 4-team conferences. |
| Season | **14 games**, home and away against each of the 7 other teams, with a bye week. |
| Playoffs | 4 teams make it (top 2 per conference), then a **conference championship game** per conference and the **Super Bowl**. At 32 teams this becomes the real 14-team bracket. |
| Potential | Shown as a **letter grade**, exact value hidden. At creation **you choose the maximum potential**, so you can play a modest role player's career, not only a superstar's. |
| After the rookie deal | **Simple auto free agency** (a short summary screen, no negotiation). |
| Practice and install | **Menu choices only**: you choose a focus each week, the game simulates the outcome and its benefits and drawbacks. |
| Pre-draft control | **Light choices**: which combine drills to attend or skip, where to put effort. The draft itself is simulated. |
| Benched games | The game simulates in the background with a **live ticker**, and stops to put you in for **only your snaps**. |
| Deferred | Trades, draft pick ownership, contracts and injuries (the data model leaves hooks for them, section 12). |

Everything else below is my proposal. Things I assumed that you should confirm are collected in section 14.

---

## 2. What exists today and what career mode needs

**Already built** (so we reuse it):

- A full play-by-play engine: 36 offensive plays (15 runs, 22 passes), 22 defensive calls, formations, fronts, motion, shifts, personnel and packages, two coordinators per team, situational calling.
- A playable role for each of the eight position groups: **OL, TE, WR, RB, DL, LB, CB, S**. Each has pre-snap choices, reads, grades (compared with the baselines re-measured on 2026-11-24), stats and momentum.
- Substitution and fatigue (`Team.rotate_unit`), a garbage-time rule, a box score, per-player counting stats (`StatTracker`), an end-of-game recap.
- A balance toolbox in `tools/` (league sim vs NFL numbers, involvement check, animation audit, role checks, baselines).

**Missing** (what this proposal adds):

| Gap | Where it shows up |
|---|---|
| Only 6 teams, about 37 players each (offense 14, defense 13, bench 10); no 53-man roster, no practice squad, no depth chart. | Section 4 |
| Player stats are fixed; nothing grows, ages or retires. | Section 6 |
| No season: no schedule, standings, playoffs, or overtime (ties stand in the engine today). | Sections 9, 10 |
| Per-player tracking covers the box score only (tackles, sacks, PD, INT, passing, rushing, receiving). It does not cover **yards allowed in coverage, targets against, pressures or sacks allowed, run-block win rate, snaps or a per-game grade for every player**. | Section 8 |
| The user's player is always the human role; the rest of the league never plays without a human attached. | Section 7 |
| Game length is a constant (`QUARTER_SECONDS = 810`). Practice squad games need half length. | Section 7 |
| Kickers and punters are team-level abstractions, with no player objects. | Section 14 (assumption) |

---

## 3. Architecture overview

Career mode is a **separate layer on top of the existing engine**, not a rewrite. Quick Game (the current mode) stays exactly as it is.

```
scripts/career/
  career_state.gd        the save: league, season, user player, calendar position (a state machine)
  calendar.gd            phases and weeks (offseason, camp, weeks 1-15, playoffs, awards ...)
  league.gd              teams, conferences, schedule, standings, tiebreakers, playoff bracket
  roster.gd              53 + practice squad, depth chart, squad status, cuts, signings
  player_record.gd       a persistent player: identity, stats, potential, XP, accolades, history
  progression.gd         age curves, XP to stat growth, retirement
  scouting.gd            letter grades, combine results, draft stock
  draft.gd               class generation, order, AI picks, UDFA
  free_agency.gd         auto free agency after the rookie deal (hooks for the later contracts feature)
  practice.gd            weekly menu: focus options and their effects
  coach_eval.gd          how the coaches judge you: promotions, demotions, snap rules
  game_runner.gd         plays a game: auto-sim, stops for the user's snaps, half-length practice squad games
  ledger.gd              all-player stat tracking (observers)
  awards.gd              leaderboards, Pro Bowl, All-Pro, OPOY, DPOY, OROY, DROY, accolades, Hall of Fame
  save_load.gd           versioned JSON saves
scripts/ui/career/       screens (section 11)
data/career/             archetypes, drills, age curves, practice options, award rules, league structure,
                         real rosters (JSON), name lists
tools/                   league_sim.gd, career_smoke.gd, season_report.gd, and checks per phase
```

Principles (the same ones we used for the play-variety work):

1. **Everything data-driven** (JSON), so scaling from 8 to 32 teams, or adding a rule, is data and not code.
2. **Every phase is verified by headless tools** (a league sim with acceptance numbers), then you playtest between phases.
3. **The engine stays the single source of truth for football**; career mode only decides who is on the field, with which ratings, in which game, and records what happened.
4. **Determinism**: a season has a seed, so a bug can be replayed.

---

## 4. The league: teams, rosters, data

### 4.1 Structure (data-driven, scales to 32)

`data/career/league.json` describes conferences, divisions, teams, roster limits, schedule rule and playoff bracket. Two presets:

| | Mini-league (first) | Full league (later) |
|---|---|---|
| Teams | 8 (BAL, CIN, PIT, CLE | PHI, DAL, NYG, WAS) | 32 |
| Conferences / divisions | 2 conferences of 4 (they are the AFC North and the NFC East) | 2 conferences, 4 divisions each |
| Regular season | 14 games (everyone twice, home and away) + bye | 17 games, the real rotation formula |
| Playoffs | top 2 per conference: championship game, Super Bowl | 7 per conference, bye for the top seed: wild card, divisional, conference, Super Bowl |
| Roster | 53 active + 16 practice squad | same |
| Draft | 7 rounds x 8 = 56 picks + undrafted free agents | 7 rounds x 32 = 224 + UDFA |

### 4.2 Rosters

- **Real rosters.** Each team needs 53 active players with ratings and 16 practice squad players. The existing BAL, CIN, PIT and PHI rosters (about 37 players each) are completed with their real depth players; CLE, DAL, NYG and WAS are new. KC and NYJ stay in the data for the full league later.
- **Rating pipeline.** Ratings for real players cannot be copied from a source; they are *derived*: for each position group a documented formula turns public information (production, draft position, athletic measurables, snap counts, public rankings) into the engine's stat blocks (the groups in `data/teams.json` `stat_schema`: OL 7 stats, RB 6, WR 6, TE 7, DL 7, LB 9, DB 7, QB 4, FB 5). Every player gets a `confidence` tag ("sourced", "estimated") like the baselines file. This is the largest data task, so it is its own phase (section 13) and is done team by team.
- **Depth positions the engine needs**: TE2 and TE3, FB, CB3 and CB4 (nickel and dime), a rotation behind the line and the backers. Today those exist as "bench" entries; the roster adds proper positional depth.
- **Quarterbacks** are real players for the AI teams and are never played by the user. **Kickers and punters** stay team-level abstractions (section 14).

### 4.3 Roster rules

Active roster 53; practice squad 16 (the age or experience limits of the real rules come later). **Game-day active** is the full 53 minus a few inactives; for the engine, only the depth chart matters. Cut-downs happen after the preseason: every AI team trims to 53 + 16 by a fixed rule (keep the best by value at each position, respecting positional minimums), which also gives you your first squad status.

### 4.4 Talent flow (so the league does not slowly decay or inflate)

Each offseason: aging and progression for everyone, retirements, a rookie class drafted, undrafted free agents signed, cuts. The rookie class is generated so the **league's average rating per position stays stable across 20+ seasons** (an acceptance test, section 13). Prospects are fictional (the real draft classes are not part of the data); real rosters are the *starting* league, not the future one.

---

## 5. The player

### 5.1 Creation (screen 1)

You choose:

1. **Position group and slot**: OL (LT, LG, C, RG, RT), TE, WR, RB, DL (DE or DT), LB (outside or middle), CB, S (free or strong). Quarterbacks, kickers and punters are not available (the game is built around executing an assignment; see section 14).
2. **Archetype** (section 5.2): sets the starting stat template.
3. **Maximum potential**: a letter, A+ down to F (section 5.3).
4. Name, number, college, height and weight (these feed the combine).

The player starts at age 21 and about 55 to 70 overall depending on archetype, below a typical NFL starter, so the career has somewhere to go.

### 5.2 Archetypes (starting stats)

Each archetype is a stat template (a base level plus a shape) with a small pool of points you can add (about 8 points, capped per stat) before creation. Starting examples:

| Group | Archetypes |
|---|---|
| OL | Pass protector (anchor), Run mauler (gap), Athletic zone blocker, Balanced |
| TE | Receiving (move) TE, Inline blocker, Balanced |
| WR | Deep threat (speed), Route technician, Possession (hands), Physical blocker/slot |
| RB | Power back, Elusive back, Receiving back, All-purpose |
| DL | Speed rusher (edge), Power rusher, Run stuffer, Interior disruptor |
| LB | Run stuffer, Coverage backer, Blitzer, Balanced |
| CB | Man shutdown, Zone/ball hawk, Press physical |
| S | Free safety (range), Box safety (run support), Hybrid |

Templates reuse the engine's own stat names so that "what the archetype is good at" is exactly what the rep engine rewards.

### 5.3 Potential

- A **letter** A+ ... F maps to a **hidden ceiling** (the highest overall the player can reach) and a **hidden growth profile**: how fast he develops (early bloomer, steady, late bloomer) and how long his prime lasts.
- At creation you **choose the maximum**: the letter you pick caps both. An F or D player can be a long-career depth piece; an A is a future star who must also stay healthy and produce.
- The letter is what you see. The exact ceiling and curve stay hidden, and the scouting letter the AI teams see on prospects can be a little off (a "bust or steal" mechanic for AI prospects, and a small luck factor for you).
- Suggested caps (tuning later): A+ 97+, A 92 to 96, B 85 to 91, C 78 to 84, D 70 to 77, F under 70.

### 5.3a The persistent player record (for you and every AI player)

```
id, name, age, position, slot, archetype, height/weight, college
stats {the engine's stat block}      overall (position formula)       scheme_mastery (0 to 100)
potential {letter, ceiling, growth_profile}     xp_bank       fatigue/readiness (hooks)
squad_status (starter | role | backup | practice_squad | free_agent)
contract {years, level, team}   (placeholder: section 12)    injury {}   (placeholder: section 12)
career_stats {season: counting stats + grade summary}        accolades [ {season, award, team} ]
history (teams, seasons, draft info, status log)
```

`overall` is computed from the **same position weights the engine already uses** (`Team.W_OL_RUN`, `W_RECEIVER`, ...), so "who is better" in the depth chart and "who wins a rep" agree.

---

## 6. Progression

### 6.1 How stats grow

Stats change in two moments:

- **During the season and offseason through experience points (XP)**, spent on stats by your weekly focus (section 8).
- **At the end of each season through the "offseason step"**: a bulk update from the age curve and potential, plus the XP you banked.

For each stat the growth is roughly:

`delta = xp_allocated x growth_rate(age, profile) x headroom(stat, ceiling)`, where headroom falls to zero as the stat nears the ceiling implied by potential (diminishing returns).

- **XP sources**: practice choices (base), **game performance** (the per-game grade from the role code, which is normalised against the re-measured baselines so a grade of about 65 is average), and **experience** (snaps played: a starter gets more game XP than a practice squad player, but a practice squad player gets rep-heavy practice XP and half-length games to learn in). The more you play, the more you learn, with a cap.
- **Age curves per position group** (data file): growth until a position-specific peak (RB about 24 to 26, WR 25 to 28, OL 27 to 30, DL 26 to 29, LB 25 to 28, CB 24 to 27, S 26 to 29, TE 26 to 29) then decline; speed and elusiveness decline first, awareness and technique last.
- **Scheme mastery** is its own stat (section 8), not a rating.

### 6.2 Retirement

A yearly retirement chance from age, rating and role (a declining backup retires earlier; a starter plays on), with a forced end at a maximum age. When the user's player retires, the career ends with a summary and the Hall of Fame check (section 10).

### 6.3 AI progression

Every AI player is aged and progressed by the **same** function with an automatic focus, so the league evolves consistently and your development is judged against a moving league.

---

## 7. The calendar and the weekly loop

### 7.1 One year (mini-league)

| Phase | What happens |
|---|---|
| Season end review | Progression step, retirements, awards, accolades, contract expiry handling |
| Combine and draft (rookies only; in year 1 it is your own) | Sections 5, 9 |
| Free agency (auto) | Teams fill needs; expiring players are signed by the best-fit team |
| OTAs (3 practice blocks) | Learn the playbook, first depth chart |
| Training camp (4 blocks) | Bigger XP, battles for depth spots |
| Preseason (practice squad games for the bubble players) | Cut-downs to 53 + 16 and your squad status |
| Weeks 1 to 15 | 14 games + a bye; each week: practice, install, game |
| Playoffs | Conference championship, Super Bowl (section 9) |
| Awards | End-of-season ceremony |

### 7.2 A regular-season week

1. **Hub**: standings, last game, this week's opponent, your status and the coaches' note.
2. **Practice and install menu** (section 8): you assign your week's focus.
3. **Depth chart and game plan**: shown to you; the coaches set it (you do not control it).
4. **Game day**: whatever your status says (starter: the whole game; role player: your packages; backup: garbage-time or low-leverage snaps; practice squad: your half-length game).
5. **Post-game**: grade, XP, coaches' evaluation, news, stat leaders.
6. **League sim**: the other games of the week are played by the real engine in the background (section 7.4).

### 7.3 The game runner (engine integration)

`game_runner.gd` wraps the existing `GameState`:

- It builds each team's **game-day units from the depth chart**, not from the fixed starters (`Team.starters`, `bench`), and feeds the personnel and package logic and `rotate_unit` as today.
- **The user's player** is attached as the human role exactly like now. When he is on the field, the usual pre-snap screen appears. When he is not (bench, role player outside his packages, practice squad on a non-playing snap) the runner plays the snap automatically and **shows a ticker** (score, down and distance, a play line). It stops again when he is next on the field. You can speed up the ticker or open the sideline view.
- **Season context flags** extend the existing garbage-time rule so backups get snaps in the right low-leverage situations: a huge lead late (existing), **team clinched and resting starters**, **team eliminated** (give young players a look), and the preseason.
- **Half-length practice squad games**: the engine's `QUARTER_SECONDS` constant becomes a parameter (810 normal, 405 half length). Practice squad games use a lower-rated opponent unit and coordinators (section 7.5).
- **Overtime**: the engine has none today (ties stand). The regular season can keep ties; **playoff games need sudden-death overtime**, so a playoff overtime rule is an engine change (small).
- **Seeds**: each game gets a seed derived from the season seed and the game id.

### 7.4 The rest of the league

Every AI vs AI game is simulated by **the real engine, with no human role attached**, so the results are as accurate as Quick Game. Cost: the engine plays about 1 game per 1 to 1.5 seconds headless, so a week is about 4 games (5 s) in the mini-league and about 16 games (20 to 25 s) at 32 teams, and a full 32-team season (272 games) is about 6 minutes of simulation. The runner does it **in a background thread while you are on the hub or in your own game**, and a progress bar appears only if you reach the next screen first. A "sim to the end of the season" command exists for testing.

### 7.5 Practice squad games

- Each week your team's practice squad plays another team's practice squad in a **half-length game** (the same weekly opponent pairing as the main game).
- The opposing unit is built from that team's practice squad plus generated "scout team" players to fill positions, with coordinators rated lower (the competition is lower level).
- Only **your team's** practice squad games are simulated and tracked (the league's other practice squads are not). Practice squad stats do not count for league awards or leaderboards, but they give **experience XP** and feed the coaches' evaluation (at a lower weight than real games).

---

## 8. Weekly practice, install and game plan (menu choices only)

### 8.1 The choices

Each regular-season week gives you **3 practice blocks** (OTAs 3, training camp 4). For each block you pick one option. Every option has a benefit and a drawback.

| Option | Benefit | Drawback |
|---|---|---|
| **Technique work** (pick a stat cluster of your position, for example OL: pass sets / run blocking / hands and leverage) | Most XP, into the chosen stats | Fatigue; the other stats get nothing this block |
| **Film study: this week's opponent** | A rating bonus (about +1 to +2) in the rep against the opponent's top matchup, better read accuracy against their tendencies | Little XP |
| **Playbook install** | Raises **scheme mastery** (below), which lets you play more and avoids mental errors | Little XP; one of the few ways to earn coach trust early |
| **Conditioning** | Bigger stamina pool, slower fatigue through the game | Little XP |
| **Rest and recovery** | Start the game at full energy (readiness 100) | No XP |
| **Scout team reps** (extra work) | A lot of XP | More fatigue, less readiness (and the injury hook later) |
| **Study with a veteran** | Scheme mastery and a small boost to growth rate for rookies | Needs a vet at your position on the roster; little other XP |

### 8.2 What the choices change

- **XP bank**: spent on stats at the end of the week or the season (technique work targets stats directly; the others feed general experience).
- **Readiness** (starting energy in the game, 85 to 100): driven by fatigue from the week's choices; connects to the existing stamina model.
- **Scheme mastery 0 to 100**: low mastery = a rating penalty on your reps (up to about -4 at 0, vanishing at about 80) and more "busted assignments" (a failed rep text), high mastery = trust. A rookie starts low; it rises with install, study and snaps.
- **Opponent prep**: the film-study bonus, valid for one game.
- **Coach trust** (0 to 100): a hidden-ish value that rises with preparation and production, falls with busts and neglect, and feeds promotion decisions (section 9).

### 8.3 Game plan install

The weekly game plan is the **coordinators' choice** (the engine already has OC and DC play-calling with game-plan bonuses). Your "install" choice does not pick plays; it decides how well *you* know the plan this week. It is the mastery effect above.

### 8.4 Why menu-only

You chose menu choices only, so this is one screen per week with a few clicks, no new playable content. The mini-game route (playable practice reps with the existing rep engine) can be added later without changing the data model, because practice options already produce XP and effects through the same function.

---

## 9. Squad status and how you earn your way up

### 9.1 The tiers

| Tier | Meaning | Snaps (target) |
|---|---|---|
| **Starter** | Full-time at his depth slot | Whole game (about 90 to 100% of his unit's snaps) |
| **Role player** | A rotation player in packages: the typical WR2/3, CB3, S3, OL6 to 9, DL5 to 8 | About 20 to 65% of snaps, only in his packages (nickel, dime, 12 and 13 personnel, rotation by stamina) |
| **Backup / bench** | Active but not in the plan | A few snaps per game only in low-leverage situations: garbage time, a clinched team resting starters, an eliminated team looking at young players, the preseason |
| **Practice squad** | Not on the game-day roster | None in the main game; plays his own **half-length games** against other practice squads |

The tier names follow from snap share, which comes from the **depth chart plus the engine's real personnel and package usage**. Because the engine already uses nickel, dime, 12 and 13 personnel, a role player's snaps appear naturally, and the table of "which depth slot is a starter, a role player or a backup" is data (`data/career/roles.json`), for example WR1 a starter, WR2 and WR3 role players by snap share.

### 9.2 Starting status from the draft

| Draft result | Expected status |
|---|---|
| Round 1, especially top 10 | **Day-1 starter**, most of all on a team with a hole at your position |
| Rounds 2 to 3 | Starter or strong role player, depending on team need and your overall vs the depth chart |
| Rounds 4 to 5 | Role player or backup |
| Rounds 6 to 7 | Backup or practice squad |
| Undrafted | Practice squad, or cut and re-signed to another team's practice squad |

The rule is concrete: **a value score** (overall relative to the depth chart at your slot, draft capital, scheme mastery) is compared with thresholds per tier. A bad team with a weak depth chart gives the same player a higher status than a deep team.

### 9.3 Promotion and demotion (the coaches' evaluation)

Every week the coaches compute an **evaluation**:

`eval = 0.45 x (overall gap to the player ahead of you) + 0.25 x recent performance (last 4 grades vs the 65 baseline) + 0.15 x scheme mastery + 0.10 x coach trust + 0.05 x draft capital`

and move you up or down when it crosses a threshold (with **hysteresis** so nobody flips weekly, and a minimum number of weeks per tier).

- Practice squad to **active roster** (to backup) when the evaluation clears the threshold and the coaches have a roster spot, or you beat the player ahead of you.
- Backup to **role player** to **starter** on the same logic, with different thresholds.
- Demotions happen too (a starter who slumps, or a better player arriving by the draft).
- Roster moves are shown as news items ("The Ravens sign you from the practice squad"), and promotions are celebrated.

### 9.4 The practice squad path

1. Drafted late or undrafted: you start on the practice squad and play the half-length games.
2. Lower-level competition lets you get good grades and XP while your overall catches up.
3. The coaches promote you when the evaluation says so. You become a backup, then a role player, then a starter as your progression allows (section 6) and as vets age out.

---

## 10. Combine, draft, auto free agency

### 10.1 Combine (mini-version, screen 2)

- **Drills** (derived from your stats and body, plus noise): 40-yard dash, bench press (reps of 225), vertical jump, broad jump, 3-cone drill, short shuttle, and a **position drill** (OL kick-slide and mirror, WR gauntlet and routes, DB backpedal and W-drill, DL/LB bag and mirror, RB/TE hands and cuts).
- Each stat maps to a drill result by a formula (speed to the 40 and the shuttle, strength to the bench, explosiveness to the jumps, agility to the cone, technique stats to the position drill), compared with a **position percentile table** (data) to give a drill grade.
- An **athletic score** (like a relative athletic score) and a **combine grade** come out of it, and they move your **draft stock**.
- **Light choices**: you can **skip drills** (hiding a weakness is a red flag to scouts) and choose where to put effort (interviews that help how coaches see your mastery and character, a pro-day workout that re-runs one drill). The combine screen shows your results and the "risers and fallers" news.

### 10.2 Draft stock and the draft (screen 3)

- A **class** of fictional prospects is generated with a scouting letter and a hidden true value (scouts are sometimes wrong). The class size covers the league's real needs (about 120 for the mini-league, about 500 for 32 teams).
- **Draft stock** for you: scouted overall (with scouting noise), combine/athletic score, **potential letter** (the scouting view), and a position value factor (premium positions go earlier).
- **Order**: the reverse of the final standings (then the playoff results). In the mini-league, 7 rounds x 8 picks = 56.
- **AI picks**: a team picks by **best available** blended with **team need** (its depth chart at that position), with a little randomness.
- You watch the draft; your pick, your team and the round are announced. If you slide, you can become **undrafted** and sign as a free agent (practice squad).
- **Rookie contract** (placeholder): years and level by round, for the later contract system.

### 10.3 Auto free agency (section 12)

After the rookie contract, a short summary screen: the team re-signs you or lets you walk, and the best-fit team signs you based on rating, position and need. No negotiation. Draft picks and contracts proper arrive later.

---

## 11. The season, playoffs and awards

### 11.1 Schedule and standings

- **Mini-league**: a 14-game round robin, home and away against each of the other 7 teams, with a bye. A scheduler generates a valid season (every team has a bye once; home and away balance).
- **Standings** sort by win percentage, then head-to-head, conference record, point differential, then a coin flip (data-driven tiebreaker list, which grows for 32 teams: division record, strength of victory, etc.).
- **Full league** (later): the real 17-game formula (division games twice, rotating division matchups, one extra game).

### 11.2 Playoffs

- **Mini**: the top 2 in each conference make it. A **conference championship game** (the higher seed hosts) in each conference, then the **Super Bowl** at a neutral site. Sudden-death overtime in the playoffs.
- **Full**: the real 14-team bracket: 7 per conference, a bye for the top seed, wild card, divisional round, conference championships, Super Bowl.
- The bracket is a data structure (`rounds`, `seeds`, `hosting rule`), so scaling is data.
- Your team reaching the playoffs also changes your status flags (a clinched team can rest starters before the playoffs; an eliminated one plays its youth).

### 11.3 All-player stat tracking (needed for everything in this section)

The current tracker covers the box score. Awards need more, for **every player in every game**:

| Group | Added tracking |
|---|---|
| All | Snaps, per-game **grade** (the role grade functions, normalised against the baselines), team result |
| OL | Pressures, sacks and holds allowed, run-block win rate, pancakes |
| TE, WR, RB | Targets, catches, yards, YAC, drops/ints, run-block win rate; RB carries, broken tackles, explosive runs |
| DL | Pressures, sacks, tackles for loss, run stops, missed tackles |
| LB | Tackles, tackles for loss, coverage targets, yards and completions allowed, passes defended, interceptions, blitz results |
| CB, S | Targets, completions and **yards allowed in coverage**, passes defended, interceptions, missed tackles, deep-help results |

**How**: `ledger.gd` attaches a light **observer** (the existing role classes in a "recording only" mode: `record(ctx, res)` for each player on the field) to every game, human or not, and writes per-game lines and per-season totals. It costs a few dozen operations per player per snap, so the cost is small next to the engine's own work. (A prototype check will measure it.)

### 11.4 Leaderboards

Live league leaderboards by season: most interceptions, passes defended, fewest yards allowed in coverage (minimum targets), most sacks, tackles for loss, tackles, rushing and receiving yards, fewest pressures allowed (minimum snaps), run-block win rate, and so on. Position pages and a "players to watch" view.

### 11.5 End-of-season awards

Everything is computed from the season ledger, so the awards are consistent with what the league did.

| Award | Rule (data-driven weights) |
|---|---|
| **All-Pro 1st and 2nd team** | At each position slot (QB1, RB1, TE1, WR x3, OL x5 as 2 tackles / 2 guards / center, DL x4, LB x3, CB x3 including the nickel, S x2), the best by **season grade x snaps share**, with counting-stat bonuses and a team-success factor; 1st team = best, 2nd team = next best. K and P excluded for now. |
| **Pro Bowl** | Per conference: the top N at each position by the same score (the roster sizes grow with the league; for the mini-league N is small). Duplicates between the Pro Bowl and All-Pro are tracked. |
| **OPOY** | Highest offensive composite (production plus grade plus team success) among offensive players. |
| **DPOY** | Same for defense (grade, sacks and interceptions, coverage and run-stop results). |
| **OROY and DROY** | The best rookies (first season) by the same composites, minimum snaps. |

Candidates and the vote shares are shown (a "top 5" list per award), so you can see how close it was.

### 11.6 Accolades and Hall of Fame

- Every player (yours and the AI's) has an **accolades section**: each season's All-Pro, Pro Bowl, awards, championships, in his record, visible at any time on his card.
- **Retirement**: when a player retires, a **Hall of Fame score** is computed from awards (weighted: OPOY/DPOY, All-Pro, Pro Bowl), championships, longevity, peak ratings and career production relative to the league. Above a threshold he is **on the ballot five seasons after retirement** and inducted if the score clears the induction line. Your own player's career summary and induction (or not) are the finale.

---

## 12. Hooks for what is deferred

So that trades, contracts, draft picks and injuries can arrive later **without a data rewrite**:

| Later feature | Hook built now |
|---|---|
| **Contracts and free agency** | `player.contract {years, level, team}` exists; rookie contract length by round; expiry produces the "auto free agency" event, which is a function with one implementation today and the place the real feature plugs in. |
| **Draft picks and trades** | The draft order is built from a `picks[year][round] = owner` table (always the original team today); trades will move entries. |
| **Injuries** | `player.injury` and `is_available(player, week)` exist; the depth chart and the game runner already ask availability. The practice options already carry a fatigue and "risk" number that injuries will read. |
| **Roster complexity (waivers, cap)** | Roster moves go through `roster.gd` functions (sign, cut, promote, elevate), so more rules are added there. |

---

## 13. The user interface

A new **Career** entry on the main menu opens a separate set of screens (the current `main.gd` is a single large script; career screens get their own scenes so they do not bloat it). Screens:

1. **Create player** (position, slot, archetype, potential cap, details).
2. **Combine** (drills, skip or attend choices, results, risers and fallers).
3. **Draft** (the board, picks flowing, your selection).
4. **Hub** (calendar, status, standings, next game, news ticker, leaderboards link).
5. **Practice and install** (the weekly menu with benefit and drawback text).
6. **Depth chart and status** (read-only view of your position group and the coaches' note).
7. **Game day** (the existing game screen with the ticker and "your snaps" flow; half-length for practice squad games).
8. **League** (standings, schedule, leaderboards, player pages with accolades).
9. **Offseason** (progression results, retirements, awards ceremony, auto free agency).
10. **Career summary** (stats, awards, Hall of Fame).

Save and load: JSON files in `user://career/` with a version number; multiple slots; an autosave at each phase change. Size: about 1.5 KB per player record, so the mini-league (about 550 players) is about 1 MB plus history; 32 teams about 5 MB. Season history is stored as per-player season lines (no per-play data); full game logs only for the user's player.

---

## 14. Assumptions to confirm (please correct any)

1. **Playable positions**: OL, TE, WR, RB, DL, LB, CB, S. No QB, K or P (QBs stay AI players; K and P stay team-level in the engine, so they are not in awards).
2. **Quick Game stays** exactly as it is; career mode is a separate mode.
3. **Prospects and later rookies are fictional**; only the starting rosters are real.
4. **Role tiers follow snap share**, so WR2 and WR3 are role players (as you described), even though the engine's 11 personnel plays three receivers. The mapping is a data file we can edit.
5. **Practice squad games** exist only for your team, weekly, half length, against other practice squads; other teams' practice squads are not simulated.
6. **The coaches control the depth chart and game plan**; you influence them only through your play and weekly choices.
7. **Ties** stay in the regular season; playoffs get sudden-death overtime.
8. **Retirement and Hall of Fame** use my proposed score and thresholds (tunable data).
9. A career in the mini-league is about **12 to 15 seasons** (age 21 to 33-36).
10. The mini-league keeps **53 + 16 rosters** even with 8 teams (so the data structure is the one the full league uses).

---

## 15. Delivery plan (phases with a playtest between them)

Each phase ends with headless acceptance tools and a short playtest, like the play-variety phases.

| Phase | What | Size | Acceptance |
|---|---|---|---|
| **0. Foundations** | `career_state`, JSON save/load, `calendar` state machine, league config, `player_record`; make `QUARTER_SECONDS` a parameter; add playoff overtime to the engine. | M | Save/load round trip; a stub calendar advances through a year. |
| **1. League and data** | Roster schema (53 + 16, depth positions), depth chart and cut-down rule, the 8-team rosters (real data pipeline + generated depth), schedule and standings, game runner for AI games, **all-player ledger**. | L (the data is the long part) | Simulate full seasons headless: standings spread, league stat leaders in NFL-like ranges, game results consistent with Quick Game, ledger cost measured. |
| **2. Player and progression** | Creation (archetypes, potential), overall formulas, XP, age curves, retirement, AI progression. | M | Multi-season league sim: league talent stays stable for 20 seasons, ages and retirements look right, potential letters mean what they say. |
| **3. Combine, draft, free agency** | Prospect generation, combine drills and grades, draft stock, draft engine, UDFA, rookie status assignment, auto free agency. | M | Your draft slot follows your stats and combine; draft classes keep the league balanced; the status table (section 9.2) holds. |
| **4. Weekly loop and your games** | Practice and install menu, scheme mastery, readiness, coach evaluation, depth-chart-driven game units, "play only your snaps" game flow with ticker, half-length practice squad games, promotions. | L | A full career season for each tier (practice squad, backup, role player, starter) plays end to end; snap counts match the tier table; promotions happen at plausible times. |
| **5. Playoffs and awards** | Playoff brackets, seeds and tiebreakers, leaderboards, Pro Bowl and All-Pro, OPOY/DPOY/OROY/DROY, accolades, Hall of Fame, career summary. | M | Awards go to the players you would expect from the ledger (spot-checked against the stat leaders). |
| **6. Full league** | Fill in the other 24 teams' real rosters, the 17-game schedule, the 14-team playoff bracket, bigger draft. | L (data) | The same acceptance tools pass at 32 teams (runtime, stability). |
| **7. Later** | Trades, draft picks, contracts, injuries, plus any optional playable practice. | n/a | n/a |

Order matters: the **league and the ledger (phase 1) come before the player** so that awards and progression have an honest league to measure against, and the league can be tuned before you ever make a character.

---

## 15a. Phase 0 status: BUILT (2026-11-24)

Phase 0 laid the foundations; there are no career screens yet (the first screens come with Phase 2, player creation). Everything below is verified by `tools/career_check.gd` (61 checks, all pass) and `tools/engine_options_check.gd`.

**Engine changes** (all optional: `GameState.start(user, opp, playbook, options)`; with no options a game is exactly what it was):

| Option | What it does | Verified |
|---|---|---|
| `quarter_seconds` | Game length: 810 is a normal game, 405 a half-length (practice squad) game. | 50 games each: a half-length game plays 53% of the snaps. |
| `overtime` | Playoff rules: a tie after four quarters goes to **sudden-death overtime** (the first score wins: a touchdown ends it with no extra point, a field goal or safety ends it); a coin toss picks the first receiver, later periods alternate, after 4 scoreless periods a coin flip decides. The scoreboard shows "OT". | 150 playoff-rules games: 0 ties, 6 went to overtime (4.0%) and every one ended on a score; 150 regular-rules games: 7 ties (4.7%), so ties still stand in the regular season. |
| `seed` | A seeded game replays exactly (same plays, same score); the engine has no global randomness. | 3 seeds replayed identically, different seeds differ. |

Quick Game was re-run after the change (160 games: 4.31 ypc, 65.3% completion, 59.4% pass, 2.22 points per drive, 11 ties in 200 games; UI smoke test passes).

**New code** (`scripts/career/`):

| File | What it is |
|---|---|
| `league.gd` (`League`) | A league preset: conferences, divisions, roster limits, schedule rule, playoff bracket, validation, and `missing_rosters()`. Saved with the career (a copy), so editing the data file never changes a career in progress. |
| `career_calendar.gd` (`CareerCalendar`) | The calendar state machine: the intro (create player, combine, draft, signing), then every season as a flat list of steps (OTAs 3, camp 4, preseason, regular-season weeks, playoff rounds, awards; plus review, league draft and free agency from season 2). `advance()`, `block()` / `unblock()` (a step cannot be skipped by accident), `week()`, `describe()`, signals. |
| `player_record.gd` (`PlayerRecord`) | The persistent player: identity, the engine's stat block, hidden potential, xp bank, scheme mastery, coach trust, team and status, squad tier, contract and injury placeholders, draft info, career stats, accolades, history. Builds the engine's `Player`. |
| `career_potential.gd` (`CareerPotential`) | Potential letters (A+ to F): ceiling bands, growth rates, growth profiles (early, steady, late bloomer), scouting noise. |
| `career_state.gd` (`CareerState`) | The whole career as one saveable unit: league, calendar, players, a seeded random generator whose state is saved, the log, and empty `rosters` / `standings` for Phase 1. |
| `career_save.gd` (`CareerSave`) | Save and load: JSON files in `user://career/<slot>.json`, atomic writes (temp file, previous save kept as `.bak`), a checksum, fallback to the backup when the main file is damaged, refusal of a newer version, version migrations (`register_migration`), slot listing. |
| `career_json.gd` (`CareerJson`) | JSON helpers (whole numbers back to ints, a canonical text for comparing, big integers as text). |

**Data** (`data/career/`): `league.json` (all 32 franchises, the **mini** preset: AFC North + NFC East, 14 games in 15 weeks, top 2 per conference, conference championship then Super Bowl; and the **full** preset: 4 divisions per conference, 17 games in 18 weeks, 7 seeds per conference, wild card, divisional, conference, Super Bowl), `potential.json`, `calendar.json`.

**Acceptance results:**

- Both presets validate; the mini-league has 8 teams in 2 conferences of 4; rosters are still missing for CLE, DAL, NYG and WAS (Phase 1, as planned).
- A calendar walked through the intro and three seasons has the right phases in the right order, 15 regular-season weeks and 2 playoff rounds per mini-league season (18 weeks and 4 rounds at 32 teams), the season counter moves at the end of each season, and a blocked calendar does not move.
- A career saved in season 2, week 6 loads back **identical in every field**, its random generator continues identically, and after 40 more steps the loaded and the unbroken career are still identical.
- A truncated or edited save falls back to the backup; with no good copy the load fails with a message; a newer version is refused; an older version without a migration is refused and one with a migration loads; slot names cannot escape the folder.
- Size: about 0.9 KB per player with three seasons of stats (the proposal assumed 1.5 KB); a 600-player league saves to 530 KB and loads in about 150 ms.

**Adjusted from the proposal:** scouting noise was lowered so a scout is right about two times in three (a first version made him right only 37% of the time).

---

## 15b. Phase 1 status: BUILT (2026-11-24)

League and data: real rosters for the 8 mini-league teams, depth charts, an engine-team builder, schedule, standings, an AI game runner and the all-player ledger. No screens yet.

**Data** (`data/career/`): `source/depth_charts_2026-11-24.txt` (ESPN depth charts: names, positions, depth order only), `source/player_notes.json` (190 hand estimates of overall, age, mobility, position), `rosters/{BAL,CIN,PIT,PHI,CLE,DAL,NYG,WAS}.json` (53 active + 16 practice squad each), built by `tools/build_rosters.py`. Every player has a confidence tag: **existing** (the game already had his stat block, kept), **estimated** (block generated from the position's shape and a target overall), **generated** (fictional filler body for a position the real chart did not fill: fullback, depth, practice squad). About 15 players per team are existing/generated; the rest estimated.

**Known limits (be aware):** ratings, ages and jersey numbers of most real players are my estimates, not real data; coordinator names are real (2026 pages) but their ratings are estimates; injury tags (e.g. Jalen Hurts on IR, so Joe Milton starts at PHI) are kept but ignored for now; 3-4 teams are mapped onto the engine's 4-3 slots (edge rushers become defensive ends, so some linebackers play out of position); special teams are not modeled.

**Code** (`scripts/career/`): `depth_rules.gd` (slot specs, out-of-position penalties, per-position overall from the engine's stat weights, positional minimums), `team_roster.gd` (loads a roster into `PlayerRecord`s, `auto_depth()` fills the 27 engine slots natural-position first, `build_engine_team()`, `cut_down()` to 53 + 16 keeping positional minimums), `league_schedule.gd` (double round robin, 15 weeks, one bye each via a split round, hill-climbed so nobody has 3 home or away games in a row or a back-to-back rematch), `standings.gd` (tiebreakers: head to head, conference record, point difference, points scored, seeded coin; seeds), `game_ledger.gd` and `game_runner.gd` (plays one AI game; every player's snaps, rep results by role, pressures, coverage targets plus box score). Small changes elsewhere: `GameState.observer` hook (empty in Quick Game), `Player.uid`, `PlayerRecord.detail`.

**Acceptance (tools `roster_check`, `standings_check`, `league_sim`):** 6,116 roster checks and 25 schedule/standings checks pass (all 8 teams 53+16, positional minimums, unique numbers and names, complete stat blocks, valid depth charts, engine teams build, same seed replays the same game, 40 schedules valid and deterministic with 0 awkward spots). Four full seasons (224 games plus playoffs, 192 checks) pass: every team plays 14, wins equal losses, ledger passing yards, carries and receptions match the box scores, no impossible snap counts.

| League number (224 games) | Phase 1 | Quick Game |
|---|---|---|
| points per team | 23.5 | about 22 |
| yards per carry | 4.65 | 4.3 |
| completion % | 65.9 | 65 |
| yards per attempt | 7.69 | 7.4 |
| pass rate | 58.9% | 59% |
| sack rate / interception rate | 6.3% / 2.4% | about 6.5% / 2.2% |

Average wins per season range from 4.5 (BAL) to 8.8 (PHI); a season's best-to-worst gap was 2 to 10 wins. **Cost:** about 740 ms per game, the ledger adds 5%; a 56-game mini-league season takes about 45 s, a 272-game 32-team season would take about 3.4 minutes (background thread).

**Decided:** (1) regular-season **ties are 11%** of games (25 of 224); the engine has no regular-season overtime. **You chose to keep ties** (playoffs keep sudden death). (2) Offense runs slightly hot (4.65 ypc, 23.5 points) and top passers reach 5,000 yards in 14 games; these eight teams are better than the Quick Game's league average and ratings are estimates, so a league-wide re-calibration should wait for the full 32 teams.

---

## 15c. Phase 2 status: BUILT (2026-11-24)

Player creation, archetypes, potential, progression, retirement, AI progression and a yearly rookie class that keeps the league steady. One screen exists: **create your player** (main menu, "Career mode: create a player (early preview)"); it starts a mini-league career and saves it to `user://career/career_1.json`. There is no combine or draft yet (Phase 3), so the saved career holds only your player.

**Data** (`data/career/`): `archetypes.json` (8 playable positions, 3-4 archetypes each, base 60 + a shape per stat; 8 free points, at most +5 per stat), `progression.json` (growth share by age, per-position decline age and rate, physical/technique/mental stat classes, experience factor, retirement table, rookie letter weights), `names.json` (209 first and 285 last names for fictional prospects). Built by `tools/build_career_data.py`.

**Code** (`scripts/career/`): `career_progression.gd` (offseason step, retirement chance, experience factor, potential for existing players), `player_factory.gd` (creation rules and validation, archetype stat blocks, AI prospects, names, jersey numbers), `talent_flow.gd` (a yearly league cycle: progress everyone, retire, refill with a rookie class, cut to 53 + 16). UI: `scripts/ui/career_create.gd`. `CareerState` gained `id_seq` and `new_player_id()`; `PlayerRecord.detail` is saved; `DepthRules.kind_for_detail()`.

**How progression works:** a young player closes a share of the gap to his hidden ceiling each offseason (24% at 21 down to 1% at 33), multiplied by his letter's growth rate, his growth profile (early/steady/late bloomer) and the experience he banked (a full season is the baseline; nothing banked is 25% slower), plus a little luck. From a position's decline age (RB 27, CB 28, WR/DL/LB/S 29, TE 30, OL 31, QB 33) he loses 1.2 to 1.9 points a year, more each year, speed and strength first and awareness last. Retirement chance rises from age 31 and is higher for weak players and early for running backs. Experience banking by practice and games arrives with Phase 4 (the AI banks a fixed amount by depth-chart tier).

**Acceptance (`tools/talent_check.gd`, `tools/career_create_check.gd`):**

- **Archetypes** start at 59.7 to 65.7 overall (the proposal said about 55 to 70); the creation rules (8-point pool, 5 per stat, no quarterbacks, a name and a number) are enforced; a created F-potential player starts under his ceiling.
- **What the letters mean** (300 created receivers each, a full experience bank): the mean peak overall is A+ 94.8, A 91.9, B+ 88.0, B 83.9, C+ 79.9, C 76.2, D+ 72.7, D 69.6, F 63.7, each just under or inside its ceiling band, and the letters rank in order. Peak age is 28 for a steady player, 27 for an early and 29 to 30 for a late bloomer.
- **League talent over 20 and 30 seasons** (two seeds): the starters' average level goes from 79.6 to 80.5 (seed 1) and 80.4 (seed 2); individual position groups swing by up to 8 points with the age of the starting cohort (only 8 to 24 starters per group in an 8-team league); every team stays at 53 + 16 with a valid depth chart; average retirement age is QB 36, OL 34, DL 33, S 33, WR 33, TE 33, LB 32, CB 32, RB 31.
- Phase 0 to 1 checks still pass (61 career checks, 6,116 roster checks, 25 standings checks, UI smoke test); Quick Game is unchanged.

**Limits:** the rookie class is a plain automatic refill (Phase 3 replaces it with the real draft but keeps the generator); in-season growth from practice and game grades is not built; the user's player has no team yet; the screen is functional but unpolished.

---

## 15d. Phase 3 status: BUILT (2026-11-24)

The intro of a career now runs end to end: **create your player, run the combine, get drafted (or go undrafted), sign your rookie contract.** After the draft the career is saved with your player on a real team. Screens: the create screen continues into the **combine screen** (skip drills, extra effort, results with percentiles, projection, risers and fallers) and the **draft screen** (the 56 picks revealed one by one, your pick highlighted, a summary with team, squad status, contract and number).

**Data:** `data/career/combine.json` (per-position tables for height, weight and six drills, trait mappings from the engine's stats, stock weights, position values), built by `tools/build_combine_data.py`.

**Code** (`scripts/career/`): `combine.gd` (drills from stats, body and luck; percentiles; athletic score and grade; skipping, interviews, pro-day; draft stock), `draft_engine.gd` (a 120-prospect class by position need, order weakest team first, 7 rounds, AI picks by stock + team need + luck, projection text, undrafted handling), `rookie_status.gd` (the section 9.2 table as a rule: gap to the weakest starter plus draft capital gives starter, role, backup or practice squad; rookie contract placeholder; roster finalizing), `auto_free_agency.gd` (re-sign or sign elsewhere, no negotiation), `career_setup.gd` (loads the league into a career, prepares the draft, runs the user's combine and the draft). UI: `scripts/ui/career_intro.gd`. `TeamRoster` now saves (and has `pinned` depth slots, used so a drafted starter really starts), `CareerState` keeps rosters and the draft, `PlayerRecord.combine`. Stored decimals go through `CareerJson.q()`, because Godot's JSON does not round-trip arbitrary doubles exactly (a career after the draft now saves and loads identically).

**Acceptance (`tools/draft_check.gd`, 72 careers, plus `career_create_check` driving the real screens):**

- **Draft slot follows quality:** average pick by potential letter: A+ 7, A 12, B+ 13, B 17, C+ 15, C 20, D+ 41, D 35, F 57; 8 of 72 users went undrafted (all low letters).
- **The status table holds:** round 1: 55% starter, 37% role player, 8% backup; round 2: 20/45/35% backup; round 3: mostly backup; round 4: 76% backup; round 5: 32% practice squad; round 7: 60% practice squad, none a starter.
- **Combine moves stock:** attending everything vs skipping all athletic drills: grade 51.6 vs 33.1, stock 67.9 vs 65.1; a deep-threat receiver runs a 4.33 forty, a possession receiver 4.60.
- **Rosters stay valid:** every team is 53 + 16 with a valid depth chart after every draft; every pick is on his team; the user always ends on a team with a rookie contract; undrafted users start on the practice squad.
- **Auto free agency:** 40 resolutions of one contract: 12 re-signed, 28 moved; a mover joins another team, leaves the old roster, rosters stay 53 + 16.
- Earlier checks still pass (career 61, roster 6,116, standings 25, talent 51, UI smoke), Quick Game unchanged.

**Limits:** the league's own yearly rookie class still uses Phase 2's automatic refill (the draft engine is ready to replace it with the real order from standings); the user does not pick a team or see other prospects' combine pages; the draft order in the first year is by team rating (no previous season); AI undrafted players are not signed; one intermittent failure appeared once in a windowed run of the screen check and did not repeat in 17 further runs.

---

## 15e. Phase 4 status: BUILT (2026-11-24)

The weekly loop works end to end for one season: OTAs (3 blocks), camp (4), cut-down day, then 15 regular-season weeks, each with 3 practice blocks, your game (you play your snaps, or the bot does), the rest of the league's games, and the coaches' evaluation. The season ends at the playoffs (Phase 5). New screens: the **career hub** (calendar, status, standings, news, the one thing to do now) and the career game flow through the existing game screen. "Continue career" on the main menu resumes the saved career.

**What you can do each block** (`data/career/practice.json`): technique work (a cluster of your position's stats), film study (a bonus for this week's opponent), playbook install (scheme mastery), conditioning (slower fatigue), rest, scout team reps (most experience, tiring), study with a veteran. They feed an experience bank, scheme mastery, coach trust, and fatigue (game-day readiness 85 to 100). Low mastery costs your reps up to 4 rating points (none at 80+).

**Code** (`scripts/career/`): `practice.gd`, `coach_eval.gd` (the section 9.3 formula; promotion and demotion with hysteresis and a 3-week minimum; moves you between practice squad, backup, role player and starter and changes the roster and depth chart), `scout_team.gd` (a practice squad as a team, with generated players for missing positions, for the half-length games), `career_season.gd` (schedule, standings, weekly flow, the user's game builder, a bot that plays your snaps). UI: `scripts/ui/career_hub.gd`; `main.gd` gained `start_career_game` and a ticker speed (the snaps that play themselves run at 0.7, 0.3 or 0.06 seconds).

**Engine changes (Quick Game unchanged, re-checked):** a career player is followed between slots (`PlayerRole.sync_slot`), the human marker only applies while he is on the field, `GameState.user_bonus` moves his own reps, career teams bring substitutes in the coaches' depth order (`Team.depth_ordered`), a snap counts only when his slot is in the personnel or package on the field (`strict_snaps`, career only), conditioning slows drain.

**Also fixed this session (your report): a pass defensed was credited to the covering defender on any incomplete throw, even when the receiver beat him and the QB missed.** Now only a defender who won his rep (or the second man who did) gets the breakup; otherwise the text says the pass was off target. Over 60 games: 959 incomplete throws to a target, 481 credited, 478 QB misses, none credited to a defender who lost the rep (`tools/pbu_check.gd`). Breakups are worth 1.5 grade points for CB, S and LB, so their grades come out a little lower; the baselines have not been re-measured.

**Acceptance (`tools/season_check.gd`, `career_hub_check.gd`):**

- **Snap share of your unit by squad tier** (6 games each, 8 positions): starters OL 100%, CB 98, S 99, LB 91, TE 76, DL 75, WR 74, RB 61. Role players: CB 65%, RB 33, DL 29, TE 27, LB 14, WR 14, S 3, OL 2 (OL and S have no package slots in this engine). Backups: 0 to 4% (a few snaps, as the table says). Practice squad: 72 to 100% of the half-length game.
- **Four full seasons** (WR potential A, CB B, OL C, LB F; the whole league simulated): every team plays 14 games, standings valid, saves load identically, the season ends at the playoffs. Promotions happened plausibly: the A-potential WR went role player to starter in week 15; the B CB started as a first-round starter on paper, was set to backup at cut-down and earned a role in week 5; the C OL stayed a backup; the undrafted F LB was signed from the practice squad at cut-down.
- The hub was driven through the real UI (OTAs, camp, cut-down, a game played through the game screen, a simmed week, save and resume).
- Earlier checks all still pass (61 career, 6,116 roster, 25 standings, 968 draft, 18 create, UI smoke) and Quick Game's league numbers are unchanged (4.31 ypc, 64.9% completion).

**Honest limits and what to decide:**

- **Backups and role players barely play.** The engine only rotates by fatigue, so a backup gets 0 to 4% of snaps and an OL or safety role player almost nothing. The undrafted LB in the test played no snap all season. That is faithful to the tier table but a thin game. Options: more garbage-time and low-leverage snaps for backups (the table already lists them), or let tiers promote you faster. This is the main thing to decide.
- Mastery climbs quickly with install blocks (about 98 by week 15 in the test); the curve is untuned.
- First-year only: progression, retirements and the next season's loop come with Phase 5 and the full cycle. Scheme "busted assignments" are not built (mastery acts as a rating penalty only). The league's games run on the main thread with a short "simulating" pause (about 3 seconds a week), not a background thread.

---

## 15f. Phase 4 follow-up (2026-11-24): miss reasons, bench snaps, simulated careers

- **Pass defensed credit (adjusted after seven 8-season careers):** safeties were collecting 17 to 29 passes defensed a season because a deep-help defender who merely won his rep was credited on every QB miss. The second man (help or hook defender) now gets the breakup only when he clearly won his own rep; the covering defender is unchanged.
- **Miss reasons:** an incomplete pass nobody broke up now carries a reason: hurried (pressure), dropped, overthrown, underthrown or wide. Text, box score (QB inaccurate throws, receiver drops), the ledger and the CB, LB and S recaps use it (60 games: wide 119, overthrown 125, underthrown 91, hurried 96, dropped 53).
- **Bench snaps (career teams only; Quick Game unchanged):** a team that is ahead by two scores or more (and a team three scores down in the second half) rests starters; never in the first quarter, in a close game (a score or less), in overtime, or in the last two minutes of a half that is not decided, and new substitutes only enter on 2nd to 4th down (they stay in through a 1st down until the game tightens). Role players are the first man off the bench, backups the second (third on the line).
- **Measured over a 14-game season, share of his unit's snaps:** role players OL 9%, WR 17, S 20, LB 25, TE 25, RB 34, DL 37, CB 64; backups OL 8%, WR 7, RB 5, LB 5, CB 10, S 10, TE 1 to 26 and DL 24 to 33 depending on the team. Misses: OL role players stay under 15% (a lineman only comes in during blowouts); TE and DL backups vary a lot between teams and seeds.
- **Season-to-season cycle** (`career_offseason.gd`): progression with the player's own banked experience and trained stats, retirement, rookie refill, contract expiry and auto free agency; a player the team cuts signs with the team that needs him. `tools/career_sim.gd` runs a whole career up to each season's playoffs and prints the player's stats; five 8-season careers were run (B RB, A+ WR, D DL, F CB, C LB).

---

## 15g. Phase 5 status: BUILT (2026-11-24)

A career now runs season after season: regular season, **playoffs**, **awards**, offseason (progression, retirements, rookies, free agency), the next season. The player's accolades and a career summary with a **Hall of Fame** verdict are kept. The career hub shows each step; "League leaders" and "Career summary" buttons are always available.

**Playoffs** (`career_playoffs.gd`): the top two teams of each conference by the standings; a conference championship in each (the higher seed hosts), then the Super Bowl; sudden-death overtime; one calendar step per round. You play your game when your team is in it and you are on the active roster (practice squad players do not play in the playoffs); the rest of the round is simulated. Playoff stats go into a separate playoff ledger.

**Awards** (`career_awards.gd`, `data/career/awards.json`), all from the season ledger: every eligible player (enough of his team's snaps) gets a position composite of weighted metrics (z-scores among his position's eligible players, capped at 3, plus a small team-success term). **All-Pro** first and second team (QB1, RB1, TE1, WR3, OL5, DL4, LB3, CB3, S2), **Pro Bowl** per conference, **OPOY**, **DPOY**, **OROY**, **DROY** (a position's composite is standardized for the size of its group before the position weight, so a big position does not win just by being big). Every award keeps its top five candidates with vote shares. Winners get an accolade on their record; the champions' players get "Super Bowl champion"; every player gets a compact season line on his record.

**Hall of Fame** (`hall_of_fame.gd`): points for OPOY and DPOY (12), All-Pro first (6) and second (3) team, Pro Bowl (2), championships (3), rookie awards (2), seasons beyond 7, and peak overall above 85; the line is 55. Retired players are voted on five seasons after they retire. Your own player gets the score and the verdict (Hall of Famer, on the bubble, not a Hall of Famer) at once.

**Acceptance:** `tools/awards_check.gd` (3 seasons, 340 checks): seeds follow the standings, the higher seed hosts, the Super Bowl is between the two conference champions, every playoff game has a winner, all-pro and Pro Bowl lists have the right sizes and positions with nobody on both all-pro teams, the OPOY and DPOY are among the top 3 producers at their position, vote shares add up, accolades are on the records, the champions carry the title, history and a save round trip are identical. `tools/postseason_ui_check.gd`: the hub is driven through playoffs, awards, season review, the league draft and free agency into season 2. `tools/league_history.gd`: 14 seasons of the whole league. The first run showed three problems that were fixed: too many Hall of Famers at a line of 28 (10 inducted in 3 years, 54 players above the line), a DPOY that was always a lineman, and a rookie award almost never given. After the changes, over 10 seasons: OPOY went to 7 different players (QB, RB and WR), DPOY to 8 (CB, S, DL), and about 6 players cleared the Hall of Fame line.

**Limits and open points:** rookie awards are given in only about one season in three (too few rookies play a meaningful share in an 8-team league; 32 teams will fix that); the Hall of Fame line and award weights are tuned on one league history; only one conference bracket exists (the 14-team playoff comes with the full league); the user's own Hall of Fame vote is a projection, not a vote five seasons later; an age-25 retirement of an 82-overall back appeared once in the RB archetype test (the chance is 0.2% on paper) and has not been investigated.

---

## 15h. Player stats table (2026-11-24)

The career hub has a **Player stats** button (any time outside a game). It opens a table in the style of the usual league stats pages: rank (ties share a rank), name and team, position, games, and the stat columns grouped under headings. Five categories: **Defense** (tackles, sacks, tackles for loss, passes defensed, interceptions, fumbles, coverage targets and yards, pressures), **Passing**, **Rushing**, **Receiving**, **Blocking** (pass-protection and run-block reps and win rates, pressures allowed). Click any column to sort by it (again to reverse); filter by position, team, conference, minimum games and a name search; pick the current season (live, updated after every game) or an earlier season (from the season lines on the records, so some advanced columns show dashes). Your player is in gold. Code: `scripts/career/stats_board.gd` (data, columns, filters, ranking) and `scripts/ui/stats_table.gd` (the screen); `tools/stats_table_check.gd` (45 checks: sorting, tie ranks, totals against the ledger, every filter, seasons, and the real screen).

**Player page:** click any row to open that player's page (`scripts/ui/player_page.gd`): name, number, position, team, age, size and college, his status and depth-chart slot, overall and ratings with bars (your own player shows his maximum potential; a young AI player shows the scouting report, which can be wrong), accolades by year with counts, a season-by-season table with the live current season and a career row, the Hall of Fame score or induction, draft, contract, combine results and his history log. "Back to the table" keeps your filters.

---

## 15i. Pass-coverage calibration: graded wins (2026-11-24)

**Problem (found with `tools/cb_calibration.gd` and `tools/cb_diag.gd`):** 95% of the throws at a corner went to a receiver who had won his rep (caught 76% for 10.6 yards a target), and a throw into tight coverage was rare, so a corner's completion rate allowed was about 75% at every rating and his breakups were 1 to 3 a season (NFL: 8 to 15).

**Change (pass resolver, data in `data/playbook.json` rules):** a receiver's rep win is graded. A dominant win is wide open (catch chance +0.08); an ordinary win is a contested throw (-0.13), and when it falls incomplete the covering defender gets the breakup half the time (`breakup_p`). Wide receivers' catch chance is shifted down 0.04 (`comp_pos_shift`). Quarterbacks throw it away 65% less often when nobody is open (`throw_away_scale` 0.35), so more throws go into coverage; interceptions are made likelier on contested incompletions and scaled down overall (`int_scale`, `int_dominant_mult`, `int_contested_mult`); the league completion shift moved from -0.05 to +0.02 to hold the league numbers.

**Closing the completion gap (same day, second pass):** a diagnostic by receiver position (`tools/target_diag.gd`) showed wide receivers catching 71% (NFL about 63%), running backs only 51% (about 78%). Added per-position catch shifts (`comp_pos_shift`: WR -0.11, TE -0.03, RB +0.26, FB +0.20; backs also on screens), a back-catch yardage factor (`pass_yards_pos_scale` RB 1.3), and re-tuned the league shift (+0.04), yards scale (0.945) and interception scale (0.56). **Result over 300 games:** completion 66.0%, 7.49 yards per attempt, 2.06% interceptions, 4.29 yards per carry, 2.14 points per drive. By receiver position: WR 67% caught at 9.1 yards a target, TE 75% at 7.2, RB 67% at 4.35 (was 51% at 2.9); throws covered by a corner 67.7% caught. A corner rated 99 now allows 61% completions at 8.0 yards per target with 11 breakups and 3 interceptions per 14 games (NFL: 58 to 62%, 7, 8 to 15, 2 to 4); mid-rated corners sit at league average, about 67 to 71%.

**Result (Quick Game, 300 games):** completion 64.5% (target 65), yards per attempt 7.39 (7.4), interception rate 2.16% (2.2), 4.32 yards per carry, points per drive 2.10 (2.1). **A corner at rating 90 (per 14 games):** 91 targets (was 91), 65.7% completions allowed (was 74%), 9.3 yards a target (10.5), 16 breakups (1.9), 2.8 interceptions, 6 touchdowns. At 99: 58 targets, 66%, 9 breakups, 2.8 touchdowns. Remaining gaps: completions allowed are still a few points above the NFL's 58 to 62%, yards per target about 9 against 7, and breakups are at the top of the range. The grade baselines have not been re-measured (they depend on these rates).

---

## 15j. Rookie starting ratings by potential letter (2026-11-24)

**Change:** rookies used to start in the 51 to 62 range whatever their letter (an A+ prospect started at 62). A rookie's starting overall now comes from his letter (`data/career/progression.json`, `prospects.start_by_letter`): **A+ 76-82, A 73-79, B+ 70-76, B 67-73, C+ 64-70, C 61-67, D+ 58-64, D 55-61, F 50-58** (typical 79, 76, 73, 70, 67, 64, 61, 58, 54), a 22-year-old prospect +1.5, never above his ceiling minus 3. The AI draft classes use it. **Your created player** starts at the middle of his letter's range, nudged by his archetype template (about +-2) and the free points he spends (about +2), so a higher potential now also means a better rookie (the creation screen says so).

**What was retuned to keep the league steady:** the yearly growth shares were slowed to 70% (24% of the gap to the ceiling at age 21 became 17%; a smaller gap would otherwise reach the ceiling at 23 to 24), the share of A+, A, B+ and B prospects in a class was thinned (A+ 0.8%, A 2.4%, B+ 5%, B 9%, C+ 14%, C 20%, D+ 21%, D 17%, F 11%), and the rookie status thresholds were raised (starter +3, role -4, backup -14 on gap plus draft capital) because rookies are now close to the veterans they compete with.

**Results:** a created player of each letter starts at A+ 80.8, A 77.8, B+ 74.8, B 71.8, C+ 68.8, C 65.8, D+ 62.8, D 59.8, F 55.8 and peaks at 94.7, 91.4, ..., 60.3 (slightly under the old peaks because growth is slower: the A+ band is 97-99); peak age is still about 28. The league's starter average over 24 seasons (two seeds) is 79.6 at the start, 79.5 and 80.2 later (stable); the rookie class averages about 64. Draft check (72 careers): round 1 picks are 91% starters, round 2 46%, round 3 24%, round 4 11%, round 5 2%; round 7 is 61% practice squad; average draft slot by letter A+ 3, A 6, B+ 12, B 29, C+ 33, C 50, D+ 65, D and F undrafted (26 of 72 users went undrafted, all low letters). Test careers (2 seasons): A+ WR starts at 80, was Offensive Rookie of the Year with 519 yards and starter by week 4 (88 the next year); B LB starts at 72 as a role player and starts in year 2; C CB starts at 67 as the nickel corner; D RB starts at 59 on the practice squad.

## 15k. The 16-team league (2026-11-24)

New careers now use the preset `league16`: AFC North + AFC West and NFC East + NFC South (the 8 original teams plus DEN, KC, LV, LAC, ATL, CAR, NO, TB). The 8-team `mini` preset is kept for fast tests (`PRESET=mini|league16` environment variable, read by `DataLoader.preset_env()` in the tools; default mini).

- **Rosters.** `tools/build_rosters.py` now reads two depth-chart files (`depth_charts_2026-11-24_b.txt` holds the new teams, fetched from ESPN with the same caveat that the row labels were assigned by row order). Names, positions and depth order are real; ratings, ages and numbers are estimates (about 130 hand notes added for notable players, the rest generated from the position shapes). KC players already in the game keep their existing stat blocks. **Coordinator names for the 8 new teams are from memory of the 2026 offseason and unverified**; their play-calling ratings are estimates.
- **Schedule** (`league_schedule.gd`, type `round_robin_skip`): a single round robin (everyone plays everyone once) in which each team skips one opponent from another division; that skipped round is its bye. 14 games, 15 weeks, one bye each. Division rivals always meet once, so the division race is smaller than in the real league (no home-and-home).
- **Playoffs** (`career_playoffs.gd`): 4 seeds per conference (division winners first), then Wild Card (1v4, 2v3), Conference Championship (the two winners, better seed hosts), Super Bowl. The bracket is now generic: any number of rounds, pairing best seed with worst seed among the teams alive.
- **Draft class** scales with the league (15 prospects per team, 240 in all), still 7 rounds.
- **Hub** shows the user's conference standings once the league has more than 8 teams.
- **Fixed on the way:** when the user is on the practice squad his team's real game was never simulated, so its record was missing from the standings; it is now played like any league game.
- **Runtime:** about 100 s per simulated season of the whole league on this machine (a week is roughly twice the 8-team cost).

## 15l. The full 32-team league (2026-11-24)

New careers now use the preset `full`: all 32 teams in the NFL's four divisions per conference. `mini` (8 teams) and `league16` (16 teams) stay as fast test presets (`PRESET=mini|league16|full`).

- **Rosters.** The 16 remaining teams (AFC East BUF MIA NE NYJ, AFC South HOU IND JAX TEN, NFC North CHI DET GB MIN, NFC West ARI LAR SF SEA) were built from the ESPN depth charts of 2026-11-24 (`depth_charts_2026-11-24_c.txt`), with the same estimate model as before (about 270 hand notes for notable players). The caveats are the same: row labels in the source were assigned by row order, ratings, ages and numbers are estimates, and the depth chart is a snapshot, so a star listed injured or third string starts the game that way (for example New England's quarterback order follows the chart). Staff names come from the same fetch; their play-calling ratings are estimates.
- **Schedule** (`league_schedule.gd`, type `division_rotation`): 14 games. Each division rival twice (6), one whole division of your own conference once (4), one whole division of the other conference once (4). Both rotating divisions are drawn from the season seed. The 14 rounds are laid out so that every team plays in every round, and one round is split over two weeks, which gives each team one bye in 15 weeks. The real NFL's same-place-finish games and the 17th game are not modelled.
- **Playoffs:** 7 seeds a conference (4 division winners, then 3 wild cards). Wild Card (2v7, 3v6, 4v5, the top seed has a bye), Divisional (reseeded, best against worst), Conference Championship, Super Bowl. `career_playoffs.gd` reads `bye_seeds` from the data.
- **Hub:** the standings box shows your division in the full league (your conference in the 16-team league).

---

## 16. Risks and how they are handled

| Risk | Mitigation |
|---|---|
| **Real roster data is large and its ratings are estimates** | A documented derivation per position, a confidence tag on every player, built team by team; the mini-league needs only 8 teams. The structure is the same for 32. |
| **Backups, practice squads and generated depth are not what the engine was balanced for** | Phase 1 simulates full seasons with realistic depth and compares league numbers with the existing targets; the baselines tooling re-runs when needed. |
| **The league decays or inflates over many seasons** | Talent-flow acceptance test (20-season sim); the rookie class is calibrated to replace what retires. |
| **Coach decisions feel arbitrary** | The evaluation formula and its inputs are shown on the status screen (the "why" behind a promotion or a demotion). Hysteresis and minimum weeks stop flip-flopping. |
| **Awards feel wrong** | All awards come from the ledger with transparent composites and visible top-5 lists; we check them against the leaders in Phase 5. |
| **Simulation time** | The measured cost is about 5 s per mini-league week and about 25 s per full-league week; it runs in a background thread; the ledger overhead is measured in Phase 1. |
| **The practice squad game feeling like a grind** | Half length, the ticker and speed controls, and a "play only my snaps" default. |
| **UI scope** | Separate career scenes; reuse the existing game screen for the games. |

---

## 17. What I need from you next

Nothing blocks starting Phase 0. When you review this, the most useful things to confirm or change are the items in section 14, the potential letter caps (section 5.3), the playoff-overtime change to the engine (7.3), and whether you want Phase 1's real-roster research done team by team in the order BAL, CIN, PIT, PHI (existing), then CLE, DAL, NYG, WAS.
