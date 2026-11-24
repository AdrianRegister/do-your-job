# Do Your Job (prototype)

NFL-inspired player RPG for Godot 4.2+ (GDScript). You play one position. The OC/DC calls
every play; you only execute your assignment. Stats set your matchup win chance, dice decide it.

**Run it:** open this folder in Godot 4.2+ and press F5 (main scene: `scenes/main.tscn`).
Verified headless on Godot 4.7.2 (see `tools/`).

## Tools (headless)
- `tools/sim.gd` plays 200 full games with no UI and prints balance numbers (plays/game, YPC, sacks, subs...).
- `tools/ui_smoke.gd` drives the real UI through snaps, animations and the recap screen.
- `tools/shot.gd` (windowed) saves screenshots: `godot --path . --script res://tools/shot.gd -- <dir>`.

## Loop
1. Pick team + offensive-line spot.
2. Each snap shows the OC's call, the defensive call, your assignment, your matchup cards and win chance.
3. Press the button: the play animates (blocks, routes, throw, tackle), then the result text appears.
4. Stamina: every snap drains the units on the field; coaches rotate tired players for fresher backups (and bring starters back once rested). A fresher player gets up to +/-10 rating against a tired opponent, and anyone under 35% is further penalised. You can be pulled from the game.
5. After the final whistle a recap shows your position stats, a performance grade and team box score.

## Layout
| Path | Purpose |
|---|---|
| `data/teams.json` | Rosters. **Ratings are approximate, hand-assigned, not real PFF/ESPN data.** |
| `data/playbook.json` | Plays, defensive calls, matchup-kind stat weights and scheme edges. Most balance lives here. |
| `scripts/core/` | Engine: `Matchup` (win-prob math), `PlayResolver` (matchups -> result), `GameState` (rules), `Coordinator` (OC/DC AI). |
| `scripts/roles/` | `PlayerRole` base + `OffensiveLinemanRole`; `RoleRegistry` lists playable positions. |
| `scripts/ui/` | Menu/game screen, stat cards, procedural 2D field. |

## Adding a position (e.g. CB)
1. Subclass `PlayerRole` (set `side = "defense"`, override `outcome_text`).
2. Register it in `RoleRegistry.groups()` / `create()`.
3. Make sure the resolver builds matchups involving that slot (route matchups already include corners; add blocking/tackling ones as needed).

## Rules implemented
4 x 13.5-min quarters (~125 snaps), downs/distance, TD + PAT, FG, punts, safety, INT/fumble, holding (can be called when you are beaten badly), turnover on downs, halftime. No overtime, kickoff returns, or other penalties. AI kicks/punts/goes for it with simple rules.

## Scheme, coordinators, explosive plays
- **Scheme advantage** (`scheme` in `data/playbook.json`): every offensive play has a rating-point edge or penalty against every defensive call (screens and quick game beat blitz, deep shots beat single-high, runs lose to loaded boxes). The matrix averages zero, so no call is better on average, only better against specific looks. The pre-snap panel shows who has the edge.
- **Coordinators** (`oc`/`dc` per team in `data/teams.json`): `play_calling` = how well they lean toward calls that counter the opponent's likely tendencies; `adaptability` = chance to read the look and switch (DC adjusts to the formation, OC audibles against the shell). A small game-plan bonus (+/-2) also applies to every matchup on their side. A great defense with a poor DC really is hamstrung; `tools/sim.gd` ends with an experiment showing the effect.
- **Explosive plays** (`explosive` in `data/playbook.json`): run 10+/pass 20+ plays, calibrated to NFL rates (about 8-9% of snaps; 20+ runs ~2% of carries; 20+ passes ~7.5% of attempts; 40+ ~1.3%). They come from the back beating the first tackler and the second level behind a winning line, or a receiver beating his man deep or breaking tackles after the catch.
- **Animations** solve timing from real player speeds: the carrier can run his path, the ball flies at 26 yd/s, and the tackler is chosen (the covering defender when he can get there, otherwise the best-placed one) and arrives at the spot where the play ends. `tools/anim_audit.gd` checks this for every play/call combination.

## Your decisions each snap (offensive linemen)
- **Technique** (every lineman, before the snap): pass sets (Balanced / Kick-slide / Anchor / Punch first) and run blocks (Drive / Reach / Cut). The defender's style (speed vs power, from his speed and strength) decides which technique has an edge; aggressive techniques risk holding flags and tire you faster. Effects show live in the matchup panel.
- **Protection calls** (center only, passing plays): you see a read of the defense (it can be wrong; his awareness decides how often) and choose Slide / Man / Max. The right call gives the whole line a bonus; Max also costs you receivers. Every other center is an AI who reads the front the same way, so protection calls are league-wide.
- **Momentum**: your reps feed an offense-wide meter (-3 to +3 rating points, decays each snap). Pancakes and shutdowns build it; losses, sacks you allow and holding flags drain it.
- Grades are measured against fixed NFL baselines (pressure rate for pass blocking, run-block win rate for run blocking), never against the player's own ratings.
- Per-player counters (`tally` in `scripts/roles/offensive_lineman_role.gd`) track calls, techniques and momentum so a future career mode can build progression on them. `tools/role_check.gd` measures any role over many games (`default` / `smart` / `perfect` / `random` decision modes).
