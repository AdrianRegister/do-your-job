"""Writes data/career/practice.json. Run: python tools/build_practice_data.py"""
import json, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

OPTIONS = [
    {"id": "technique", "label": "Technique work", "blurb": "Drill one cluster of your position's skills.", "benefit": "The most experience, aimed at the cluster you pick.",
     "drawback": "Tiring; nothing else improves this block.", "xp": 30, "mastery": 0, "trust": 0, "fatigue": 4, "film": 0, "needs_cluster": True},
    {"id": "film", "label": "Film study: this week's opponent", "blurb": "Study the opponent's tendencies.", "benefit": "A rating bonus in this week's game (about +1.5).",
     "drawback": "Very little experience; the bonus lasts one game.", "xp": 8, "mastery": 2, "trust": 1, "fatigue": 0, "film": 1.5, "weekly_only": True},
    {"id": "install", "label": "Playbook install", "blurb": "Learn the playbook.", "benefit": "Raises scheme mastery and the coaches' trust.",
     "drawback": "Little experience.", "xp": 8, "mastery": 9, "trust": 1.5, "fatigue": 0, "film": 0},
    {"id": "conditioning", "label": "Conditioning", "blurb": "Build your engine.", "benefit": "You tire more slowly in games (up to 8% after a full season of it).",
     "drawback": "Little experience; a little tiring.", "xp": 6, "mastery": 0, "trust": 0, "fatigue": 2, "film": 0, "conditioning": 1},
    {"id": "rest", "label": "Rest and recovery", "blurb": "Take the work off.", "benefit": "You start the game fresh.",
     "drawback": "No experience.", "xp": 0, "mastery": 0, "trust": 0, "fatigue": -5, "film": 0},
    {"id": "scout_team", "label": "Scout team reps", "blurb": "Extra work against the starters.", "benefit": "Lots of experience.",
     "drawback": "Tiring: you may not be at full strength on Sunday.", "xp": 38, "mastery": 1, "trust": 0.5, "fatigue": 7, "film": 0, "needs_cluster": True},
    {"id": "study_vet", "label": "Study with a veteran", "blurb": "Learn from an older player at your position.", "benefit": "Raises scheme mastery; rookies learn a little faster.",
     "drawback": "Needs a veteran at your position on the roster; little other experience.", "xp": 12, "mastery": 6, "trust": 1, "fatigue": 0, "film": 0, "needs_vet": True},
]

CLUSTERS = {
    "OL": [["Pass sets", ["pass_block", "strength", "awareness"]], ["Run blocking", ["run_block", "gap_block", "zone_block"]], ["Footwork and leverage", ["zone_block", "speed", "strength"]]],
    "TE": [["Routes and hands", ["route_man", "route_zone", "hands"]], ["Blocking", ["run_block", "pass_block"]], ["Burst", ["speed", "elusiveness"]]],
    "WR": [["Routes", ["route_man", "route_zone"]], ["Hands and blocking", ["hands", "blocking"]], ["Speed and separation", ["speed", "elusiveness"]]],
    "RB": [["Vision and cuts", ["vision", "elusiveness"]], ["Power and protection", ["power", "pass_block"]], ["Hands and speed", ["hands", "speed"]]],
    "DL": [["Pass rush", ["pass_rush", "speed"]], ["Run defense", ["run_defense", "block_shed", "strength"]], ["Tackling and awareness", ["tackling", "awareness"]]],
    "LB": [["Run fits", ["run_defense", "block_shed", "tackling"]], ["Coverage", ["zone_coverage", "man_coverage"]], ["Rush and speed", ["pass_rush", "speed", "strength"]]],
    "CB": [["Man coverage", ["man_coverage", "speed"]], ["Zone and ball skills", ["zone_coverage", "ball_skills", "awareness"]], ["Tackling and run support", ["tackling", "run_defense"]]],
    "S": [["Zone and ball skills", ["zone_coverage", "ball_skills", "awareness"]], ["Man and speed", ["man_coverage", "speed"]], ["Run support", ["tackling", "run_defense"]]],
}

out = {
    "_note": "Weekly practice options (3 blocks a regular-season week; one block per OTA and camp step). xp feeds the player's xp bank (a full season is about 1000); mastery is scheme mastery points; fatigue lowers readiness.",
    "options": OPTIONS,
    "clusters": {k: [{"id": c[0].lower().replace(" ", "_"), "label": c[0], "stats": c[1]} for c in v] for k, v in CLUSTERS.items()},
    "blocks_per_week": 3,
    "mastery": {"start": 15.0, "full_at": 80.0, "max_penalty": 4.0, "per_snap": 0.12, "weekly_decay": 1.0, "diminish": 130.0},
    "readiness": {"floor": 85.0, "fatigue_free": 4.0, "per_fatigue": 1.2, "carry": 0.5},
    "conditioning": {"max_blocks": 30, "max_effect": 0.08},
    "focus_gain": 0.6,
    "game_xp": {"base_per_snap": 0.1, "grade_center": 65.0, "grade_scale": 25.0, "max": 14.0, "practice_squad_weight": 0.6},
    "trust": {"per_grade_point": 0.08, "decay": 0.3, "center": 50.0},
}
json.dump(out, open(os.path.join(ROOT, "data/career/practice.json"), "w"), indent=1)
print("ok")
