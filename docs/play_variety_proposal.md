# Proposal: a wider, more NFL-like play variety

Inspired by the diagrams in `/reference` (base runs, route concepts such as flood / deep in / cross / flagpost / drive / shallow cross / x-rub / choice routes, the 0-blitz and switch-blitz sheets, and the 3-4 / coverage / dime / goal-line alignment index).

## Where we are

12 offensive plays (6 run, 6 pass) against 6 defensive calls; every play uses a fixed base alignment (11 on the field, only the personnel / package swaps change who stands where); the defense is always a 4-3 shell; blitzers come only from `extra_pairs` (LB). The scheme-advantage matrix is hand-authored (12 x 6 numbers, double-centred).

What blocks variety: (1) no formation layer (no trips, twins, bunch, empty, stacks, wing, I / offset / pistol); (2) a tiny route library (11 route shapes); (3) defensive calls are hand-written dictionaries; (4) the scheme matrix does not scale (25 plays x 18 calls = 450 numbers).

## Principles

- Everything stays data-driven (`playbook.json`) and verified by the same tools (sim, involvement check, animation audit, role checks).
- Every slot keeps a rep on every snap (the involvement check runs over every formation x call).
- League numbers stay calibrated to the NFL after each phase (completion, ypa, ypc, sacks, explosive rate, run / pass mix, blitz rate).
- One phase at a time, with a playtest between phases.

## Phase 1 - Foundation (formations, routes, call logic)  [size: L]

1. **Formation layer.** `formations` in the playbook: alignment of every skill slot (WR1-3, TE, TE2/3, RB, FB, QB depth: under centre / shotgun / pistol) plus the strong side. Initial set: 2x2, 3x1 trips (both sides), twins, bunch, empty, tight / wing, I-form, offset, pistol. A play lists the formations it can run from; personnel (11/12/13/21/22) x formation both choose who is on the field and where.
2. **Defensive reaction to formation.** The DC reads the formation (this is the "possible checks on field" idea in the reference): trips -> rotate / bracket, empty -> nickel or dime, tight sets -> base or bear. Cover maps become a function of (call, formation) instead of one table per call.
3. **Route library.** Add the route shapes the references use: spot / hitch, corner, fade, stick, texas / angle, swing, whip, shallow / drive cross, choice, option, wheel variants, screens (WR, TE, slip). Each is a polyline in the animator plus a depth class and an explosive profile.
4. **Attribute-driven scheme matrix.** Give every play and call a small set of tags (beats man / zone, vs blitz, short / deep, run gap and strength, needs a clean pocket...) and compute the advantage from the tags, with optional manual overrides. This removes the 450-number table and the manual double-centring.
5. **Situational calling.** The OC and DC choose by down, distance, field zone (red zone, backed up), score and clock, not just distance. Targets from the NFL: about 58% pass, 70% shotgun, 60% 11 personnel, 55% zone / 45% gap runs.
6. **Tooling.** Involvement check over every formation x call; audit by formation; per-concept efficiency report (yards per play, success rate, explosive rate by concept) against NFL ranges.

## Phase 2 - Defensive variety  [size: L]

- **Coverage families:** cover 3 (sky / buzz / cloud), cover 4 quarters (match), cover 2 and tampa 2, cover 2 man-under, cover 1 / man free, cover 0, cover 6.
- **Fronts and alignments:** 4-3 over and under, bear / goal line, a 3-4 look (an alignment and assignment variant over the same 11 slots, like nickel / dime) and the goal-line sets from the reference.
- **Blitzes (non-simulated):** corner blitz, safety blitz (strong / free), A-gap and double A-gap, edge blitz, fire zone (zone blitz with a lineman dropping), and the 0 / switch families in the reference. Each is a call with `extra_pairs`, the blitzer's rep against a specific blocker or the back / tight end, and the hot-route and sight-adjust consequences.
- **Roles:** DBs get a blitz rep (reusing the rush / blitz choice groups), linebackers and safeties get blitz-aware assignment text; the involvement check protects every slot.
- **Simulated pressures** (the big separate category: disguised rushers, creeper, drop-eight, pre-snap rotation) are deliberately left for a later phase.

## Phase 3 - Run concepts  [size: M]

Add: counter and GT counter (a guard pulls, a tackle kicks), trap (BOM / slice trap), lead and delay draw, strong / crack toss and quick pitch, stretch (outside zone variants), duo, power-O, QB read option / keeper, a second jet-motion variant. New blocking assignment types: pull (kick-out / lead), trap, crack. Zone and gap runs get different fits against each front (this feeds the tackle distribution work).

## Phase 4 - Pass concepts  [size: L]

Flood, smash, curl-flat, four verticals, flagpost, deep in / dig, levels, shallow crosses and mesh variants, drive (the Detroit / Chicago diagrams), triangle read, choice / option routes, x-rub (rub concept: the defender in man coverage takes a penalty), spot, snag, wheel / swing to the back, texas / angle, boots and play-action variants, WR / TE screens and slip screens. Each has an ordered progression, a check-down, and trips-specific versions. Goal: 20+ pass concepts and 12+ run concepts, with the pass concept mix and target distribution looking NFL-like (WR 60%, TE 20%, RB 20%); this should also relieve the linebackers' passes-defensed lead.

## Phase 5 - Motion, shifts and simulated pressures  [size: M-L, later]

Pre-snap motion (jet, orbit, fly, return), shifts that change the defensive call, and the simulated-pressure category.

## Order and checkpoints

1 -> playtest -> 2 -> playtest -> 3 -> 4 -> 5. After each phase: league sim vs NFL, involvement check, animation audit, a role check per position group, and a refreshed leaderboard.

## Decisions (answered)

1. 3-4 look: alignment variant only, in Phase 2. 2. Tag-driven scheme matrix: yes. 3. Formations and routes before new calls: yes. 4. QB depth in Phase 1: yes.

## Phase 1 status: BUILT (awaiting playtest)

- **Formations** (`data/playbook.json` "formations"): ace (legacy look), doubles 2x2, trips right / left, bunch right, empty (3x2), pistol, singleback under center, I-formation (21/22), double tight (12/13/22). Each lists its personnel, play types, weight, tags, alignment by base slot, the DC's package answer and call preferences, and small rating effects. Every play lists the formations it can run from. `ctx.formation`, `ctx.qb_class`, `ctx.fx`.
- **QB depth** ("qb_depth"): under center, shotgun, pistol (run yards, pass protection, sack shift, play-action sells better under center).
- **Defense reacts**: the DC picks the package from the formation (trips and empty bring nickel / dime), likes or dislikes calls per formation, defenders line up on the receivers they cover (a safety or linebacker walks out to a detached slot), the free safety shades to the trips side, and a blitzer's blocker is swapped when the tight end / back is split out.
- **Routes**: corner, fade, spot, stick, texas, swing, whip, shallow, choice added to the animator and the read families.
- **Tag-driven scheme matrix** ("scheme_model"): play tags x call tags with rules, double-centred at load; the old table is kept as `scheme_legacy` (print both with `tools/scheme_table.gd`).
- **Situational calling** ("situations"): down, distance, field zone, score and clock rules tilt the OC's plays, the formation and the DC's calls. Pass rate by situation (sim): 1st and 10 53%, 2nd and long 61%, 3rd and long 80%, 3rd and short 50%.
- **Calibration** (150-200 games): 4.49 ypc, 64.6% completion, 7.28 ypa, 6.4% sacks, 58% pass, 8.6% explosive, 2.10 points per drive. Two league knobs were needed: `pass_comp_shift` -0.04 and `sack_shift` -0.02, because the old calibration leaned on screens being ~15% of snaps (screens now ~9%).
- **Tooling**: `involvement_check` covers every play x formation x personnel x package x call; `anim_audit` picks a random formation (arg 4 forces one, e.g. ace); `sim` prints the formation / personnel / QB-depth mix, each concept's yards per play / success / explosive rate, completion by concept and formation, and pass rate by situation (`-- 100 x` skips the coordinator experiment); `scheme_table`; `form_shot` takes a formation argument for a screenshot.
- Fixed on the way: a linebacker with no rep on a screen against Cover 0 now gets a pursuit rep.

Open after Phase 1: the formation fx values are small and deliberately league-neutral; concept efficiency (power 5.1 yards per carry vs inside zone 4.0, screens 3.2) should be looked at with the playtest; PD leaders still LB-heavy.

## Phase 2 status: BUILT (awaiting playtest)

- **18 defensive calls** (was 6). New coverages: Cover 3 Cloud, Cover 3 Buzz, Cover 4 Quarters, Tampa 2, 2-Man, Cover 6. New pressures: Corner Blitz, Safety Blitz (strong safety), Free Safety Blitz, A-Gap Blitz, Double A-Gap, Edge Blitz (the old Fire Zone and Cover 0 stay). All are JSON (`data/playbook.json` "defense"), with tags that feed the scheme matrix. Calls may now inherit through a chain (Tampa 2 -> Cover 2 -> Cover 3).
- **DB blitzes** use the existing `extra_pairs` (the blitzer's rep is against the back / tight end next to him, or the quarterback escapes if nobody can reach him) plus a new `blitzer_mod` (a rating bonus for the man who comes free off the edge). The man he leaves is covered by a rotating safety (`cover_map`), so quick throws to that side are the answer (the scheme matrix gives `db_blitz` +1.0 vs quick, +1.5 vs screens).
- **Roles:** CB and S roles now handle a rush rep: blitz assignment text, outcome text, the same blitz-move choices a linebacker has (`lb_blitz`), blitz reps / wins / sacks in the tally, the live stat line and the recap, and sack momentum. A corner or safety the call took off his receiver still has a rep on run snaps (pursuit).
- **Fronts** ("fronts", "front_model"): 4-3 Over, 4-3 Under, 3-4 look (alignment variant over the same 11 slots: a tackle stands up as an edge rusher), Bear and Goal-line. A front sets alignments, who fits which blocker on runs (`run_front` overrides), a small `run_mod` and small play-vs-front rating rules. The DC picks it by package, formation (`front_pref`) and situation (goal line / short yardage bring Bear and Goal-line); a call can force one (stack_box = Bear). Shown in the pre-snap card and the play log (`ctx.front`).
- **Blitz pickup**: a back / tight end only picks up a blitzer who comes in near him (within ~9 yards); a blitzing corner on the far side of the formation is unblocked.
- **Animation**: far-out rushers (a blitzing corner) arrive in proportion to the distance and speed, the blocker slides over in time, deep quarterbacks (pistol / under) get extra run time, and a linebacker covering a split receiver does not fake a pass-rush engagement. The audit's teleport category went 436 -> 0; the other categories are at their Phase 1 rates.
- **Fixed on the way:** run-fit defenders stay in the box on run snaps (they no longer chase a split receiver and leave their block); a rotating safety lines up at safety depth; the human corner's "target avoidance" could skip the only route a pressured quarterback may read and crash the resolver (pre-existing, more frequent with DB blitzes); "Singleback, under center, under center" duplicate removed from the pre-snap card.
- **Calibration** (200 games): 4.41 ypc, 65.7% completion, 7.42 ypa, 6.4% sacks, 59.3% pass, 8.2% explosive, 2.22 points per drive. Blitz rate (5+ rushers) 26% of dropbacks, DB blitz 5.6%. League knobs: `pass_comp_shift` -0.05 (was -0.04, screens exempt) and `sack_shift` -0.03 (was -0.02), because the wider blitz mix adds pressure. Call mix: Cover 3 family ~25%, Cover 4 8%, Cover 2 family ~20%, man ~12%, Bear / stack ~12% (pre-existing: the DC's read picks it as the counter to runs).
- **Tooling**: `sim` prints the defensive call mix (completion, sack, yards per dropback, explosive rate, yards per carry by call), front mix, rushers distribution and the blitz / DB-blitz rate; `involvement_check` now also loops every front (20,610 combos, every slot has a rep); `role_check` prints a "DB blitz" line for corners and safeties; `form_shot` takes a call and a front.
- **PD leaderboard** (50 games): defensive backs now hold #1, #2, #4, #6, #8 and #10 for passes defensed; four linebackers are still in the top ten (Phase 1: linebacker-led). Re-check after Phase 4.

Open after Phase 2: Bear / stack_box still takes ~12% of snaps because the DC's read picks it against runs (pre-existing, ypc 1.9 against it); screens average ~2.7 yards per play and the man-coverage completion rate (~72%) is high (both pre-existing); the 3-4 look changes alignment and run fits only, not pass-rush assignments (simulated pressures stay for Phase 5); cover6's two halves are one shell (quarters / half is not split by field side yet).

## Phase 3 status: BUILT (awaiting playtest)

- **14 run concepts** (was 5): the old Inside Zone, Power, Outside Zone, Jet Sweep and Iso, plus **Stretch** (wide zone), **Duo** (double teams), **Power-O** (pull with a lead blocker), **Counter**, **GT Counter** (guard and tackle pull), **Trap**, **Draw** (delayed handoff), **Crack Toss** (pitch to the edge, receivers crack back) and **Zone Read** (quarterback keeps or hands off). All JSON in `data/playbook.json` with tags, formations and `sit` weights; the OC's share of runs was redistributed (class totals unchanged).
- **New blocking features** (data fields on a block): `def` (a specific defender: the tackle the guard traps, the end he kicks out, the backer a tackle leads into), `pull` (the blocker pulls: animated as a drop off the line and a run behind the others at his real speed; defender roles get "X is PULLING at you" text), plus play-level `wr_block_bonus` (crack blocks) and `carry.dir` / `carry.edge` (a pitch goes to the called side). A tight end split out wide blocks the man over him like a receiver.
- **Zone read** (`option` on the play): when the snap is built the quarterback keeps it with a probability from his mobility and the read end's run defense (about 31% in the sim; keeps 4.5 yards, handoffs 3.2). A keep swaps the play's carry for a quarterback carry (new `qb_run` matchup kind, mobility / power / processing), the back gets a fake-and-lead rep, and the read end is the unblocked man. Check with `tools/option_check.gd`.
- **Scheme rules** for the new tags (draw beats blitzes, counter beats flow and bear fronts, trap beats penetration, toss is hurt by edge pressure, option reads the end); **front rules** so zone and gap runs fit differently against Over / Under / 3-4 / Bear / Goal-line; **situations**: duo, trap and power-O at short yardage and the goal line, draws on 2nd / 3rd and long.
- **Formations:** trips and empty can now also run (draws). Every play lists its formations.
- **Calibration** (200 games): 4.42 ypc, 65.0% completion, 7.32 ypa, 6.6% sacks, 58.7% pass, 8.3% explosive, 2.13 points per drive. Run concepts 4.0 to 5.1 yards per carry (Power is the high end and most-used: 8% of snaps, 5.1 ypc). 1st-and-10 run weight raised (x1.5, pass x0.75).
- **Checks:** involvement 27,810 run / 11,520 pass combos, every slot has a rep; anim audit only shows the pre-existing categories (it now prints the offending plays per category); role checks for RB, OL, TE, WR, DL, LB, S and the UI smoke test for all eight groups pass. Fixed on the way: a tight end split out wide used to be sent across the formation to block a linebacker.

**Fixes after the first CB playtest (2026-11-24):**
- **Alignment:** a defender whose assigned receiver is more than ~9 yards away sideways at the snap now lines up on him, in every formation (before, only detached receivers pulled a defender over). A corner the coordinator's matchup swap put on the back or a second tight end now starts next to him instead of sprinting across the field. `tools/align_check.gd` measures it over every pass play, call, swap, formation, personnel and package: 0.18% of cover pairs are still far apart (all artificial swaps onto a defensive end).
- **"The quarterback picks on you":** target avoidance (built by winning or losing reps) used to do only half its job: losing raised the completion chance if he threw your way but never made him throw your way. Now, when avoidance is negative, the quarterback looks at your man first with probability 0.2 per point (cap 60%), and if your man was open but is not a read on the play he finds him anyway; the play log says "has seen enough: he goes right at you". A/B with avoidance forced to -2: targets for the same corner went 3.3 -> 7.8 a game. Human defender only for now.
- **Root cause found (for Phase 4):** a receiver is only thrown to if he is a read, and WR1 is a read on only 2 of the 7 pass plays (quick slants first, PA deep second; not on dagger, stick, mesh or the boot), so a star WR1 who wins every rep still gets few targets. Phase 4's full progressions (and an "open non-read receiver" rule for AI defenders too) should fix this; it also feeds the passes-defensed skew.

Deferred: the "second jet-motion variant" belongs with Phase 5 (motion: jet, orbit, fly, return); the passes-defensed leaderboard was not re-run (planned after Phase 4).

Open after Phase 3: Power gets picked and audibled to more than its share (8% of snaps, the highest ypc); duo / draw / toss samples are small (1-4% of snaps each); the quarterback keep reuses the play's run mean rather than having its own; run fits by front are modest rating rules, not a full gap-by-gap model.

## Phase 4 status: BUILT (awaiting playtest)

- **22 pass concepts** (was 7; 36 offensive plays in all with the 14 runs). New: **Hitches, Smash, Snag, Curl-Flat, Texas (Angle), Choice, Rub (Pick), Flood, Levels, Shallow Cross, Wheel, Boot Flood, Play-Action Crossers, Four Verticals, Flag-Post** (plus the original Quick Slants, Dagger, PA Deep, Screen, Stick, Mesh and PA Boot). Each has an ordered progression of 3-4 reads (depth, class, yards after catch, route), its own protection / sack / zone-vs-man route bonus, tags, formations (trips and bunch versions of flood / snag / smash) and **concept-specific decoy routes** (`decoys`: what the non-read receivers run, e.g. everyone goes deep on four verticals).
- **The rub** is a man-coverage bonus on the play (+5 man, -3 zone) plus tags (`rub`, `crossers`) in the scheme matrix. Scheme and situation rules cover the new tags (snag / rub / smash in the red zone and on 3rd and medium, hitches and choice in the two-minute drill, deep shots less at the goal line).
- **The quarterback finds an open man who is not a read** (the fix for "WR1 beats his man but is rarely thrown to"): a receiver who wins his rep dominantly can be inserted as the second read, with a chance from the QB's processing (8-45%, `open_find_scale` 0.7). It applies to every defender, human or AI; the human-corner "picks on you" rule from Phase 3 stays on top of it.
- **Target mix** (sim): WR 60.5%, TE 23.5%, RB 16.1% (NFL about 60 / 20 / 20); by slot WR1 26.6%, WR2 17.6%, WR3 20.5%, TE 19.3%. `sim` now prints it.
- **Coordinators:** a DC read / OC audible no longer always picks the single best counter; it is weighted toward the best ones (`COUNTER_SHARPNESS` 1.1), and the OC's audible respects down and distance. Without this the deepest concept monopolised every audible.
- **Calibration** (200 games): 4.23 ypc, 64.6% completion, 7.40 ypa, 6.4% sacks, 58.9% pass, 8.5% explosive, 2.08 points per drive. Knobs added: `pass_yards_scale` 0.92 (air + yards after the catch, screens exempt: the wider playbook has more medium-depth reads), pass explosive deep 0.225 / medium 0.055, 1st-and-10 run x1.65, 2nd-and-long run x1.3, DB blitz weights x0.7.
- **Passes defended** (50 games): seven defensive backs in the top ten (Marlon Humphrey 46, about 16 a season; Sauce Gardner 34) and three linebackers (Leo Chenal 34). Phase 1: linebacker-led; Phase 2: four linebackers.
- **Checks:** involvement 35,820 pass / 27,810 run combos, every slot has a rep; anim audit shows only the long-standing categories; role checks (CB, WR, TE, RB, S, LB) and the UI smoke test pass.

**Fix after the FS playtest (2026-11-24):** on a run a receiver is never assigned to block the free safety (a call or coordinator swap that puts him on a receiver used to hand that receiver a block rep against him, so he stood still waiting for the receiver to run over from the sideline). That receiver now blocks the corner on his side, and the free safety has a pursuit rep and runs to the ball. `tools/fs_check.gd` verifies it over 13,320 run snaps (0 receivers on the free safety, 0 snaps without a rep for him).

**Fix after the FS playtest, part 2 (2026-11-24): tackle assists on passes.** Assists on a completion came from a run-style distance table, so a linebacker covering the back at the line of scrimmage could share a tackle 40 yards downfield and the safety who had the receiver over the top got no special credit. Now a defender who is rushing or covering another receiver (a hook-zone linebacker excepted) is never an assist candidate, and the deep help on the target gets a moderate weight (+1.6, +1.2 more on 20+ yard catches) and a 34% assist chance on 12+ yard catches. First tuning (55% / +4) made free safeties collect far too many assists (131 in 50 games); retuned. `tools/assist_check.gd` (60 games): 507 completions of 15+ yards, 0 assists to a man covering someone else; the help safety got the tackle or an assist on 33% of the catches that had deep help. 50-game leaderboard: team assists per game 19.4 (was 21.4), top safeties about 30-35 assists per 17 games.

**Fix after the FS playtest, part 3 (2026-11-24): the safety running ahead of the receiver.** When the deep-help safety won his rep but the receiver he was over the top of still got an explosive catch (the ball going elsewhere or the receiver simply being better), the animation kept the safety a few yards ahead of the receiver all the way to the end zone, like a lead blocker. Now, in that case, he either slips (his dot turns gray with an X after the catch, with a "slips as X gets over the top" callout, about two thirds of the time) or takes a bad angle and ends up trailing ("takes a bad angle and X is gone"). `tools/help_anim_check.gd`: 27 such catches, 19 slips, 8 trails, 0 still ahead of the receiver.

**Fix after the MLB playtest, part 2 (2026-11-24): the second man on the back.** In Cover 3 the back's real cover man is the left linebacker (the route matchup the quarterback reads), while the middle linebacker gets a "hook zone: carry the back through your area" rep on the same back. That rep was a decoy that never touched the result, so the middle linebacker could win it dominantly, the ball could still go to the back, and the play-by-play only named the other linebacker ("Derrick Henry wide open on Leo Chenal"). Now, when the ball goes to the back and a hook-zone linebacker has a rep on him, he is the second man: if he wins his rep the throw is harder (-5 points of completion chance, -10 if dominant), the catch is smaller (-0.8 / -1.5 yards after the catch), big plays are less likely (x0.75) and **he makes the tackle** (the cover man can share it as an assist); the log reads "... open (Hitches on Leo Chenal) for 2 yards. Nick Bolton was in the area and closes on the catch." The same applies to screens: a defender who beat his screen block dominantly is the one who closes on the back. League numbers unchanged (160 games: 65.1% completion, 7.42 ypa).

Deferred: WR / TE / slip screens (the screen animation assumes a back going right; needs its own path); per-concept hot routes and sight adjustments against blitzes; a tackle-by-tackle "who is open" display. Open: four verticals / flagpost still gain more than their share against the bear front; hitch / choice routes show "defender on top of him after a won rep" slightly more often in the animation audit (curls sit down in the defender's lap).

## Phase 5 status: BUILT (awaiting playtest)

- **Pre-snap motion** (`data/playbook.json` "motions", "motion_model"): jet motion (a slot receiver crosses behind the quarterback), short motion (slot in tight), orbit (the back goes out wide toward the receiver-heavy side), tight end across the formation, and fly motion (the outside receiver crosses). The OC sends a man in motion on about 12% of snaps (more on quick / hot / perimeter plays and from spread looks, never on a screen or on the ball carrier). Defenders react to what the call is: **man coverage: the man covering him follows** (a linebacker follows the back wide, a safety follows the slot), **zone: nobody follows**, a safety rotates and the covering linebacker slides part of the way out, so the offense learns man or zone from the motion. Effects: a free release against man (+0.9 on the mover's route reps), +0.15 scheme points for the offense for the information, a lighter box when a linebacker follows on a run. A back or tight end moved out wide can no longer pick up a blitzer (the pickup falls to the next man or the quarterback). This is also how mismatches are made: in man coverage a linebacker (or safety) now ends up on a receiver.
- **Motion animation:** the pre-snap view shows the man where he lined up; the animation starts with a pre-snap stretch (about 1 to 2.8 seconds) in which he jogs to his spot and his defender follows, then the play runs as before. Callouts: "X goes in motion", "Y follows him: man coverage" / "Nobody follows: zone". The pre-snap card says the same.
- **Shifts** ("shifts"): about 10% of snaps the offense lines up in one formation and shifts to another look of the same personnel. The DC picked his package and front for the first look and re-checks with a chance from his adaptability; otherwise (about 30% of shifts) he is caught in the wrong package (+0.6 scheme points to the offense). Shown on the pre-snap card.
- **Simulated pressure and disguises** (4 new defensive calls, 22 in all): **Creeper** (crowds the line and walks the safeties up like an all-out blitz, then four rush and the rest drop into three-deep), **Simulated Pressure** (the weak-side end drops, a linebacker rushes instead), **Drop Eight** (three rush, eight in coverage; the linemen who drop get hook-zone assignment text and no rush rep), and **Cover 3 Rotation** (two-high look that rotates). A call can **show a different look** (`shows`): the center's protection read and the back's front read are built from what the defense shows, so a creeper looks like Cover 0 and a rotation looks like Cover 2; a correct read of the look is wrong about the call, and max protect against a creeper costs the offense (matrix: creeper slide +3, max -1).
- **Second jet variant:** **Fly Sweep** (the outside receiver crosses the whole formation and takes the handoff at full speed), sharing the jet's weight. 15 run concepts, 22 pass concepts, 37 offensive plays.
- **Phase 2 gap found and fixed:** the center's "defense look" read and the back's "front look" read only knew the original 6 calls, so for the 12 calls added in Phase 2 the hint was blank and the protection call had no payoff. All 22 calls now have hints and payoffs (`data/choices.json`).
- **Calibration** (180 games): 4.29 ypc, 64.9% completion, 7.36 ypa, 6.2% sacks, 59.0% pass, 8.7% explosive, 2.11 points per drive, blitz rate 25.8%, DB blitz 5.6%. Motion tell / route bonus and shift bonus were trimmed after the first run (7.6 ypa); drop-eight's scheme penalties were softened (it had become the DC's favourite counter); blitz weights x1.25; `sack_shift` -0.022.
- **Tooling:** `sim` prints motion and shift rates (types, how often the man follows, how often the DC is caught); `involvement_check` loops every motion type (34,430 run / 43,780 pass combos, every slot has a rep); `anim_audit` randomly adds motion and maps its fixed-time checks around the pre-snap stretch; `tools/motion_text_check.gd` prints the pre-snap text for a motion and a shift snap; `form_shot` takes `motion`.

Deferred: a visible pre-snap animation for shifts (the pre-snap view already shows the final look), a "return" motion, motion that changes which receiver the DC puts his best corner on, a defense that checks its call to motion, and disguise for the run-fit reads of the DL / LB. Open: audibles and shifts can stack (an audible after a shift reads oddly in the log); the 3-4 look is still alignment-only; the route baselines still have not been re-measured.

## Baselines re-measured (2026-11-24, after Phase 5)

Grades compare a player with the fixed numbers in `data/baselines.json`; the "model" entries (this game's own league average) had gone stale through the five phases. Measured with `tools/baseline_measure.gd` (full games with a role attached, no choices, every team and slot, 8 games per team per slot: 48 games per slot) and applied with `tools/baseline_apply.py` (`--write`). NFL-sourced and estimate entries (OL pressure, yards per route run, catch rates, yards per carry, DL pressure rate) were not touched; the measured values for them are printed for reference (OL pressure rate 7.2% vs 8.5% estimate, TE / WR yards per route run 1.43 / 1.85, catch rates 83% / 74%, yards per carry 4.74 for the back, DL pressure rate 9.1% vs 10.3% sourced).

| Position / stat | old | new |
|---|---|---|
| OL run-block win rate | .610 | .623 |
| TE route win rate | .580 | .455 |
| TE block win rate | .490 | .503 |
| WR route win rate | .500 | .561 |
| WR block win rate | .500 | .339 |
| RB carry win rate | .570 | .541 |
| RB pickup / lead block win rate | .500 | .730 |
| DL run-stop win rate | .390 | .434 |
| LB run-stop win rate | .390 | .381 (now per slot: LB_L .303, LB_M .321, LB_R .676) |
| LB yards per coverage snap | 2.00 | .68 (now per slot: LB_L .92, LB_M .15, LB_R 1.52) |
| LB missed-tackle rate | .177 | .121 (LB_L .223, LB_M .014, LB_R .086) |
| CB completion % allowed | .740 | .725 |
| CB yards per coverage snap | 1.60 | 1.87 |
| CB support-block win rate | .500 | .578 |
| S yards per coverage snap | 1.60 | 1.41 |
| S deep-help win rate | .500 | .499 |
| S run-stop win rate | .450 | .457 |
| S missed-tackle rate | .371 | .251 (S_F .059, S_S .398) |

Elite values keep their old ratio to the average. A player of average skill now grades about 63 to 68 at every position group (check with `baseline_measure.gd`, which reports the mean grade); before, linebackers averaged 81 (the Mike 88).

**Grade-formula fixes found on the way** (all in the linebacker / safety roles): the missed-tackle term is capped at +-30 and scaled by the number of attempts (with a handful of attempts "no misses" is the usual outcome, not elite play, and a tiny average-to-elite spread made one miss worth 100 points); linebacker coverage and run-stop baselines are now per slot (the Mike is targeted 0.6 times a game, the strong-side backer 1.7); the linebacker coverage component is weighted mostly by targets, not coverage snaps; the linebacker coverage term is capped like the missed-tackle term.

Still uneven: LB_M reads about 71 (rarely tested in coverage), and OL slots share one pooled run-block baseline although the center and right guard win more than the tackles (C 79, RG 75, LT 65, RT 60). Per-slot OL baselines would fix it the same way as the linebackers.

**Fix after the MLB playtest (2026-11-24): a knocked-down defender making the tackle.** When the offense beat a defender dominantly on his block (his dot turns gray with an X) he could still be picked to make or share the tackle on the run: the tackler code kept a blocked defender as a candidate at a reduced weight ("linebackers scrape and shed late"), which is right for an ordinary won block but not for a dominant one. Now a defender the offense beat dominantly (`_knocked`) is out of the play altogether: he cannot make the tackle, the stuff credit, the first-contact tackle or an assist. An ordinary won block still leaves him a small chance. `tools/knocked_check.gd` (60 games before the fix): 163 of 3,009 runs (5.4%) had a knocked-down tackler and 39 assists; after: 0 tackles and 0 assists over 4,907 runs. Side effects: tackle credit moves slightly toward the players who were not blocked (a few percent), so the missed-tackle baselines re-measured earlier are very slightly off; re-run `tools/baseline_measure.gd` if you want them exact.

## Decisions for you (original)

1. Is a 3-4 look worth the extra alignment work now, or in Phase 2 as an alignment variant only (my recommendation: variant only)?
2. Are you happy to replace the hand-written scheme matrix with the tag-driven one?
3. Is the order OK (formations and routes before new calls)? New calls are hard to place without the formation layer.
4. QB depth (under centre / shotgun / pistol) will change drop timing and animation; OK to include in Phase 1?

## Reminders

- Passes-defensed leaderboard: re-checked after Phase 4: seven DBs and three LBs in the top ten, top DB about 16 PD per season (NFL range). Consider the reminder resolved unless it drifts.
- Baselines re-measured 2026-11-24 (see "Baselines re-measured"); re-run `tools/baseline_measure.gd` + `tools/baseline_apply.py` after any big gameplay change.


**3-4 look switched off (2026-11-24):** the "odd" front has `"disabled": true` in data/playbook.json and `Coordinator.pick_front` skips disabled fronts. It put corners on backs and linebackers on WR1. Remove the flag to bring it back; its alignment, run-fit data and scheme rules are kept.


**Baselines re-measured again (2026-11-24, after the pass-coverage calibration, 8 games per team per slot):** CB completion allowed 72.5% -> 61.9%, CB yards per coverage snap 1.87 -> 1.71, S yards per coverage snap 1.41 -> 1.26, LB yards per coverage snap 0.68 -> 0.75 (LB_L 0.92 -> 1.10, LB_R 1.52 -> 1.36), RB carry win rate 0.541 -> 0.570, TE route win 0.455 -> 0.475 and block win 0.503 -> 0.533, WR route win 0.561 -> 0.573; the other entries moved by less than 0.015. A 4-game re-check puts the average grade near 65 at most slots: CB 60.7 / 65.1 (was 70.0 / 73.0), S 65.4 / 65.6, LB 63.0 / 69.2 / 65.6, RB 64.9, TE 64.5, WR 71.0 / 65.8 / 57.9, DL 63 / 73 / 56 / 63, OL 66.8 / 60.0 / 77.2 / 70.6 / 59.4 (the pooled OL run-block baseline and the per-slot differences between WR1 and WR3 are the known leftovers).
