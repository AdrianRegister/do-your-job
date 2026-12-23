# Do Your Job — notes for Claude

NFL-inspired player RPG in Godot 4 (GDScript). See README.md for the layout and tools.

## Real-NFL accuracy: always use the nfl-stats skill for engine work

Before and after any change to the game engine or simulation, load the project skill
[nfl-stats](.claude/skills/nfl-stats/SKILL.md) and follow its workflow. This covers
`scripts/core/*`, `scripts/roles/*`, `data/playbook.json`, `data/baselines.json`, special
teams, penalties, fumbles, scrambles, EPA/DVOA and career season sims.

- Reference values: [benchmarks.md](.claude/skills/nfl-stats/references/benchmarks.md)
- Where to look things up: [sources.md](.claude/skills/nfl-stats/references/sources.md)
- Measure before and after with the headless tools (`tools/sim.gd`, `tools/league_stats.gd`,
  and the `*_check.gd` rate tools), then report a sim-vs-NFL table for every stat the
  change can move.
