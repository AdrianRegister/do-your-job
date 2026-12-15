# Position expansion plan

Positions to add, one at a time, in this order: **TE, WR, RB, DL, LB, CB, S**.
Today only the offensive line is playable (`scripts/roles/offensive_lineman_role.gd`).

Ground rules carried over from the OL work:

- The OC/DC calls the play. The player never freelances an assignment. Choices are *technique, reads and risk* **inside** the assignment.
- Every position takes part in every snap it is on the field (an OL on a screen, a WR on a run, a safety on a punt-free snap...). The player always has a rep.
- Performance stats and grades are measured against **fixed NFL baselines**, never the player's own ratings.
- Each position gets the same momentum mechanic, adapted so it makes football sense.
- Everything the player does is recorded as per-player counters, so the future multi-season career mode can build progression on them. Choices are data, so a career mode can lock/unlock them.

---

## 1. Design framework (shared by every position)

All new choices are built from three reusable archetypes. This keeps the game consistent and keeps balance tractable.

| Archetype | Idea | OL example (already built) | Used by |
|---|---|---|---|
| **Style duel** | Pick a technique; its edge depends on the opponent's profile (speed vs power vs finesse, computed from his stats) | Kick-slide / Anchor / Punch vs the rusher's speed/strength | every position |
| **Read & react** | You get a pre-snap hint of a hidden truth. Accuracy depends on one of your stats. Pick a response; a matrix says how good each response is against the truth | Center reads the front, calls Slide / Man / Max | TE, WR, RB, DL, LB, CB, S |
| **Risk dial** | A safe option and an aggressive option trading average result for variance (penalty, fumble, big play allowed, stamina) | Punch first (hold risk, stamina) / Cut block | RB, DL, LB, CB, S, WR |

Each position gets **1 style duel, 1 read & react, 1 risk dial** (WR/CB get two of one). Nothing is ever strictly best: the choice screen always shows the effect on the *current* opponent, so the player decides with information, and the data keeps every option worth picking in some situation.

### Design budget (so choices matter without breaking the game)

- A well-chosen option shifts the player's own rep win chance by about +4 to +6 points; a bad choice costs about as much.
- Smart play moves the team about +0.5 to +1.5 points per game; no position may exceed ~2.
- AI teams always use neutral defaults, so league balance (NFL-calibrated) is unchanged.
- Verified per position with the existing balance sim plus a new decision-mode harness (section 6).

### Data-driven choices

New file `data/choices.json` describes every choice group, option and effect, so adding or tuning a position is mostly data:

```
position -> groups -> { id, label, when (run/pass/coverage...), options: [
  { key, label, desc,
    bonus: { base, vs_speed, vs_power, vs_finesse },     // rating points on the player's matchup
    risk:  { penalty, fumble, big_play_allowed, int, ... },// multipliers consumed by the resolver
    stamina, requires_stat (optional unlock gate) } ] }
reads -> { truth_source, accuracy_stat, hints, best_option_matrix }
```

---

## 2. Phase 0 - shared foundation (before TE)

Nothing here changes how the game plays by itself; it removes one-off code so each position is a data + role slice.

1. **Generalize the choice system.** Replace `technique_options` / `has_protection_calls` with `choice_groups(ctx, matchup)` on `PlayerRole`, backed by `choices.json`. The pre-snap UI builds buttons from groups (the current OL panel becomes one instance). Port the OL techniques and the center's protection call onto it with **identical behaviour** (regression test: `tools/ol_check.gd` numbers unchanged).
2. **Generalize reads.** Turn the center's `read_defense()` into a reusable `Read` service: given a truth (coverage, front, route, tendency), a stat, and a hint table, produce hint + hidden correctness; apply the matrix when the player picks.
3. **Involve every position on every snap** (the biggest engine gap). Today only "reads" get route matchups and only OL/TE/RB-in-play have blocking matchups. Add:
   - a **route rep for every eligible receiver** on pass plays (non-read receivers resolve a rep too; if no read is open the QB can check down to the most open one, so the player's rep can matter even when he isn't the planned target);
   - **`wr_block`** (stalk/crack block) matchups for WRs and TEs on runs and screens, vs the defender who would support;
   - a **`tackle`** matchup kind (tackler vs ball carrier at contact) so defenders get reps and missed/broken tackles are measurable (NFL tracks missed tackle rate).
4. **Role registry and menu** for position groups with their slot lists (TE: TE; WR: WR1/WR2/WR3; RB: RB; DL: DE_L/DT_L/DT_R/DE_R; LB: LB_L/LB_M/LB_R; CB: CB_L/CB_R; S: S_F/S_S).
5. **Baselines file** `data/baselines.json`: per position, stat -> {elite, average, source, confidence}. Sourced like the OL work (nfl.com / espn.com Next Gen Stats), with an explicit flag when a number is my estimate. Grades read from this file.
6. **`tools/role_check.gd`**: the generalization of `ol_check.gd` for any role, with decision modes `default | smart | perfect | random` and balance guards.

Size: **M-L**, one session. High value: it is what makes the remaining seven slices small.

---

## 3. Momentum, adapted per position

Today: one offense-only meter (-3..+3 rating points, decays 15% per snap) fed by the OL's reps.

**New:** two meters on `GameState`, one per unit.

- **Offense momentum** (fed by TE, WR, RB, OL): adds its value to every offense matchup while the user's team has the ball.
- **Defense momentum** (fed by DL, LB, CB, S): adds to defense matchups (`def_bonus`) while the user's team defends.
- Same cap (+/-3), decay (0.85/snap), UI bar. Label changes to "Defense momentum from your play".
- Each position also feeds one small **flavored channel** (capped at about +/-1 rating) that matches what the position actually does in football, so the effect makes sense rather than being a generic buff:

| Position | Builds momentum | Drains momentum | Flavored channel |
|---|---|---|---|
| OL (done) | pancake, shutdown, block springs a big play | beaten, sack allowed, hold | none (unit-wide) |
| TE | catch that moves the chains, contested catch, block that springs a run, chip that frees the tackle | drop, missed block, covered rep, penalty | blocking confidence: run-blocking matchups of the whole line |
| WR | catch in rhythm, explosive play, contested catch, big crack block | drop, covered rep, offensive pass interference | **QB trust**: raises the chance he is the read when open, and completion % to him |
| RB | yards after contact, explosive run, converting short yardage, clean pass pickup | stuffed run, fumble, missed pickup (QB hit) | **wear-down**: later carries sap defenders' stamina slightly |
| DL | sack, pressure, tackle for loss, run stuff | blown off the ball, big run through his gap, offside | **QB rattled**: opposing QB accuracy and pressure-throw penalty |
| LB | stop at/behind the line, pass breakup, forced fumble, clean fit | missed tackle, beaten in coverage, big run through his gap | **run-stuff**: run fits across the front |
| CB | pass breakup, interception, locking a receiver down | burned, explosive allowed, pass interference | **target avoidance**: QB looks away from him after a run of wins (and toward him after losses) |
| S | interception, big hit, saving a touchdown, tackle that prevents a big play | blown coverage, big play allowed, late hit | **QB hesitation**: raises interception chance on deep throws and lowers explosive pass chance |

Events use the same graded outcomes as the OL (win / dominant / loss / beaten badly) plus position outcomes (catch, drop, missed tackle...). Farming is limited by the cap, decay, and by only counting decisive outcomes.

Size: **S-M**, delivered with the first defensive position (DL) because that is when the defense meter is first needed; the offense side is a refactor of what exists.

---

## 4. Position specs

Each slice delivers: new matchups/resolver hooks, role class, `choices.json` entries, UI wiring (mostly generic after Phase 0), animation cues, momentum rules, grades + baselines, and the decision-mode balance check.

### 4.1 TE (first: reuses the OL blocking code and the receiver route code)

**Involvement:** run plays - block (inline or move); pass plays - either protect (chip, pickup vs blitzer) or run a route as a read or non-read; screens - block downfield.

**Choices**
- *Style duel (blocking):* Drive / Reach / Seal-edge, edge depends on the defender's style (same engine as OL).
- *Style duel (release):* Speed release / Physical release / Chip-and-release (chip helps the neighbouring tackle with a bonus but delays the route, lowering the route rep).
- *Read & react:* read the coverage (man vs zone shell, from the DC call; accuracy from awareness). Pick route adjustment: **Settle in the window** (zone) / **Separate** (man) / **Stay on the stem**. The play's existing `route_bonus.zone/man` values are the matrix.
- *Risk dial:* none beyond chip (kept small so TE stays simple).

**Momentum:** per table above; flavored channel = run-blocking confidence.

**Stats/grades:** run-block win rate, pass-block pressure rate when blocking, catch rate, yards per route run, drop rate, first-down catches. Baselines to source (NFL Next Gen Stats / ESPN).

**Engine/animation:** `te_route` kinds use existing route matchups; chip/seal paths in the animator; "Chip" caption; no new field geometry.

**Tests:** smart vs default delta on his own reps; chip trade-off check (neighbour OL bonus vs own route win).

**Risk:** pass plays that don't use the TE as a read give him few receiving reps until Phase 0's "route rep for every receiver" lands.

### 4.2 WR

**Involvement:** pass plays - route rep every snap (read or not); runs/screens - stalk or crack block on a CB/S; after the catch - tackle-breaking rep.

**Choices**
- *Style duel (release/route):* Speed release (burner) / Physical release (hands, beats press) / Finesse stem (jab, stutter). Edge depends on the CB's technique and stats (press vs off from the DC call; speed vs route-running vs awareness).
- *Read & react:* read the defender's alignment/shell (press, off, safety rotation; accuracy from awareness). Pick **Break the route off early** / **Sell vertical then break** / **Sit in the zone hole**; matrix per coverage truth.
- *Risk dial (catch):* **Secure the catch** (higher catch rate, fewer yards) / **High-point / contested** (wins contested balls, bigger drop and interception risk) / **Turn upfield early** (more YAC and explosive chance, higher drop risk). These plug straight into the existing completion, YAC and explosive-play model.
- *Blocking:* Stalk / Crack (small duel).

**Momentum:** flavored channel = **QB trust** (more targets when open, completion boost to him). This is also the main way a WR can "demand the ball" without breaking the no-freelance rule.

**Stats/grades:** catch rate, drops, yards per route run, separation, contested-catch win %, YAC, run-block grade as a WR.

**Engine/animation:** needs Phase 0 "every receiver has a route rep"; press/off alignment variants pre-snap (CB closer or deeper); route-stem path variants; contested-catch and YAC captions.

**Risk:** target distribution must stay NFL-like (target share by slot) when all receivers get reps; tune with the sim before enabling the user choices.

### 4.3 RB

**Involvement:** runs - carry (the existing `rb_run` matchups); pass plays - route out of the backfield or pickup/chip; screens - catch and run.

**Choices**
- *Read & react (the headline RB choice):* read the front (box count, shade, blitz look; accuracy from his `vision`). Pick approach: **Press the hole** (patient, wait for blocks) / **Bounce outside** / **Cut back** / **Downhill**. Matrix vs front truth; bouncing into a stacked box is punished, pressing into a light box wastes it.
- *Risk dial (contact):* **Lower the shoulder** (power, breaks tackles, fatigues) / **Make him miss** (elusiveness, higher tackle-for-loss risk if it fails) / **Protect the ball** (lowest fumble risk, fewer broken tackles).
- *Style duel (pass pickup):* Cut / Anchor vs the blitzer's style (reuses OL pass-pro engine), and **Chip and release** vs **Stay home**.
- *Short yardage:* **Fall forward** vs **Dive for the sticks** on 3rd/4th-and-short.

**Momentum:** flavored channel = **wear-down** (each physical carry saps defenders' stamina a little for later snaps), on top of the unit meter.

**Stats/grades:** yards per carry, yards after contact, broken/missed tackles forced, explosive run rate, success rate, fumbles, pickup pressure rate, receiving yards per route.

**Engine/animation:** approach choices change the run-yardage distribution (mean/sd, TFL vs explosive tails) using the existing run model + explosive overlay; bounce/cutback path variants in the animator; juke/spin captions.

### 4.4 DL (first defensive position: introduces the defense meter and defender-side modifiers)

**Involvement:** pass plays - rush rep vs an OL (every snap), stunt partner; runs - hold the point / penetrate vs a blocker; every snap - a chance to make the tackle.

**Choices**
- *Style duel (rush move):* Speed/bend rush / Bull rush / Swim-rip (finesse) / Spin counter. Edge depends on the blocker's profile (speed vs strength vs awareness).
- *Style duel (run):* **Stack and shed** (hold the point, low variance) / **Penetrate the gap** (tackle-for-loss chance up, big-run-through-your-gap chance up) / **Squeeze**.
- *Read & react:* read the offense's tell (stance, pass-set lean, motion) with accuracy from awareness; truth = run vs pass tendency. Respond with **Jump the snap** (strong first rep, offside risk) / **Read and react** (safe) / **Delay-rush** (contain/draw discipline).
- *Risk dial:* the penetrate/jump options above carry the offside and big-play risk.

**Momentum:** defense meter; flavored channel = **QB rattled**.

**Stats/grades:** pressure rate per rush snap (reference already found: the average pass rusher generates pressure on about 10.3% of rush plays per Next Gen Stats), sacks, run-stop win rate, tackles for loss, missed tackles, offside.

**Engine/animation:** defender-side modifiers in the resolver (`def_bonus`, offside penalty, QB-rattled accuracy penalty); rush-move path variants.

### 4.5 LB

**Involvement:** runs - fit a gap against a climbing blocker, then tackle; pass - man/zone coverage rep (vs RB/TE/slot), or blitz rep; every snap - a tackle attempt.

**Choices**
- *Read & react:* key read (guard/back/QB eyes; accuracy from awareness; truth = run-fit direction, play-action or not). Pick **Attack downhill** / **Scrape and flow** / **Drop with discipline** (play-action defense; the existing `def_penalty` on play-action is the matrix seed).
- *Style duel:* **Take on the block** / **Slip the block** vs the blocker's size/athleticism; coverage: **Collision at the line** / **Drop to the window**.
- *Risk dial (tackle):* **Wrap-up** (fewer missed tackles, shorter stops) / **Big hit / strip** (forced-fumble chance, higher missed-tackle risk).

**Momentum:** flavored channel = **run-stuff** across the front.

**Stats/grades:** tackle-for-loss rate, missed tackle rate, run-stop rate, passer rating allowed in coverage, yards per coverage snap, pressure rate when blitzing.

**Engine/animation:** `tackle` matchup (Phase 0); gap-fit/scrape paths; blitz timing already modeled via `extra_pairs`.

### 4.6 CB

**Involvement:** pass plays - cover his receiver every snap (existing route matchups, defender side); runs/screens - fight a WR block and set the edge; tackle after the catch.

**Choices**
- *Style duel (technique):* in **man**: Press-jam / Off-bail / Trail; in **zone**: Squat on short / Sink deep / Click-and-close. Choice is limited to what the DC call allows (man vs zone is fixed by the call). Edge depends on the WR's profile (speed vs route-running vs hands).
- *Read & react (the headline CB choice):* guess the route from alignment/split/tendency hints (accuracy from awareness; truth = route type). Respond **Jump the short route** / **Stay over the top** / **Mirror**. A correct guess gives a large breakup/interception chance; a wrong one gets you burned.
- *Risk dial:* **Gamble** (higher interception and PBU chance; higher explosive-play-allowed and pass-interference risk) vs **Safe** (tackle after catch, fewer explosive plays) vs **Disciplined**.
- *Run support:* **Fight the block / spill** / **Contain** / **Shed and tackle**.

**Momentum:** flavored channel = **target avoidance** (the QB stops looking his way after wins; looks his way after losses), which is how a lockdown corner really affects a game.

**Stats/grades:** completion % allowed, passer rating allowed, yards per coverage snap, PBU/INT rate, targets, missed tackles, pass interference.

**Engine/animation:** feeds the existing `int_p` and explosive overlay with `def_gamble` modifiers; press vs off alignment variants; jump-route animation variant.

### 4.7 S

**Involvement:** pass - deep help, robber/undercut or blitz depending on the call; runs - alley fill/support (the existing `run_support` matchup); tackler of last resort on explosive plays.

**Choices**
- *Read & react:* read the QB's eyes / formation (accuracy from awareness; truth = where the ball is going / run vs pass). Respond **Break early on the ball** / **Stay deep** / **Rotate to the strong side**.
- *Style duel (help role):* **Bracket the top receiver** (help the CB) / **Play the middle** / **Rob the intermediate**. New "deep help" matchup lowers the explosive-pass chance when he wins.
- *Risk dial:* **Take a shot** (big hit, forced-fumble chance, missed-tackle risk) / **Secure tackle**; **Fill fast** vs **Keep leverage** on runs.

**Momentum:** flavored channel = **QB hesitation** (more interceptions on deep throws, fewer explosive passes).

**Stats/grades:** passer rating allowed when targeted, interceptions, run-stop rate, missed tackle rate, explosive plays allowed, deep-help wins.

**Engine/animation:** deep-help matchup (Phase 0 extension), last-line tackle logic, rotation/alignment variants pre-snap.

---

## 5. Delivery order and sizing

| Step | Scope | Size |
|---|---|---|
| 0 | Foundation (section 2) | M-L |
| 1 | TE | M |
| 2 | WR | M-L (receiver-rep rebalance) |
| 3 | RB | M |
| 4 | DL + defense momentum meter | L (first defensive slice) |
| 5 | LB (adds `tackle` matchup if not already) | M |
| 6 | CB | M |
| 7 | S (adds deep-help matchup) | M |

You listed the order TE, WR, RB, DL, LB, CB, S and the plan keeps it. Offense first is natural: the momentum meter and blocking code already exist. The first defensive slice is the largest because it introduces the defense meter and defender-side resolver modifiers.

## 6. Testing and balance protocol (every slice)

1. **Regression:** league balance sim stays in the NFL bands with AI neutral defaults (`tools/sim.gd`).
2. **Decision modes** in `role_check.gd`: `default`, `smart`, `perfect`, `random`. Required: smart > default > random; perfect is close to (not far above) smart; no option dominates (every option is best vs some truth/opponent).
3. **Impact budget:** own-rep win rate shift +4 to +6 points; team points shift within +/-2 per game.
4. **Animation audit** (`tools/anim_audit.gd`) extended for the new paths: tacklers arrive, speeds are realistic, no running through blockers.
5. **UI smoke test** for each new slot (as `ui_smoke.gd` does for the five OL slots).
6. **Baselines:** grades verified with synthetic stat lines (good / average / bad games grade in the right bands).

## 7. Career-mode hooks (design now, build later)

- Choices are data with optional `requires_stat`: progression can unlock moves (spin move, jump route) as ratings grow.
- Per-player counters already exist for the OL (calls, techniques, momentum); every new position records the same shape so one progression system reads them all.
- Grades come from `baselines.json`, not per-player averages, so season-to-season development is comparable.
- Choice effectiveness scales with the relevant rating, so improving a stat visibly improves what the choice can do.

## 8. Decisions I have made (tell me if you disagree) and open questions

- **Defenders spectate on offensive snaps** (as OL spectate on defense). Special teams stay AI-run for now.
- **A read can be wrong** for every position (stat-driven accuracy), because that is what makes a smart player's stats matter.
- **TE gets one read and a chip choice only**, to keep him simple.
- Open: should **rep outcomes of non-read receivers** be allowed to change who the QB throws to? (My recommendation: yes, via check-downs, because it is what makes a WR or TE matter on every snap.)
- Open: baselines are researched per position the same way as the OL (nfl.com/espn.com), and anything I cannot source is flagged as an estimate in `baselines.json`. Okay?


---

## 9. Phase 0 status: DONE

What was built (all verified against the regression suite below):

| Plan item | What exists now |
|---|---|
| Generic choice system | `data/choices.json` + `ChoiceBook` (`scripts/core/choice_book.gd`). Roles expose `choice_groups(ctx, matchup)`; `GameState.choose(...)` applies a pick. The UI builds one row per group, so a new position needs no UI code. The OL techniques and the center's protection call run on it. |
| Generic reads | `ChoiceBook.make_read / best_option / option_value / truth_key`. A read is data: truth source, accuracy stat and formula, hint texts, and an option-vs-truth matrix. The center's `defense_look` is the first read; the protection data moved out of `playbook.json`. |
| Every position involved | Offense: every slot has a rep on every snap (verified). New inert reps: `route_rep` (every receiver who is not a read) and `wr_block` (WRs on every run). They are rolled and recorded but do **not** change results yet, so league balance cannot move. New WR `blocking` stat. Tackle contests are tagged with `Matchup.is_tackle()` (`rb_run` carry/support and `yac`). |
| Registry and menu | `RoleRegistry.all_positions()` lists all eight groups with slots; unbuilt ones show as "coming soon" (disabled). |
| Baselines | `data/baselines.json` with confidence flags. OL grades read from it. DL pressure-rate average (10.3%) is sourced; the others are marked `todo` and are researched as each position is built. |
| Test tools | `tools/role_check.gd` (any role; modes default / smart / perfect / random), `tools/involvement_check.gd` (which slots have no rep), plus the existing sim, animation audit and UI smoke test. |

Regression results (identical to before the refactor): Morris pressure rate 10.2% default / 8.3% smart; league balance sim unchanged (completion 65.8%, sacks 6.5%, explosive 8.2% of snaps); animation audit unchanged; UI smoke test passes for the OL slots.

### Measured gaps to close in the position slices (`involvement_check`)

Offense: none. Defense (combos with no rep, out of 12 run / 24 pass):

- **S_F**: 10 run, 20 pass. The free safety has no rep unless he covers a receiver. Closed in the **S** slice (deep-help matchup).
- **DL (DT_L / DT_R)**: 6 run / 6 and 5 pass. Unmatched when a blocker climbs or releases (power, screens). Closed in the **DL** slice (free-rusher / pursuit rep).
- **S_S**: 2 and 2, **LB_M**: 1 on pass. Closed in the **S** and **LB** slices.

### Deviations from the plan

- The "check-down to the most open non-read receiver" behavior is **not enabled**; the reps are inert. It changes balance, so it ships with the WR slice, behind a data flag, after the sim confirms league numbers hold.
- A separate `tackle` matchup kind was not needed yet: the existing carry and after-catch contests are tagged as tackle contests. A true defender-side tackle rep arrives with the LB slice.
- Defense momentum meter and defender-side modifiers are unchanged from the plan: built in the DL slice.

Next: **TE** (step 1).


---

## 10. TE slice: DONE (playable: Tight End, Travis Kelce etc.)

What was built:

| Item | What exists now |
|---|---|
| Role | `scripts/roles/tight_end_role.gd`, registered in `RoleRegistry`. Involvement via `primary_matchup`: run block, pass block when kept in, route (read) or decoy route (`route_rep`). |
| Choices | `te_run_technique` (drive / hook-seal / cut), `te_pass_technique`, and `te_route`, a **read-driven** group: his read of the coverage (`coverage_look`, accuracy from route_man + route_zone) hints zone or man; "Find the soft spot" is +4 vs zone / -2 vs man, "Stem and break" the reverse, "Chip, then release" helps the RT (+2) at a -2.5 route cost. |
| Engine | `ChoiceBook` supports array stats, a `def_coverage` truth and truth-dependent bonuses; handler `read_matchup`; options may carry a `help` (teammate bonus); `GameState` generates any role's reads generically. |
| Hidden info | A read-driven pick's bonus is not shown: the card hides it from the odds and the matchup title says "Route vs coverage". |
| Baselines | `data/baselines.json` TE: yards/route run (avg 1.6 est., elite 2.4 sourced), catch rate (est. 72%, elite 82% sourced), route win rate and block win rate (model, measured). |
| Playbook | TE moved first in Dagger and replaces the RB dump-off in PA-deep, so the TE sees about 4-5 targets a game (it was 1.7). TE depth 7 / 5. League sim after: completion 65.9%, ypa 7.05, sacks 6.3%, explosive 8.0%. |
| Animation | Decoy routes now animate for every receiver (capped by his speed); "YOU vs X: GRADE" caption on the TE's route. Audit with the TE role: no teleports; only the known handful of edge cases. |
| Tools | `role_check.gd` prints a TE line; `anim_audit.gd -- reps group slot`; `ui_smoke.gd -- slot group`; `te_shot.gd`. |

Deviations from the plan:

- **Check-down** is still not enabled (non-read receivers are still decoys). The TE target share was raised by playbook design instead. It moves to the WR slice.
- **Flavored momentum channel** (run-block confidence) was not built; the TE uses the shared offense meter with receiver- and blocker-specific deltas. Revisit if it feels flat.
- Catch rate when targeted is about 85-90% (the QB targets open reads); NFL TE average is ~72%. Grades use route win rate and yards per route run, not catch rate.
- Kelce-level players grade very high on yards per route (model 3.0 vs NFL elite 2.4); acceptable for now.

Next: **WR**.


---

## 11. WR slice: DONE (playable: WR1 / WR2 / WR3)

| Item | What exists now |
|---|---|
| Role | `scripts/roles/wide_receiver_role.gd`: a route every pass snap (the read, or a route the QB may check down to) and a block on runs. |
| Choices | `wr_release` (standard / speed / finesse / physical, edge depends on whether the corner is fast or sticky), `wr_route` (read-driven; his read of the coverage; sell vertical / break early / sit in the zone hole), `wr_catch` (risk dial: normal / secure / high-point / turn upfield; new handler `catch_style` feeding completion, YAC, explosive and interception odds in the resolver), `wr_block_technique` (stalk / crack; a crack that goes badly can draw a flag). |
| Flavored momentum | **QB trust** (`GameState.flavor`, `PlayerRole.flavor_label / note_flavor`, shown under the momentum bar): winning routes and catches raise it; it adds +1.2 points of completion chance per trust point on balls thrown to him. Offense momentum is separate. |
| Check-down | ON (`rules.check_down` in `data/playbook.json`, not on screens): with nobody open, the QB dumps to a receiver who won his route rep. Tuned (p 0.3, depth 2) and the open-catch base lowered to 0.885 so league numbers hold: completion about 66%, ypa 7.1, sacks 6.6%, explosive 8.1%. |
| WR blocking | Now changes runs: a won block adds 0.25 yd, a lost one costs 0.2 (`rules.wr_block`). |
| Playbook | Dagger now reads TE, WR2, WR3 (the RB dump-off is covered by check-downs). |
| Tools | `role_check.gd` works for WR (TE-line output); audit and smoke take the group argument. |

Open: the WR line is printed under the label "TE line" by role_check; yards per route for strong WRs (3+) run high against the NFL elite of 2.8; WR1 targets vary a lot by play design.

Next: **RB**.


---

## 12. Game-flow and scheme pass (before RB)

Requested as one block; what exists now:

| Request | Status |
|---|---|
| Auto-play when you are off the field | **Done.** Sideline, bench, special teams and snaps where the personnel / package replaced you play themselves after a short pause, then stop at the next snap you are in. |
| Live player stats | **Done.** "LIVE GAME STATS" panel (bottom of the right column): QB line, top rushers, receivers, sacks / INTs per team (`StatTracker.record_players / live_lines`). |
| Timeouts, kneel, spike | **Done.** 3 timeouts a half, hurry-up tempo for the trailing team, the leader bleeds the clock and the trailing defense burns timeouts; QB kneel when the clock can be run out; spike when the last play left the clock running and no timeouts remain. `tools/endgame_check.gd`. |
| Last-second FG / Hail Mary | **Done.** Under 10 s: field goal if in range (end of half, or tied / down by 3 at the end), Hail Mary if down 4-8 with the ball past about the opponent's 65 (and at half from inside 70 yards); trailing teams go for it on 4th late. |
| Garbage-time subs | **Done.** Lead of more than 17 with 5:00 or less: that team's starters are replaced by the freshest backups. |
| Personnel 11 / 12 / 13 / 21 / 22 + fullback | **Done.** Slot substitution layer (`ctx.off_map`): extra TE2 / TE3 / FB take base WR slots, roster has TE2, TE3, FB, CB3, CB4, a backup QB and extra DBs. Blocking effects per kind (`yards` in playbook.json); FB helps pass pro. Heavier sets in short yardage, lighter in long. |
| Nickel / dime | **Done.** `ctx.def_map`: CB3 / CB4 replace LB_R / LB_L. The DC answers the personnel (formation read) with base / nickel / dime. |
| Proactive subs to fit the package | **Done.** The log lists who comes on and off for each non-base grouping; fatigue and rest follow the players actually on the field. |
| More concepts | **Done.** Outside zone, jet sweep (WR carries, RB leads), iso (fullback lead), stick, mesh, play-action boot. 12 plays total; scheme matrix re-centred. |
| Mismatch scheming | **Done.** The OC (and, less often, the DC) swaps defenders in the coverage map: best receiver onto the weakest cover man, or the best cover man onto the best receiver. Shown in the call text; +2 rating on that rep. |
| Route variety | **Done.** seam, dig, post, speed out, sail (corner), wheel, curl, slant, drag, flat, go: per-play on reads, random for decoys; defenders trail along the receiver's real path. |
| WR blocking / secondary engagement | **Done.** Receivers, extra TEs, the fullback and the back run to the defender over them and engage; a won block seals him, a lost one only delays him. |
| Motion | **Partly.** The jet-sweep carrier comes across the formation; pre-snap motion on other plays is not animated. |
| More formations | **Partly.** Personnel groupings change who lines up and where; trips / bunch / twins alignments are not modelled. |

Balance after the pass (sim, 480 games): completion 66.5%, 7.2 ypa, 4.46 ypc, sacks 6.6%, 58% pass, 8.0% explosive, 2.03 points per drive. Animation audit (TE role, 4320 animations): no stuck players; about 0.6% teleport-steps and 38 "through a lineman" cases remain.
Playable roles still only OL / TE / WR; TE2 / TE3 / FB / CB3 / CB4 are support slots. Next: **RB**.


---

## 13. RB slice: DONE (playable: Running Back)

| Item | What exists now |
|---|---|
| Role | `scripts/roles/running_back_role.gd`: carry on runs, route or pickup on passes, lead block on jet sweeps. Own recap, live stats, grades (rushing / receiving / blocking). |
| Choices | `rb_approach` (read-driven: his read of the front, accuracy from `vision`; read the blocks / press / bounce / cut back / downhill, each scored against the defensive call and changing the yardage spread via `run_fx`), `rb_contact` (lower the shoulder / make him miss / protect the ball: rating edge by tackler style, yardage, fumble risk, stamina), `rb_short` (fall forward / dive, only at 2 yards or less), `rb_pickup` (balanced / anchor / cut), `rb_route` (read-driven). |
| Engine | Options may carry `fx` (mean, sd, exp, fumble) collected in `ctx.run_fx` and applied in `_resolve_run`. `rb_run` / `wr_carry` win probability capped at 0.78 so the best backs stay near NFL extremes. |
| Flavored momentum | **Defense wear-down** (`PlayerRole.defense_drain_mult`): punishing carries make the defense tire about 5% faster per point; shown under the momentum bar. |
| Animation | Bounce / cut-back bend the run path; caption for the approach. |
| Baselines | yards per carry (avg 4.3 est., elite 5.5 est.), carry win rate 0.57 (model), yards per route run (avg 0.9, elite 1.8, est.), block win rate (model). |
| Tests | role_check RB line; smart play averages about +0.7 to +1.0 ypc over default; league sim unchanged (completion 66.6%, 4.48 ypc, 2.03 points per drive). |

Known: Barkley-level backs still run about 6.3 ypc in default mode (NFL best ~5.8). Fumbles lost per game for the user's RB are about 0.2 (NFL starters ~0.1-0.2).
Next: **DL** (first defensive position: defense momentum meter and defender-side modifiers).


---

## 14. DL slice: DONE (playable: DE_L, DT_L, DT_R, DE_R) - the first defensive position

| Item | What exists now |
|---|---|
| Role | `scripts/roles/defensive_lineman_role.gd` (side = defense). Matchup grades are the offense's, so `PlayerRole.grade_text(m)` inverts them for the defender (captions, "YOUR REP" line). |
| Defense meter | The same momentum meter now feeds `ctx.def_momentum_adj` (-> `def_bonus` on every matchup) when the human plays defense; offense momentum is only applied when he plays offense. Label: "Defense momentum from your play". |
| Choices | `dl_rush` (standard / speed-bend / bull / swim-rip / spin counter, edge vs the blocker's speed-or-power profile), `dl_run` (stack and shed / penetrate / squeeze, with yardage-spread effects through `run_fx`), `dl_jump` (read-driven: read the offense as run or pass, then react / jump the snap / delay; jumping risks a 3% offside via `fx.offside`). |
| Flavored channel | **QB rattled**: pressure and sacks raise it; it lowers the opposing QB's completion odds (-1 point per rattle point) and raises interception odds slightly (`ctx.rattle`). |
| Involvement | New inert `pursuit` reps (`dl_pursuit`, `dl_free_rush`) for linemen with no blocker (screens, climbing blockers): involvement check now shows no DL gaps. |
| Penalties | Defensive offside: +5 yards, replay the down, automatic first down when it covers the distance; animated flag. |
| Grades | Pass rush: pressure rate vs the Next Gen Stats average 10.3% (elite ~17%, estimate) plus sacks; run defense: run-stop win rate vs this game's average (0.39). Offside -4. |
| Animation | Rush-move paths (speed arc, swim, spin) and caption for the human defender; "YOU vs X" captions in the defender's point of view. |

Notes: elite interior rushers (Chris Jones) reach about 33% pressure rate, well above the NFL best (~17%): the rating-to-win-probability spread is too wide at the extremes (it affects the OL side the same way). League balance unchanged (completion 66.4%, 4.44 ypc, sacks 6.5%, 2.04 points per drive).
Still open from the plan: defender-side tackle rep (LB slice). Next: **LB**.


---

## 15. LB slice: DONE (playable: LB_L, LB_M, LB_R)

| Item | What exists now |
|---|---|
| Role | `scripts/roles/linebacker_role.gd` (defense). Reps: run-gap fit vs a blocker (`block`), the tackle contest (`carry` / after-catch `yac`), man or zone coverage (`route`), blitz (`rush`). Grades, recap, live stats and own assignment text per rep. |
| Choices | `lb_key` (read-driven: run / pass / play-action; play your keys / attack downhill / scrape and flow / drop with discipline; the existing play-action tag `pa` on plays is the truth source), `lb_engage` (stack and fit / take on / slip vs the blocker's profile), `lb_cover` (sound / collision at the line / drop to the window vs the receiver's profile), `lb_tackle` (form / wrap up / big hit and strip: forced-fumble odds through `run_fx.fumble`), `lb_blitz` (the DL rush moves). |
| Flavored channel | **Run-stuff across the front** (`ctx.stuff`): tackles for loss and fits raise it; it adds half its value to every run-block defender's rating that snap. |
| Involvement | LBs with no rep get a pursuit rep (run) or spy rep (pass); an LB whose only rep is the call's built-in zone drop (a rush rep that always favours the offense) gets a real hook-zone coverage rep on the back, and that nominal rep is never shown to him. |
| Stats | Tackles (a clean whiff by the runner counts as a missed tackle; a won fit with a stop of 3 yards or less counts as a stop and a tackle), TFL, run-fit wins, coverage snaps / targets / yards / PBU / INT, blitz wins and sacks, forced fumbles. |
| Baselines | Missed-tackle rate (model 0.25, elite 0.10; NFL ~12% / ~5% estimates are lower because the game's contest is coarser), yards per coverage snap (model 2.0, elite 0.8; NFL ~0.9 estimate), run-stop win rate (model, shared with DL). |
| UI | The text row now shares the height with the field so long choice rows do not squeeze the assignment text out. |
| Tests | League sim unchanged (completion 66.7%, 4.42 ypc, sacks 6.7%, 2.01 points per drive); smoke test passes for all three slots; no LB gaps in the involvement check except one pass combo. |

Known: LB_M and LB_R rarely make the tackle (only the free and support defenders have a tackle contest); stops after a won fit stand in for tackles. Next: **CB**.


---

## 16. CB slice: DONE (playable: CB_L, CB_R)

| Item | What exists now |
|---|---|
| Role | `scripts/roles/cornerback_role.gd` (defense): coverage rep on every pass (man or zone from the DC call), a receiver-block fight on runs, the after-catch tackle contest. Own assignment text, grades (coverage, run support), recap and live stats. |
| Choices | `cb_man` (mirror / press-jam / off-bail / trail) or `cb_zone` (sound / squat on short / sink deep / click-and-close), edge vs the receiver's profile (burner vs technician); `cb_route` (read-driven: he reads his receiver's route as short / vertical / breaking, then jumps it, stays over the top or mirrors); `cb_gamble` (disciplined / gamble / play safe: interception odds, explosive-allowed multiplier, completion and pass-interference risk through `run_fx` keys `int`, `exp`, `comp`, `pi`); `cb_support` (fight / spill / contain / shed and tackle) on runs. |
| Engine | `ctx.human_slot` marks the human's slot so effects only apply when he is the defender the QB threw against. Pass interference: new defensive penalty (`res.penalty_kind = "pi"`, spot foul up to 25 yards, automatic first down); animated flag. Truth source `route_family` from the receiver's route type. |
| Flavored channel | **Target avoidance** (`ctx.avoid`): wins and breakups make the QB skip the corner in his progression (up to 40% per pass); losses and burns make him complete more to the corner's man. |
| Credit rule | Only the defender whose coverage matchup the QB actually threw against is credited with the target, completion, yards, PBU or INT (hook-zone and decoy reps are not). |
| Baselines | Completion % allowed (model avg 0.74, elite 0.60), yards per coverage snap (model avg 1.6, elite 0.7): measured over the six teams; the NFL references (~60-65% and ~0.9) are lower because most targets in this model go to open receivers. Run support: model 0.5. |
| Tests | League sim: completion 67.8%, 7.37 ypa, sacks 6.75%, 2.03 points per drive (six teams); smart play averages about +5 grade over default; smoke passes; no new gaps. |

Next: **S** (the last position).


---

## 17. S slice: DONE (playable: S_F, S_S) - every planned position is now built

| Item | What exists now |
|---|---|
| Role | `scripts/roles/safety_role.gd` (defense). Reps: deep help over the top (`help`), man / zone coverage when the call assigns him a receiver, run support (block / alley chase / tackle contest), after-catch tackle. Own assignment text, grades (coverage, deep help, run defense), recap and live stats. |
| Deep-help rep | New inert-by-default `help` matchup (`s_deep_help`): the free safety is over the deepest read, the strong safety the next one. **For every team**, a safety who wins it cuts the explosive-pass chance on that receiver by 18%, one who loses it raises it by 10% (the plan's "deep help lowers the explosive chance"). Closes the last S involvement gaps; the involvement check now shows only one pass combo (LB_M) uncovered. |
| Choices | `s_key` (read-driven: run / pass / play-action; play your keys / break early / stay deep / rotate), `s_help` (play the middle / bracket the top receiver / rob the intermediate: `exp`, `comp`, `int` effects when his help rep wins on the target), `s_run` (keep leverage / fill fast), `s_tackle` (form / secure / take a shot: forced-fumble odds), and in coverage the corner's `cb_man` / `cb_zone`, `cb_route` read and `cb_gamble`. |
| Flavored channel | **QB hesitation** (`ctx.hesitate`): deep throws are slightly less explosive (5% per point) and more intercepted (0.6 points per point). |
| Tackles | A breakaway run of 6 or more yards with no named tackler is ended by the free safety (last line of defense), so S stats and the animation agree. |
| Animation | The help safety shadows his receiver over the top (tighter if he wins) and the "bracket / rob / break early" captions. |
| Baselines | S: yards per coverage snap, help win rate (0.5), run-stop win rate (0.45), missed tackle rate: all model values. |
| Tests | League sim: completion 67.7%, 4.38 ypc, explosive 7.9%, 2.03 points per drive; smart play averages about +5 grade over default; smoke tests and the animation audit pass. |

All eight position groups (OL, TE, WR, RB, DL, LB, CB, S) are playable.

**Missed-tackle baselines (re-measured after the "only if it led to a gain" change).** `tools/missed_baseline.gd` (6 teams, every slot, 6 games each, no human choices): LB_L 23%, LB_M ~6% (floored to 10%), LB_R 8%, S_F 8%, S_S 65%, CB_L 21%, CB_R 27%. The contests are very uneven by slot, so LB and S grade against per-slot values (`missed_tackle_rate_<slot>` in data/baselines.json). Also: a defender whose block the offense won (an OL block, or a receiver block the offense won) can no longer be blamed with a missed tackle or named the tackler.

**Deep help now affects the catch (S slice follow-up).** A safety who wins the deep-help rep on the target lowers the completion chance by 10 points (14 on deep throws) and raises the interception chance by 1.2 points; one who loses it raises the completion chance by 3 points. Bracket adds -5 points of completion for the human. Re-tuned: pass explosive rates x1.25 with a shorter tail (11), interception base 0.07 / 0.125. League sim: completion 66.5%, 7.4 ypa, 4.43 ypc, sacks 6.4%, INT 2.1%, explosive 8.7%, 2.06 points per drive.

**NFL-style defensive stats (tackles with assists, half sacks, PD, FF, FR).** The resolver now names the play's tackler and up to two assisters (`res.tackler_slot`, `res.assist_slots`); a shared tackle is an assist for each man, otherwise a solo. About 17% of tackled plays are shared (24% on a stuff or a gain of 8+). Sacks carry `res.sack_credits` (1.0, or 0.5 each when shared); `res.forced_by` / `res.recovered_by` credit forced fumbles and recoveries. Who tackles when no contest names him uses weights by gain (linebackers on short gains, safeties and corners on long ones), and a defender who won his block is free to make the play (one the offense blocked is not). Completions also name a tackler (the target's cover man unless the receiver beat him after the catch). `StatTracker` keeps SOLO / AST / TFL / STF / SACK / PD / INT / FF / FR per player; `tools/def_leaders.gd` prints the leaderboards. Per team per game: about 61 tackles (38 solo + 23 assists), 2.6 sacks, 6.8 PD, 0.6 INT, 0.7 FF, 0.5 FR. The defender roles (DL, LB, CB, S) show "N tackles (X solo, Y assists)" and half sacks in the live panel and the recap.

**Tackle distribution tuned to the 2025 NFL tables.** Root causes of safeties leading the tackles (measured with `tools/tackle_root.gd`): the middle linebacker has a block rep against the center on every run and the offense wins it 70% of the time, and a defender whose block the offense won could not be named tackler or assister; he also never tackled after a catch (a hook-zone assignment counted as "covering someone else"). Fixes: a blocked defender stays a candidate at a reduced weight (LB_M 0.7, other linebackers 0.4, DBs 0.3, linemen 0.1), the middle linebacker has the highest weight on short and medium gains, and a hook-zone linebacker may make the tackle after a catch. The animation shows such a tackler as the man who shed the block late. Tackles + assists per team game by slot: LB_M 9.9, LB_L 8.6, LB_R 7.9, S_S 8.2, S_F 5.3, CB 5-6, DE 1.3-3.0. Known gap: linebackers lead the passes-defensed table (they cover the back and tight end, who are targeted often); the NFL table is all DBs.


---

## 18. Zone coverage by landmark and throws into traffic (2026-11-25)

Before: a zone call was a fixed receiver-to-defender map (`cover_map`) rolled with zone ratings, and the animation had zone defenders shadow their receiver like man coverage. Now:

| Item | What exists now |
|---|---|
| Zone shells | `data/playbook.json` `zone_shells`: per zone call (cover 3, cloud, buzz, cover 2, tampa 2, cover 4, cover 6) each zone defender owns a landmark `[depth, lateral, half-depth, half-width]` in yards. A call names its shell with `"zones"` (inherited, so blitz and disguise variants use cover 3's). A defender who rushes (`pass_pairs` without a drop mod, `extra_pairs`) hands his zone to the nearest spare defender; the strong safety's zone mirrors to the side he lines up on. Man calls are unchanged. |
| Who covers a route | `PlayResolver._setup_zones / _catch_point / _zone_assign`: the route's catch point (depth from the read, lateral from the receiver's alignment and `zone_model.route_lateral`) belongs to the zone defender whose landmark is nearest; he gets the `route` / `route_rep` rep (zone ratings). One defender can own several routes, a receiver in no one's zone goes to the nearest. `ctx.zone_map` (receiver -> defender) makes `PlayContext.cover_def` follow it. A call's fixed assignments stay (a lineman dropping to the flat, a coordinator's mismatch). The built-in "hook" rep is gone in zone calls; a corner nobody entered gets a `keyed` rep on his own receiver. |
| The window | Every other zone defender whose zone the catch point also falls in (distance in landmark units <= `window_edge`) is waiting in the window (`meta["window"]`); the deep-help safety who won his rep counts too. `_window_of` weights each by closeness and zone coverage. |
| Throws into traffic | `zone_model`: completion drops `window_comp_pen` per waiting defender (max `window_comp_pen_max`, a floor `window_floor` + the QB's accuracy and the receiver's hands above 85 keeps the "perfect throw, amazing catch" rare completion), the interception chance on a miss rises `window_int_boost` per waiting defender, and the QB with good processing sometimes looks off a receiver who is open on his rep but crowded (`see_crowd`). |
| The interceptor | `PlayResult.int_by`: the pick goes to the covering man or any waiting defender, weighted by closeness and ball skills (`int_pick_skill`). Stats (INT and PD), the CB / LB / S role tallies and momentum notes, the log line and the animation all follow `int_by`. `res.crowd` / `res.window_slots` carry the window. |
| Animation | Zone defenders drop to their landmark and sit; the owner of the thrown route shadows him from there, the others who own a route stay with him through the zone, anyone waiting in the window breaks on the ball and the interceptor reaches it. Man defenders still shadow. |
| Switch | `zone_model.zones_on` false turns the whole thing off (the old fixed maps). |
| Tools | `tools/zone_check.gd` (route owners per call, window sizes, completion / interceptions by crowd), `tools/zone_anim_dump.gd` (one play's defender tracks). |
| Measured | `tools/sim.gd -- 300` zones off vs on: completion 65.3 -> 64.6, yards per attempt 7.30 -> 7.22, interceptions 2.32 -> 2.37 %, yards per carry 4.28 -> 4.25, sacks 5.92 -> 5.84, points per drive unchanged. About 1 in 4 pass throws has someone waiting; those complete about 5 points less often and about half of their interceptions go to the waiting defender. |

**Man coverage double teams (2026-11-25, follow-up to section 18).** Man calls now use the same window: `free` names a shell in `zone_shells` (`man1`: the free safety in the deep middle; `man2`: both safeties as deep halves) for defenders who are not on a man and not rushing, so a throw into their landmark has them waiting. `doubles {p, by}` on cover 1 man, 2-man (and the bear front call) lets the DC double the best receiver (highest route rating among the reads) on that fraction of snaps, scaled by his adaptability: the listed safeties / the Mike go on him (`ctx.double_on`, `ctx.double_by`). The doubling safeties get their `help` rep on him, a doubling backer a `keyed` rep, and the play log says "X is doubled". Doubling defenders are waiting in that receiver's window with a much larger completion penalty (`double_comp_pen`, cap `window_comp_pen_max` + `double_comp_pen_extra`); interceptions on a doubled throw go to a waiting defender most of the time. The animation puts the safety over the top and the backer underneath. `tools/zone_check.gd` prints how often each man call doubles and completion / interceptions for doubled throws.

**Pass-protection double teams (2026-11-25).** `rules.double_team` in `data/playbook.json`, `PlayResolver._apply_double_team`, `PlayContext.dbl`. On a share `p` of pass dropbacks (scaled by the OC's adaptability and by how dangerous the rusher is) the OC doubles the rusher with the best chance to win his rep (at least `min_threat`): the neighbour in `adj` helps him (`bonus` rating points for the doubled blocker). A neighbour whose own man is dropping into coverage (a pairing with a drop mod, usually the center on the Mike) helps for free; any other leaves his man, whose rep then loses `leak` points (the blitzer / rusher who comes free where the line doubled), and only if his man is at least `min_gap` less dangerous. The play log says "X beats the double team" or "X comes free where the line doubled Y", the matchup texts tell the blockers, and the animation has the free helper slide over and a caption for both kinds. About 16% of dropbacks are doubled (63% of those for free; the guard is doubled most). Calibrated with `pass_comp_shift` 0.049 -> 0.043 and `sack_shift` -0.022 -> -0.016 because a double team makes protection a little better overall: `tools/sim.gd -- 300` now 64.6% completion, 7.28 yards per attempt, 5.98% sacks, 2.27% interceptions, 2.08 points per drive. `tools/dbl_check.gd` prints how often, who is doubled / helps, and the win rates. Not modelled yet: a tight end or back chipping the edge rusher (the only helper for a tackle is the guard), and the DC reacting to a double with a blitz.

---

## 19. Pre-snap information and reads rework (2026-11-25)

Problem: the card showed both coordinators' calls, the scheme edge, the defender's exact assignment and the matchup odds, so a noisy "read" ("a run is coming" on four verticals) contradicted facts already on screen, and the choice groups offered gave the play type away.

| Item | What exists now |
|---|---|
| Hidden call | The card shows only YOUR side's call. The other side's call and the scheme-edge line are hidden until the snap (`main.gd` `_refresh_presnap`, `_scheme_line`, `_your_plan_adj`); formation, personnel, motion, package, front and the defensive alignment on the field stay visible as cues. |
| Defenders do not know the play | `PlayerRole.hides_play()` (defense). The card shows what the CALL asks of him (`call_job`: rush / cover / help / drop, `presnap_text`), not the matchup: the foe card, the odds and the field highlight are hidden until the snap. The groups offered are every group that could apply, tagged "if it is a run / a pass" (`presnap_groups` in the DL, LB, CB and S roles); only the group that matches the actual rep is applied (`find_group` still uses the rep's groups). Read ids no longer depend on the play. `_setup_zones` now runs on run plays too so a call-based answer never depends on the play. |
| Reads from cues | `ChoiceBook.make_look(..., cues=true)` (human roles only; AI centers keep the old random-flip read so the league calibration does not move). `cue_model` in `data/choices.json`: run / pass / play-action = naive-Bayes weights over quarterback depth, formation, personnel, down and distance, field zone and motion (fitted from simulated snaps with `tools/cue_fit.gd`, merged by `tools/cue_apply.py`), plus a pre-snap tell (`tell`: about half the snaps, usually honest, play-action shows the run). Defense calls: he picks up the shell (safeties deep), box, man / zone and pressure looks (`call_look`, from the call's tags) and guesses among the calls that fit; man / zone reads and route-family reads use their own tells. Each cue is noticed with a chance scaled by his read accuracy (awareness / vision). The hint says what he saw ("You see: shotgun, trips left, 3rd and 7, linemen sitting back"), then what he makes of it, and for a defense read which other calls it could be. |
| Measured | `tools/cue_check.gd`: correct reads at awareness 55 / 75 / 95: run/pass reads 56-68% (before: about 55-93% random), call reads 72-84%, route reads 71-90%; and 0 of 1,056 role / call / play combinations differ between a run and a pass on the defender's card. UI smoke runs as LB, S, CB, DL and OL pass. |

**Follow-up (technique choices need an opponent).** A style-based technique ("Man technique vs TECH type") is a blind guess if you cannot see the player, so the card now shows the man the CALL ties a defender to (`PlayerRole.call_foe_slot`: the man he covers, in a zone the receiver lined up across from him, the blocker across from him when the call sends him after the quarterback), with his key stats in the assignment, and the technique bonuses are computed against that man both on the card and when applied (`apply_style` / `presnap_style`). A defender with no set man (a deep safety) gets no style edge (balanced), so nothing hidden decides the choice. `tools/cue_check.gd` checks that the shown bonuses equal the applied ones (743 compared, 0 differ).
Zone calls (follow-up): in a zone the 'opponent' is the receiver lined up nearest the defender's zone landmark (call_foe_slot); technique bonuses use that man on the card and when applied.

## 20. Fewer clicks per snap: sticky choices and stances (2026-11-25)

`main.gd` keeps a stance (`coach` / `conservative` / `balanced` / `aggressive`, default balanced) and your own technique picks (`picks`) from snap to snap (they reset when you change spot or start a game). On every snap each group gets your own pick if you made one (technique groups only), else what the stance picks, and it is applied before the card opens, so a normal snap is one click: Snap. `data/choices.json` `stances.picks` says what conservative and aggressive pick in each of the 31 groups (balanced = the group's default); `ChoiceBook.stance_pick` / `coach_pick` do the rest. The coach's call follows your read (the option the matrix scores best against what you BELIEVE you saw, so a wrong read gives a wrong call), or for a style-based technique the option with the best rating against the man shown on the card, nudged away from stamina-heavy or flag-prone options. Read groups are never kept from snap to snap (the read changes every play); a stance still sets them. Checks: `tools/stance_check.gd` (2,662 groups: 0 invalid picks; the coach follows the read in 784 of 784 read groups), `tools/sticky_check.gd` (real UI: stance and a pick carry over 5 snaps).

## 21. Big hits over the middle (2026-11-26)

`rules.big_hit` in `data/playbook.json`, `PlayResolver._big_hit`, `PlayResult.big_hit`. A pass that was about to be completed short or intermediate within `mid_y` yards of the middle can be knocked loose by a linebacker or safety who is there (the man covering the receiver, one waiting in the window, the help safety): an incompletion, a pass defensed for the hitter. The chance is `p` with a hitter, times pressure (a hurried, floating ball), a forced throw (the receiver did not win his rep), the number of waiting defenders, the quarterback's accuracy, the receiver's hands, the hitter's tackling and strength, and `choice_mult` when the human hitter picked "Big hit / strip" (LB) or "Take a shot" (S). Log line, animation (the hitter arrives, the receiver goes down, the ball pops out), recap row and momentum note for the LB and S roles. About 1.2% of pass attempts (1.65% pressured, 1.0% clean), two thirds by linebackers; `pass_comp_shift` 0.043 -> 0.054 to offset. `tools/hit_check.gd`. Not modelled: a defenseless-receiver flag, a hit that rattles the receiver without knocking the ball loose.

## 22. Skip to my snaps (2026-11-26)

For a backup or role player: `main.gd` `_skip_to_my_snap()` plays the game on without animation (execute + apply_result, so stats, fatigue, substitutions and the ledger count as normal) until the user's player is in a snap again or the game ends, then shows that snap's card. Two controls in the career game's speed row: a checkbox "Skip to my snaps" (remembered between games: `main.skip_pref`) that skips whenever he is out of the snap, and a button "Skip to my next snap" shown while he is out of a snap. The log gets one line, "Skipped N plays (from <status>)", with the scores, turnovers and any substitution that involves him. If he is never in again the skip runs to the end of the game and the recap. `tools/skip_check.gd` (quick game as a safety: 10 skips, each stopped at his next snap or the end), `tools/skip_career_check.gd` (a career game, option on: first snap after 10 plays, whole game played, skip line in the log).

## 23. Injuries (2026-11-26)

Data: `data/career/injuries.json` (rates, the 15 injuries, position weights, recovery weeks per calendar step, rehab, practice injuries, known injury-prone players). Engine: `InjuryModel` (per-snap hazard = `base_hazard` x position exposure x the player's fragility x age x tiredness x involvement in the play; one roll per snap, victim by hazard, injury by share and position weight), `Team.injure / series_tick` (a hurt player leaves the field; a stinger sits out one or two series and comes back), `GameState` (`injuries_on` in career games, `injury_events`, lines in the play-by-play, "INJURY: ..."; Quick Game has none). Career: `InjuryCare` (applies the events to records, injured reserve, recovery by the weeks a calendar step stands for, rehabilitation, return with rust and a few games of higher risk, a lasting loss after ACL / Achilles / tendon tears, roster upkeep, free-agent pool upkeep), `TeamRoster.ir_ids` (not part of the 53), the depth chart skips the hurt, `CareerState.advance()` ends each calendar step with `InjuryCare.step_done`.

**Rates** (tools/injury_check.gd, 150 games: stinger 0.90 / light 0.97 / moderate 0.52 / season-ending 0.17 per team-game against targets 0.80 / 0.90 / 0.45 / 0.17, then `base_hazard` lowered 10%): about 1.5 time-loss injuries per team-game, about 12 IR placements per team per season including practice and preseason injuries (the NFL's 2025 figure).

**Types:** stinger (a series or two, no record), light (1-2 games), moderate (4+ weeks, injured reserve), season-ending (torn tendons, 24-44 weeks; late in a season they carry into OTAs, camp and preseason because the offseason steps stand for weeks).

**Rehab:** while hurt the only practice option is Rehabilitation (weekly blocks, OTAs, camp); a full week of blocks speeds recovery by 36%, the club's staff gives everyone else half of that; a hurt player is inactive (his team plays without him in the regular season and the playoffs) and the weekly coach evaluation skips him. On return: `rust_games` of lower readiness, `reinjury_games` of higher risk (less after full rehab), and the lasting loss after the worst tears (ACL speed -2, Achilles speed -3, tendon strength -1).

**Injury-prone players:** `InjuryModel.fragility_for`: a hidden lognormal multiplier (about 0.4-2.8, mean 1) from his id, or the seeded value for known real players (data file, from my knowledge up to 2025: Tagovailoa, McCaffrey, Chubb... injury-prone; Mahomes, Allen, Kelce... durable). The user's own player gets a vague scouting note on his page. Normalised so the league rate stays on target.

**Free agents:** cut-downs and unsigned prospects already left free agents in the pool; now they are used: when a team is short (injuries, IR) it promotes from its practice squad, then signs the best healthy free agent of the position, and if the pool has nobody a street free agent (about 55 overall) is created. The pool ages and develops once a year and is capped per position group (the worst retire) so the save does not grow without end.

**My team page:** the career hub's "My team" (`StatsTableScreen` in `my_team` mode), a dashboard in the style of the player page: a header (team badge, division place, next game, record, point differential, cap space), tiles for the season, the front office and payroll, and the starting units ranked against the league, then the squad: roster, practice squad and injured reserve toggles, position chips, an overview table (ability and potential stars, role, contract, games, grade pill, snaps) and every stats category; injured players are tagged and shown in red.

Tools: `injury_check.gd` (rates by type, position and injury), `injury_career_check.gd` (a season of injuries: IR, upkeep, depth charts, recovery), `injury_user_check.gd` (the user's injury start to finish), `team_page_check.gd`.

## 24. Animation audit of out-of-position players (2026-11-26)

`tools/oop_anim_check.gd` swaps players between defensive slots (a free safety at corner, a corner at safety, a linebacker at safety, ...) and audits every pass play x call for defenders who cross the field (more than 26 yards of lateral travel), teleport (over 12.5 yards per second) or start a man call a huge distance from their man. The out-of-position players behaved like the natural ones (alignment is by slot), so the problems were general. Causes found and fixed:
- **Tacklers from the far side:** the resolver chose the tackler of a catch by depth only, so a linebacker on the left could "run down" a receiver at the right sideline. `PlayResolver._catch_y / _near`: the weight of a tackler or assister falls to zero beyond 17 yards of lateral distance, and when the route's own man is on the far side whoever lines up near the catch makes the tackle.
- **Deep help across the field:** the deep-help safety took the deepest read wherever it was; now the deepest read he can reach (15 yards of lateral distance) comes first.
- **A zone safety lined up on a slot receiver on the other side** and then crossed the field to his half: a zone safety keeps his side (`_apply_formation`); a man defender on a back lines up on him instead of 13 yards deep.
- **Zone defenders followed a receiver out of their zone:** `PlayAnimator._in_zone` keeps the shadow inside the zone (x1.35).
- **A final "converge to the tackle" step** used the wrong clock (`t_last`), a doubling linebacker could run to the far sideline (a backer only doubles a receiver within 12 yards of the middle), and a shade move was applied after the last keyframe.
Measured over 15 scenarios x 1,936 animations: crossing 71 and teleports 90 in 29,040 (0.2-0.3%); the old role audit: teleports 322 -> 46, man gaps at the snap 34 -> 0.

## 25. Average game rating (2026-11-26)

`GameRating.rate(pos, counters)` gives every player a 0-99 rating for one game (an average player about 65, spread about 9) from what the ledger counted: reps against the average player of his position plus his box score (passer rating for quarterbacks, yards per carry and carry wins for backs, route wins, catches and yards for receivers, pass-block and run-block win rates for linemen, pressures, sacks and tackles for line and backers, coverage and takeaways for defensive backs). `GameLedger.absorb_box` stores it per game as `rating_t` (tenths, so saves reload identically) and `rating_n`; the user's own games use his real role grade instead (`CareerSeason._use_real_grade`). The season line on every record gets `rating` (the average). It is shown as RTG in the player stats table (every category) and the overview of "My team", on the player page's season table (with a career average), in the career summary and in the season wrap-up's "your season". `tools/rating_check.gd` prints the mean and spread by position; the constants in `game_rating.gd` are tuned with it.

**Follow-up (depth chart stand-ins).** When a depth chart slot has no healthy natural player (injuries), the stand-in comes from the groups that can play it (`TeamRoster.SUBSTITUTES`: a tight end slot takes a receiver or back, never a quarterback), healthy players first. Found when a backup quarterback showed up as a receiver in a game.


### Game rating, follow-up: role grades for everyone
GameLedger now puts a shadow PlayerRole (strict_snaps) on every non-QB player per position he plays and grades him with role.grade(), the same grade the human gets; snap-weighted if he plays two positions. GameRating (box-score estimate) is kept only for quarterbacks (no role). Cost: league games ~1.4x slower. Means about 63-68, sd 7-16 by position (tools/rating_check.gd).


### Animation: pursuit and tackle geometry (2026-11-26)
Runs: unblocked defenders chase the carrier where he is NOW (`_chase`), on the side they come from (fanned out, never stacked behind him; one still in front of him stays in front). The tackler closes on the carrier and wraps up on his approach side (`_hug_for`): a safety from downfield in front, a lineman shooting through from behind. Pass completions: a free tackler holds until the catch, then breaks at full speed. A credited breakup puts the defender at the ball (`_arrive_at_ball`); the resolver only credits one who could reach it (`_can_reach_ball`). Checks: tools/run_flee_check.gd, pursuit_pace_check.gd, converge_check.gd, pbu_check.gd, pd_rate_check.gd.
