# Proposal: 90% awareness ceiling plus coordinator deception

Status: NOT IMPLEMENTED. Shelved on 2026-12-11 by the user. Kept for later.

## Background

- The key-read pick has layers. Awareness gives a base accuracy (`read_accuracy`). The "game sense" block in `ChoiceBook.look_offense` can then override the shown look with the likelier call (`p_best`) or the true call (`p_know`).
- Settings are in the `game_sense` block of `data/choices.json`. At awareness 90 the key read is right about 80% of the time.
- Coordinators (`Team.oc_calling`, `oc_adapt`, `dc_calling`, `dc_adapt`, from the roster JSON) only affect reads through tendencies and `Coordinator.read_chance`. They don't make a read harder to get right.

## 1. Raise the ceiling

Raise `best_max` and `know_max` in `game_sense`, then retune with a sweep so that, against an average coordinator:

| Awareness | Key-read accuracy |
|---|---|
| 95+ | ~90-92% |
| 90 | ~88-90% |
| 75 | ~72% |
| 50 | ~55% |

## 2. Deception score D

D comes from the existing coordinator ratings.

- Offense: `D = clamp(((oc_calling*0.6 + oc_adapt*0.4) - 65) / 30, -0.3, 1.0)`
- Defense: the same formula with `dc_calling` and `dc_adapt`.
- Example: Fangio at 94/92 scores about 0.95. A 64/62 coordinator scores about 0. Below 65 scores slightly negative, so those coordinators are easier to read.
- D is constant per team per game. A small situational bonus applies on 3rd down, in the red zone, and after the player's side has been repeatedly right.

## 3. Effects (a contest against awareness)

1. Lower game-sense hit rate. Effective accuracy is `acc - D*k`. An elite coordinator takes a 95-awareness player from about 90% to about 75-80%. A 50-awareness player drops to about 45%.
2. Disguised snaps, at most `D*0.25` of snaps. The coordinator calls a counter: play-action from a run look, a run from a pass-heavy look, or a late rotation. Tell, motion and formation cues point the wrong way, and the "likelier call" pick is suppressed.
3. Lower tell honesty. It is fixed at 0.85 now and becomes `0.85 - 0.2*D`. High-awareness players lose less because their `sharp` factor still filters some of it.

It mirrors for the other side. When the player reads a defense, the DC's deception drives disguised coverages, late rotations and bluffed pressure, with the same knobs.

## 4. What the player sees

- A post-snap note such as "Disguised: looked run, was play-action", shown only when a disguise fired.
- A "fooled by disguise" count on the stat sheet next to reads.
- A coordinator-deception label on the opponent card (Mastermind, Average, Predictable).
- Disguised snaps are counted in the read totals, but a wrong read on one doesn't carry an extra penalty.

## 5. Effect on play

A fooled read has its normal cost through the existing wrong-key-read outcome modifiers. Disguise adds no separate penalty.

## 6. Files to touch

- `data/choices.json`: raise the `game_sense` caps and add a `deception` block (`k`, `max_disguise`, `honesty_drop`, `situational_bonus`).
- `scripts/core/choice_book.gd`: `look_offense`, `look_defense`, `look_coverage`.
- `scripts/core/team.gd` and `coordinator.gd`: expose `deception()` for the OC and DC.
- `scripts/core/play_resolver.gd` and `game_state.gd`: the counter call, disguise flag and post-snap note.
- Role stat sheets: the "fooled" count.
- `tools/`: a sweep script (awareness x coordinator rating) printing hit rate and disguise rate.

## 7. Validation

- Run the sweep to confirm the table in section 1 and the elite and weak coordinator columns.
- The league-wide average should stay close to today's, since deception only redistributes difficulty between teams.
- Disguised snaps should stay under about 20% for the best coordinator.

## Open questions

1. Is a 75-80% ceiling against the best coordinators right, or should an elite one hold even a 99-awareness player under 70%?
2. Show the disguise note on every disguised snap, or only on the stat sheet afterwards?
3. Should deception also affect AI-vs-AI simulated games (e.g. play-action rates), or only games the user plays?

Defaults if approved: the values above, note on every disguised snap, deception applied to simulated games too.
