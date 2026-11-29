"""Writes data/career/combine.json. Run: python tools/build_combine_data.py"""
import json, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def t(h, w, f, b, v, br, c, s):
    return {"height": h, "weight": w, "forty": f, "bench": b, "vertical": v, "broad": br, "cone": c, "shuttle": s}


TABLES = {
    "QB": t([75, 2.0], [223, 12], [4.80, 0.17], [18, 5], [31, 3.5], [114, 7], [7.10, 0.25], [4.35, 0.15]),
    "RB": t([70, 2.0], [213, 12], [4.52, 0.12], [20, 4.5], [34.5, 3.5], [120, 7], [7.00, 0.25], [4.30, 0.15]),
    "FB": t([72, 1.5], [245, 10], [4.80, 0.15], [24, 5], [31, 3.5], [113, 7], [7.20, 0.25], [4.40, 0.15]),
    "WR": t([73, 2.5], [200, 14], [4.50, 0.12], [14, 4.5], [35, 3.5], [120, 7], [6.95, 0.25], [4.20, 0.15]),
    "TE": t([76.5, 1.5], [250, 11], [4.70, 0.15], [21, 5], [33, 3.5], [117, 7], [7.10, 0.25], [4.40, 0.15]),
    "OL": t([77, 1.7], [313, 16], [5.20, 0.20], [26, 5.5], [29, 3.5], [107, 7], [7.75, 0.30], [4.75, 0.20]),
    "DE": t([75.5, 1.7], [266, 14], [4.80, 0.17], [24, 5], [33, 3.5], [117, 7], [7.20, 0.25], [4.45, 0.17]),
    "DT": t([75, 1.7], [304, 14], [5.10, 0.18], [27, 5.5], [29, 3.5], [108, 7], [7.55, 0.28], [4.65, 0.2]),
    "LB": t([74, 1.7], [240, 10], [4.65, 0.14], [22, 4.5], [34, 3.5], [118, 7], [7.10, 0.25], [4.30, 0.15]),
    "CB": t([71, 1.8], [193, 10], [4.48, 0.10], [14, 4], [36, 3], [122, 6.5], [6.90, 0.20], [4.15, 0.12]),
    "S": t([72, 1.5], [205, 10], [4.55, 0.12], [17, 4], [35, 3], [120, 6.5], [6.95, 0.20], [4.20, 0.13]),
}
# position -> table key (by finer position where it matters)
TABLE_OF = {"QB": "QB", "RB": "RB", "FB": "FB", "WR": "WR", "TE": "TE", "T": "OL", "G": "OL", "C": "OL", "OL": "OL", "DE": "DE", "DT": "DT",
            "MLB": "LB", "OLB": "LB", "LB": "LB", "CB": "CB", "S": "S"}
TRAITS = {
    "OL": {"speed": ["speed"], "strength": ["strength", "run_block"], "explosive": ["speed", "strength"], "agility": ["zone_block", "speed"],
           "technique": ["pass_block", "run_block", "zone_block", "gap_block", "awareness"]},
    "TE": {"speed": ["speed"], "strength": ["run_block", "pass_block"], "explosive": ["speed", "run_block"], "agility": ["elusiveness", "route_man"],
           "technique": ["route_man", "route_zone", "hands", "run_block"]},
    "WR": {"speed": ["speed"], "strength": ["blocking", "hands"], "explosive": ["speed", "elusiveness"], "agility": ["elusiveness", "route_man", "route_zone"],
           "technique": ["route_man", "route_zone", "hands"]},
    "RB": {"speed": ["speed"], "strength": ["power"], "explosive": ["speed", "power"], "agility": ["elusiveness", "vision"],
           "technique": ["vision", "hands", "pass_block"]},
    "QB": {"speed": ["mobility"], "strength": ["power"], "explosive": ["power", "mobility"], "agility": ["mobility"], "technique": ["accuracy", "processing"]},
    "FB": {"speed": ["speed"], "strength": ["power", "run_block"], "explosive": ["speed", "power"], "agility": ["speed"], "technique": ["run_block", "hands"]},
    "DL": {"speed": ["speed"], "strength": ["strength"], "explosive": ["speed", "strength"], "agility": ["speed", "pass_rush"],
           "technique": ["pass_rush", "run_defense", "block_shed"]},
    "LB": {"speed": ["speed"], "strength": ["strength", "block_shed"], "explosive": ["speed", "strength"], "agility": ["speed", "man_coverage", "zone_coverage"],
           "technique": ["tackling", "run_defense", "zone_coverage"]},
    "DB": {"speed": ["speed"], "strength": ["tackling", "run_defense"], "explosive": ["speed", "ball_skills"], "agility": ["man_coverage", "speed"],
           "technique": ["man_coverage", "zone_coverage", "ball_skills"]},
}
POSITION_DRILL = {"OL": "Kick-slide and mirror", "TE": "Hands and route cuts", "WR": "Gauntlet and routes", "RB": "Hands and cuts", "QB": "Throwing session",
                  "FB": "Lead-block drill", "DL": "Bag drill and mirror", "LB": "Bag drill and coverage", "DB": "Backpedal and W-drill"}
out = {
    "_note": "Combine model. A drill result comes from the player's stats (traits), his body and luck, and is compared with the position's table (mean, sd) to give a percentile.",
    "drills": ["forty", "bench", "vertical", "broad", "cone", "shuttle", "position"],
    "labels": {"forty": "40-yard dash", "bench": "Bench press (225 lb reps)", "vertical": "Vertical jump", "broad": "Broad jump", "cone": "3-cone drill",
               "shuttle": "Short shuttle", "position": "Position drill"},
    "lower_is_better": ["forty", "cone", "shuttle"],
    "drill_trait": {"forty": "speed", "bench": "strength", "vertical": "explosive", "broad": "explosive", "cone": "agility", "shuttle": "agility", "position": "technique"},
    "body_z": {"forty": -0.25, "bench": 0.40, "vertical": -0.30, "broad": -0.20, "cone": -0.15, "shuttle": -0.15, "position": 0.0},
    "trait_mean": 62.0, "trait_sd": 10.0, "trait_weight": 0.8, "noise": 0.6,
    "tables": TABLES, "table_of": TABLE_OF, "traits": TRAITS, "position_drill_names": POSITION_DRILL,
    "skip_penalty": 4.0, "pro_day_keep_best": True, "interview": {"coach_trust": 4.0, "scheme_mastery": 3.0},
    "position_value": {"QB": 3, "OL": 2, "DL": 3, "CB": 2, "WR": 1, "TE": 0, "S": -1, "LB": -1, "RB": -2, "FB": -4},
    "stock": {"overall": 0.55, "ceiling": 0.35, "combine": 0.15, "scout_noise": 3.0},
}
json.dump(out, open(os.path.join(ROOT, "data/career/combine.json"), "w"), indent=1)
print("ok")
