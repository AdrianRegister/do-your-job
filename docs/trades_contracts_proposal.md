# Trades, salary cap, contracts and free agency: proposal

Status: PROPOSAL for review. Nothing here is built. It uses the hooks the career code already has
(`PlayerRecord.contract`, `RookieStatus.contract_for`, `AutoFreeAgency`, the `free_agency` and `ai_draft` calendar phases,
`DraftEngine`, `TalentFlow`, the `oc`/`dc` staff blocks in `data/teams.json`).

## 1. Principles
- The user never takes part in a trade. Front offices (the GM of each team) do all of it; the user is only told.
- Contracts are simple: **years + one flat salary per year**. No signing bonus, no guarantees, no dead cap, no void years,
  no options. Cutting a player voids the contract and costs nothing against the cap.
- One valuation model (the "market rating") prices contracts, trades and extensions, so the three systems agree.
- Everything is deterministic from the season seed where possible (replayable, testable headless).

## 2. Salary cap
- Cap for the 2026 season: **$301.2M** (the reported 2026 figure; I will re-verify it online when building and put it in
  `data/career/cap.json`). It grows by a fixed rate per season (proposal: +5% a year, rounded) so a 20-season career stays sane.
- Hard cap: a team may not finish any signing, extension or trade over the cap. All 53 active players and the practice squad
  count against it (practice squad at a flat low salary).
- Minimum salary about $0.9M (rookie/veteran minimum). Cap space is shown on the team page and on every transaction.
- Starting league: every real player gets a generated contract from the model below, scaled so the average team starts at
  about 90% of the cap (some teams tight, some flush, so trades and free agency have a reason to exist).

## 3. Market rating and contract price
A player's **market rating** blends two things, as you described:
- **Stats**: his current overall (the engine stat block, `CareerProgression.overall`), and
- **Performance**: the average game grade of his **last 10 games across seasons** (new rolling list on the record,
  `recent_grades`, fed by the ledger / role grade). With fewer than 10 games the performance part is regressed toward his
  overall. Suggested weight 60% stats / 40% performance, tuned by a headless check.

Salary per year = position scale x f(market rating) x age factor.
- `f` is steep at the top (a 90+ player is paid several times a 75). Position scales set the top of the market, for example
  QB about $55-60M, DL/edge $40-45M, WR $38-40M, CB $30-33M, OL $25-30M, S $20-25M, LB $20-25M, TE $17-19M, RB $14-17M,
  down to the minimum for replacement level.
- Length: young and good = longer (up to 5), 30+ = 1 to 2 years.
- Age factor: full price up to 29; 30+ is paid less per year and shorter (the team expects decline).

**Rookie contracts**: 4 years, salary by pick slot on a fixed scale (about $13M a year at pick 1 falling to the minimum for
late round 7), undrafted players 3 years at the minimum. No fifth-year options.

## 4. Draft picks (the currency)
- Every team owns, every season: **R1 x1, R2 x1, R3 x1, R4 x2, R5 x2, R6 x2, R7 x2 = 11 picks**.
- A `picks` table keyed by (season, round, original team) holds the owner; trades move rows. Picks are tradable for the
  current draft and the next **2** drafts (so each team always has three seasons of picks on the books; a new season's
  picks are created each year).
- Draft order inside a round: reverse of the previous season's finish (existing logic); a team's two picks in rounds 4 to 7 sit
  at its slot in that round and again in the second half of the round (round 4 would have 64 picks, rounds 4 to 7 total 256 in
  all, the whole draft 352 picks). This is bigger than today's 224, so the rookie class and UDFA pool need rebalancing (see questions).

## 5. Trade value
One scale of "value points", based on the familiar pick-value chart:
- Picks: R1 about 1000 at mid-round (pick 1 about 3000, pick 32 about 600), R2 about 350, R3 about 130, R4 about 50,
  R5 about 25, R6 about 12, R7 about 5. A pick in a later season is discounted (about 10% a year). The value of a pick depends
  on how good its original team is projected to be (a bad team's first is worth more).
- Players: `value = base(market rating, position) x age factor x contract factor`.
  - Position: premium for QB, edge/DL, CB, OL, WR; discount for RB, LB, S, TE.
  - Age: 25-28 full; 29 -10%; each year past 29 another 20-25% off (a team buying a 31-year-old pays less because decline
    is expected); under 25 gets a small potential bonus (the GM's scouting decides how well they see the potential letter).
  - Contract: a good player on a cheap deal is worth more than the same player at his market price; years left matter
    (a rental is worth less).
- Calibration target: a superstar in his prime (your Dexter Lawrence example) costs about an R1 + R2 + two or three
  lower picks; a solid starter costs a R3 to R4; a 31-year-old star costs roughly a R2.

## 6. The GM (new staff member on every team)
32 real GMs (names verified when building, since GM jobs change every offseason), with stats estimated from public track
record and tagged `estimated` like the rosters. Stats, 0 to 99:
- **Scouting**: how accurately he sees other teams' players (true overall and potential) and draft prospects. A low
  rating means noisy valuations: he overpays for some players and sells others too cheap.
- **Negotiation**: how much of the surplus he wins in a trade, and the discount he gets on contracts.
- **Cap management**: how well he uses space (re-sign discipline, cutting dead weight, not painting himself into a corner).
- **Aggression**: how often he starts trades and how much risk he takes (more trades, bigger offers).
- **Philosophy** (a trait, not a rating): win-now (buys veterans, pays picks) vs builder (sells vets, collects picks, buys young).
The GM shows on the team page next to the coordinators.

## 7. How trades happen
Run by the front offices, weekly, **weeks 1 to 8 only** (deadline after week 8, as you said), before that week's games.
1. Each GM scores every position group: **need** = gap between his weakest starter and a market candidate, raised sharply
   by injuries (a starter on IR) and thin depth; **surplus** = good players stuck behind a better starter, or older players he
   can sell. The existing `RookieStatus.weakest_starter` logic is the starting point.
2. Buyers pick targets they can afford under the cap; sellers list players and picks.
3. A proposal is accepted if both GMs see a gain by **their own** valuation (his scouting noise, his negotiation edge, his
   philosophy), the cap works for both sides, and rosters stay legal (53, positional minimums).
4. Limits: a few trades per team per season and a cooldown so a player is not flipped every week. Trades are picks for
   players or picks for picks (see questions about player-for-player).
5. Every trade is logged on a league-wide Transactions page.

## 8. If the user's player is traded
A notification card on the hub (and a news item): "You were traded to X for [price]", the price in picks (and the new
contract terms, which carry over unchanged). Effects: new team, depth chart and coordinators; scheme mastery and coach trust
partly reset (proposal: scheme mastery halves, coach trust back to 50); a new status evaluation. The user has no say.

## 9. Contracts over a career
- **Draft to extension**: rookie deal 4 years. After season **3** a player becomes eligible for an extension; the team (its GM)
  offers one when the market rating and the team need justify it. For the user it appears as an offer card (years and money)
  which he can accept or decline. If none is offered or accepted, he becomes a free agent at the end of season **4**.
- **Free agency (AI players)**: at the `free_agency` phase expiring players go to market; teams with a need and cap space bid
  by their GM's valuation; the best fit signs. Replaces `AutoFreeAgency`.
- **Free agency (the user)**: when his contract expires, the usual offseason / practice options are replaced by a **Free
  agency** section: the teams interested, each with its offer (total money over total years, the yearly salary, and the
  role they promise: starter / role player / backup / practice squad), sorted best first. The user picks one.
  Interest is driven by position need, cap space and his market rating.
- **Cuts**: a team may cut a player at any time for poor performance (low recent grade vs the player behind him, or a cap
  squeeze). The contract is void. The player is a free agent: another team may claim him for its practice squad, or approach
  him as a backup / role player / starter in the same way as normal free agency. For the user this is a one-week free agency
  screen with offers (and he plays where he lands).

## 10. Build order
1. Cap and contract model (`cap.json`, market rating, `recent_grades`, contract generation for the whole league, rookie scale,
   a migration so existing saves get contracts). Headless check: payroll spread and positional market sane.
2. Pick ownership table; `DraftEngine` reads owners; rookie class rebalanced for 352 picks.
3. GM data (32 real GMs) and the team page card.
4. Trade engine (valuation, needs, proposals, deadline) and Transactions log. Headless check: trades per season,
   no team over cap, superstar and age price targets, no team-wrecking trades over 20 seasons.
5. Free agency, extensions and cuts for AI players; replaces `AutoFreeAgency`.
6. User screens: trade notification, extension offer, free agency section, cut flow.
7. Long-run acceptance (20 simulated seasons): every team under the cap every week, payroll about 90 to 98% of the cap, no
   position collapse, trade and signing volumes in a plausible range.

## 11. Decisions after review (2026-11-26) and what is built
Decisions: the draft stays at **224 picks** (each team owns one pick per round, 7 picks a season; picks are tradable for the next
three drafts); **players can be traded too** (player-for-player and picks-for-player); prime 90+ stars cost about **two first-round
picks and more**; the user's extension is an offer card he can accept or decline; free agency is his choice between offers (money and the
promised role both shown); GMs are **fired after 2 bad seasons in a row (under .375) or 4 mediocre ones (under .450)** and replaced by generated
GMs; old saves are upgraded on load; cap grows 5% a year; QBs trade and are paid, kickers and punters are not in the game yet.
The 2026 cap ($301.2M) was verified against the league's announcement.

Built (all headless-checked: tools/cap_check.gd, trade_check.gd, contract_flow_check.gd, fa_ui_check.gd):
- `data/career/cap.json`, `scripts/career/contracts.gd`: cap, market rating (overall + last 10 game grades), salary and length, rookie scale, league
  generation and old-save upgrade, `PlayerRecord.recent_grades`.
- `scripts/career/pick_book.gd`: pick ownership, the order of the draft, `TalentFlow.offseason` now runs the real league draft by pick owner.
- `data/career/gms.json`, `scripts/career/general_manager.gd`: 32 real GMs (estimated ratings, verify the names before shipping), firing.
- `data/career/trades.json`, `scripts/career/trade_engine.gd`: values, needs, offers, the week 1-8 window and an offseason window, the user notice.
- `scripts/career/free_agency.gd`: contract ageing, AI re-signing / extensions / market, cap compliance, cuts, the user's offers, extension and cut flows.
- Hub (`career_hub.gd`): contract line, trade notice, free agency panel (replaces the offseason and practice choices), extension card, Deals page.
Not done / to tune: trade and signing volume for the 32-team league, GM `cap` rating is only a small price effect, no Transactions filter by team.
