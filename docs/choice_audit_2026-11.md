# Choice interface audit (2026-11-27)

Question: after the engine changes (22 defensive calls, 22 pass concepts, 15 runs, formations, motion, shifts, zone shells, window throws, new
pursuit) is the menu of player choices still appropriate?

Method: `tools/choice_audit.gd` plays full games as ONE player with every offered choice group set to a random option each snap and logs, per
snap, what was offered, what was picked and how it went; `tools/choice_audit.py` turns the logs into this report. Over half a million snaps in total:
14 role/slot combinations (OL LT and C, TE, WR1 and WR3, RB, DL DE_L and DT_L, LB LB_M and LB_L, CB CB_L and CB_R, S S_F and S_S), 250 to 1,500
games each. Because the options are random, an option's average is its true effect with everything else averaged out. Metrics: the rep win
(the player's own matchup), yards, turnovers, explosives, penalties, and on throws at him: completion, interception, pass breakup.
Noise: a rep-win difference of about 2pp is about 2 standard errors at these sample sizes.

## Verdict
The interface is NOT broken wholesale. Every group is still offered where it should be (0 to 4% of snaps have no choice, except linebacker and
tackle pursuit), the pre-snap reads still pay (acting on the hint gains 2 to 6pp of rep wins), and the engine consumes every effect key. But
the choices have drifted from what they were designed to be: a trade-off menu. Many options are now free upgrades, some are traps, several
are inert, and the "it depends on the opponent" splits no longer happen.

## 1. Free upgrades (an option beats the default with no real cost) 
| Role | Group | Finding |
|---|---|---|
| OL, TE | run technique | "Cut" wins +6pp (OL) / +6pp (TE) of reps, costs LESS stamina (x0.8) and the extra holding risk (x2.0) never shows (penalties 2.97% vs 2.81%). "Seal" (TE) +3.7pp for free. Nobody should ever pick "drive". |
| LB, S | tackle | "Wrap up" / "Secure" win +1.6 to +5.4pp, no stamina cost, only downside "no chance of a strip" (a 0.1 to 0.3% event). "Form tackle" is dominated. |
| S | run support | "Fill fast" +3 to +4pp for stamina x1.1; "Keep leverage" is dominated. |
| S | key | "Break early" and "Rotate" +2.6 to +4.6pp over "Play your keys"; the play-action penalty on break-early does not show enough. |
| CB | zone technique | "Squat", "Sink" and "Click" all beat "Standard" by +2 to +5pp. |
| CB | run support | Spill, Contain and Shed all beat Standard by +1.4 to +2.5pp (Shed also cuts yards 0.5/snap). |
| WR | release | "Finesse" and "Physical" beat Balanced by +1.5 to +2pp; "Speed" is a trap (-3.3 to -4.1pp). |
| RB | short yardage | "Dive" +2 to +4.5pp; the fumble cost (+0.01) is invisible. |
| DL | rush | Speed, Spin and Swim all beat Balanced (Spin +2.8 to +3.8pp for stamina x1.35). Bull is always worse. |
| LB | cover / engage | "Collision" +3.5 to +4pp (stamina 1.1), "Take on" +1.3 to +2pp. |

## 2. Traps (an option is worse than the default and the upside is not visible)
- TE route "Chip": -7.6pp route wins, stamina x1.15, and the promised help to pass protection does not show (sack rate 5.9% chipping vs 6.5% sitting).
- TE route "Separate" vs Sit: -3.1 to -3.9pp on average (it is right only against man, which the read tells you).
- WR route "Break early" -2.6 to -3.8pp; RB route "Separate" -4.3pp (right only against man).
- WR release "Speed": -3.3 to -4.1pp, bonus text does not match.
- CB route "Jump the route" -2.4 to -3.2pp unless the read says short (read-dependent, fine in principle).
- Safety in man coverage: the CB man menu (Press/Bail/Trail) is 5 to 7pp WORSE than "Standard" for a free safety (the bonuses say +1 and the results say -7).
- LB blitz: Spin and Swim lose 3pp for the middle linebacker although their bonuses are +1.5 to +4.
- S tackle "Take a shot" -1.5 to -3.3pp; LB "Big hit" -1.5 to -5.1pp (these two DO deliver: forced fumbles 1.1% vs 0.2% for the LB, so they are real gambles; the safety's shot barely moves fumbles, 0.41% vs 0.35%).

## 3. Inert choices (no measurable effect, only a stamina bill)
- **OL pass-block technique** (all four options): rep win 92 to 96% whatever you pick, within 0.6pp. "Punch" costs stamina x1.25 and holding x2.3 for nothing; "Kick-slide" is free. The whole group is cosmetic.
- **Center protection call** (slide / man / max): all within 1pp of rep wins and 0.14 yards a snap; reading the defense right does not matter. The read exists but is worth 0.
- **CB man technique** for corners (Press / Bail / Trail): within noise.
- **RB approach**: rep wins within 1.6pp; the front-look read agrees with the data in only 11 of 22 defensive calls and is worth +0.4pp (every other read is worth +2 to +6pp). The explosive-play side is real (Bounce and Cutback 6.6 to 6.8% explosive vs 4.8% Standard) but the read does not steer you to it.
- **Safety help "Bracket"**: wins +1.8 to +4.7pp, completion -3pp, but the deep-ball protection it promises (exp x0.75) is not visible in explosive rates (9% either way).
- DL "Jump the snap" raises rep wins (+3.2pp DE, +6.8pp DT, as designed, with 2.6 to 3pp offside flags) but not sacks (DE 4.0% -> 3.2%, DT 4.2% -> 4.7%).

## 4. Style splits that no longer happen
Option bonuses depend on the opponent's type (speed / power; fast / technician; sticky), and the menu text says so ("beats a big slow blocker; an agile
one mirrors you"). In the data the opponent is always the same type, so those options are fixed numbers: DL rush (speed always +3.5, bull always
-3.0, spin always +4.0), DL run (penetrate always +1.5), LB blitz (all roles that blitz), LB cover (collision always +3.0, drop always -2.0), LB engage
(take on +3.0, slip -2.0), CB support (shed +0.5, spill +1.0), RB pickup (cut +3.0). Offensive linemen are essentially all "power", linebackers'
receivers essentially all "balanced". The "should I read his type" decision is gone, so the menus collapse to one best option.

## 5. Descriptions that no longer match
- LB "Big hit / strip": the text ends with "a flag is about a 15% chance when the pass is incomplete" (copied from the corner's gamble; it is a run-tackle option).
- OL / TE "Cut": "it draws flags" (no flags show). OL "Punch": "Always helps" (no help shows).
- Safety "Bracket": "deep ball far less dangerous" (not visible).
- CB "Gamble": "much better interception odds" is real but modest: interceptions on throws at him go 2.8% -> 4.0% (CB) and 1.4% -> 4.4% (S), explosives +2pp, flags about x2.4.
- WR "High-point it": wins tight windows by design but lowers the overall completion rate (-4pp for WR1, flat for WR3), which the menu does not say.

## 6. Coverage of the menu (where no choice appears)
- Linebacker pursuit snaps (17% of LB_L reps) and defensive tackle pursuit (12%) have no group while safeties have run-support and tackle groups on the same reps.
- Screen plays: LB_M 5% of snaps, and a few CB/S/DL screens, have no group.
- CB "help" reps (1%) have no group, and neither do RB and TE reps when they block a corner (2%).
- The coverage reads only know "zone" or "man". The engine now has Cover 2/3/4/6/Tampa 2/quarter variants; call by call the zone-vs-man matrix is
  5pp+ off in 1 of 22 calls for the WR and 5 of 22 for the RB (drop-eight, cover-3 rotate / cloud, cb blitz).
- Nothing in the menus speaks to the new engine features (motion, shifts, disguised calls like the creeper and simulated pressures); the reads cover them only through the 22-call matrices.

## 7. What works well
- Pre-snap reads are worth real wins: CB route read +4 to +5pp, S key read +3.5 to +4.4pp, S playing as a corner +5 to +6pp, DL snap read +3 to +5.6pp, WR coverage read +2.8 to +4pp. Every read group gains from acting on the hint (+0.4pp for the RB front read, +2 to +6pp for the rest).
- Real trade-offs that show up as designed: DL jump (wins vs offside flags), WR block "Crack" (+3 to +7pp vs penalties 4.2% vs 2.6%), CB gamble (interceptions vs explosives and flags), LB big hit (forced fumbles vs missed tackles), WR catch styles (secure: explosives 10% vs 15%; upfield: explosives), RB protect (fumbles 0.3% vs 0.9%), DL penetrate (explosive runs 7.1% vs 4.1%).

## 8. Bigger-picture note
Rep wins move by 2 to 7pp between options, but yards per snap move by only 0.1 to 0.6 and play outcomes by under 0.5 yards. The choices matter for YOUR
grade and your reps, much less for the scoreboard. That is probably fine for a role-play game, but it is why "no measurable effect" shows up so often
on play outcome.

## Suggested fixes (not done yet)
1. Re-price the free upgrades so each option has a real cost (stamina, risk or a situation where it loses): OL/TE cut and seal, LB/S wrap and secure, S fill, CB zone and support, DL speed/spin.
2. Make holding risk real, or take the flag text out (hold x2.0 does nothing because it only applies to blockers who are badly beaten).
3. Replace the inert OL pass-block menu and the center call with something that matters (pass-pro depth/anchor vs speed, slide direction) or tie it to pressures.
4. Fix the style splits (or drop the text): classify blockers/receivers on thresholds that actually split the league, or make the bonuses depend on something that varies (the call, the alignment, the formation).
5. Give the safety its own man/zone menu (no Press from deep), and add pursuit and screen groups for LB/DT.
6. Rebuild the RB front read (or the matrix) and widen the coverage reads from zone/man to the actual shells.
7. Fix the wrong descriptions listed in section 5.
