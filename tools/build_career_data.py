"""Writes data/career/archetypes.json, progression.json and names.json. Run: python tools/build_career_data.py"""
import json, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
A = {}


def pos(key, label, details, slots, base, archs):
    A[key] = {"label": label, "details": details, "slots": slots, "base": base, "archetypes": archs}


def arch(id_, label, blurb, shape, detail=""):
    d = {"id": id_, "label": label, "blurb": blurb, "shape": shape}
    if detail:
        d["default_detail"] = detail
    return d


pos("OL", "Offensive line", {"T": "Tackle", "G": "Guard", "C": "Center"}, {"LT": "T", "RT": "T", "LG": "G", "RG": "G", "C": "C"}, 60, [
    arch("pass_protector", "Pass protector (anchor)", "Sets deep, mirrors rushers and holds the pocket.", {"pass_block": 10, "run_block": -4, "zone_block": -2, "gap_block": -4, "strength": 4, "speed": -2, "awareness": 4}),
    arch("run_mauler", "Run mauler (gap)", "Drives defenders off the ball on power and gap runs.", {"pass_block": -6, "run_block": 10, "zone_block": -2, "gap_block": 10, "strength": 8, "speed": -6, "awareness": 0}),
    arch("zone_blocker", "Athletic zone blocker", "Quick feet for zone runs and screens.", {"pass_block": 0, "run_block": 0, "zone_block": 10, "gap_block": -4, "strength": -4, "speed": 8, "awareness": 4}),
    arch("balanced", "Balanced", "No glaring weakness.", {"pass_block": 2, "run_block": 2, "zone_block": 2, "gap_block": 2, "strength": 2, "speed": 2, "awareness": 2})])
pos("TE", "Tight end", {"TE": "Tight end"}, {"TE": "TE", "TE2": "TE", "TE3": "TE"}, 60, [
    arch("receiving", "Receiving tight end", "A big receiver who wins routes.", {"route_man": 8, "route_zone": 8, "hands": 8, "speed": 6, "elusiveness": 6, "run_block": -10, "pass_block": -8}),
    arch("inline_blocker", "Inline blocker", "A sixth lineman who also catches the occasional pass.", {"route_man": -10, "route_zone": -8, "hands": -2, "speed": -8, "elusiveness": -8, "run_block": 12, "pass_block": 10}),
    arch("balanced", "Balanced", "Does a bit of everything.", {"route_man": 1, "route_zone": 1, "hands": 2, "speed": 0, "elusiveness": 0, "run_block": 2, "pass_block": 2})])
pos("WR", "Wide receiver", {"WR": "Wide receiver"}, {"WR1": "WR", "WR2": "WR", "WR3": "WR"}, 60, [
    arch("deep_threat", "Deep threat (speed)", "Runs by cornerbacks and stretches the field.", {"route_man": 0, "route_zone": -4, "hands": -2, "speed": 14, "elusiveness": 4, "blocking": -8}),
    arch("route_technician", "Route technician", "Wins with footwork and timing.", {"route_man": 10, "route_zone": 10, "hands": 2, "speed": -2, "elusiveness": 4, "blocking": -4}),
    arch("possession", "Possession (hands)", "Reliable hands and a big catch radius.", {"route_man": 0, "route_zone": 6, "hands": 12, "speed": -8, "elusiveness": -4, "blocking": 0}),
    arch("physical_slot", "Physical blocker / slot", "Tough over the middle and a willing blocker.", {"route_man": -2, "route_zone": 2, "hands": 4, "speed": -4, "elusiveness": 0, "blocking": 12})])
pos("RB", "Running back", {"RB": "Running back"}, {"RB": "RB"}, 60, [
    arch("power_back", "Power back", "Runs through contact.", {"vision": 2, "elusiveness": -6, "power": 12, "speed": -2, "hands": -4, "pass_block": 4}),
    arch("elusive_back", "Elusive back", "Makes defenders miss in space.", {"vision": 4, "elusiveness": 12, "power": -10, "speed": 6, "hands": 0, "pass_block": -4}),
    arch("receiving_back", "Receiving back", "A mismatch out of the backfield.", {"vision": 0, "elusiveness": 4, "power": -8, "speed": 2, "hands": 12, "pass_block": 2}),
    arch("all_purpose", "All-purpose", "Balanced runner, receiver and blocker.", {"vision": 2, "elusiveness": 2, "power": 2, "speed": 2, "hands": 2, "pass_block": 2})])
pos("DL", "Defensive line", {"DE": "Defensive end", "DT": "Defensive tackle"}, {"DE_L": "DE", "DE_R": "DE", "DT_L": "DT", "DT_R": "DT"}, 60, [
    arch("speed_rusher", "Speed rusher (edge)", "Bends the edge with first-step quickness.", {"pass_rush": 12, "run_defense": -6, "block_shed": 0, "strength": -4, "speed": 10, "tackling": -2, "awareness": 0}, "DE"),
    arch("power_rusher", "Power rusher", "Bull-rushes tackles into the quarterback.", {"pass_rush": 8, "run_defense": 0, "block_shed": 4, "strength": 10, "speed": -6, "tackling": 0, "awareness": -2}, "DE"),
    arch("run_stuffer", "Run stuffer", "Holds the point and eats double teams.", {"pass_rush": -8, "run_defense": 12, "block_shed": 8, "strength": 8, "speed": -8, "tackling": 2, "awareness": 0}, "DT"),
    arch("interior_disruptor", "Interior disruptor", "A quick tackle who collapses the pocket.", {"pass_rush": 8, "run_defense": 0, "block_shed": 6, "strength": 2, "speed": 2, "tackling": -2, "awareness": -2}, "DT")])
pos("LB", "Linebacker", {"MLB": "Middle linebacker", "OLB": "Outside linebacker"}, {"LB_M": "MLB", "LB_L": "OLB", "LB_R": "OLB"}, 60, [
    arch("run_stuffer", "Run stuffer", "Fills gaps and tackles.", {"pass_rush": -4, "run_defense": 10, "block_shed": 6, "tackling": 8, "zone_coverage": -6, "man_coverage": -8, "speed": -4, "awareness": 2, "strength": 6}),
    arch("coverage", "Coverage backer", "Runs with backs and tight ends.", {"pass_rush": -6, "run_defense": -4, "block_shed": -6, "tackling": 0, "zone_coverage": 10, "man_coverage": 10, "speed": 8, "awareness": 4, "strength": -6}),
    arch("blitzer", "Blitzer", "Pressures the quarterback.", {"pass_rush": 12, "run_defense": 2, "block_shed": 6, "tackling": 2, "zone_coverage": -8, "man_coverage": -6, "speed": 4, "awareness": -2, "strength": 4}),
    arch("balanced", "Balanced", "A three-down linebacker.", {"pass_rush": 0, "run_defense": 2, "block_shed": 2, "tackling": 2, "zone_coverage": 2, "man_coverage": 2, "speed": 2, "awareness": 2, "strength": 0})])
pos("CB", "Cornerback", {"CB": "Cornerback"}, {"CB_L": "CB", "CB_R": "CB", "CB3": "CB", "CB4": "CB"}, 60, [
    arch("man_shutdown", "Man shutdown", "Mirrors receivers in man coverage.", {"man_coverage": 8, "zone_coverage": -2, "tackling": -2, "speed": 3, "ball_skills": -2, "awareness": 0, "run_defense": -3}),
    arch("zone_ball_hawk", "Zone / ball hawk", "Reads the quarterback and takes the ball away.", {"man_coverage": -2, "zone_coverage": 8, "tackling": -1, "speed": 0, "ball_skills": 8, "awareness": 4, "run_defense": -2}),
    arch("press_physical", "Press physical", "Jams receivers and tackles well.", {"man_coverage": 5, "zone_coverage": -1, "tackling": 6, "speed": -1, "ball_skills": -3, "awareness": 0, "run_defense": 5})])
A["CB"]["profile"] = {"man_coverage": 0, "zone_coverage": 0, "speed": 8, "ball_skills": -3, "awareness": -3, "tackling": -4, "run_defense": -11}   # a real starting corner's shape (2026-12-23)
pos("S", "Safety", {"S": "Safety"}, {"S_F": "S", "S_S": "S"}, 60, [
    arch("free_safety", "Free safety (range)", "Patrols the deep middle.", {"man_coverage": -4, "zone_coverage": 10, "tackling": -4, "speed": 6, "ball_skills": 8, "awareness": 6, "run_defense": -8}),
    arch("box_safety", "Box safety (run support)", "Plays like a linebacker.", {"man_coverage": -8, "zone_coverage": -2, "tackling": 10, "speed": -4, "ball_skills": -4, "awareness": 2, "run_defense": 12}),
    arch("hybrid", "Hybrid", "Covers and supports the run.", {"man_coverage": 4, "zone_coverage": 2, "tackling": 4, "speed": 0, "ball_skills": 0, "awareness": 2, "run_defense": 0})])
out = {"_note": "Starting archetypes of the playable positions. A block is base + shape (engine stat names). Starting overall is about 55-70; a pool of points can be added (pool_points, at most max_per_stat to any one stat).",
       "pool_points": 8, "max_per_stat": 5, "positions": A}
json.dump(out, open(os.path.join(ROOT, "data/career/archetypes.json"), "w"), indent=1)

P = {"_note": "Progression parameters. Each offseason a player's overall moves toward his ceiling (a share of the gap, growth_close by age) while he is young, then declines from decline_start. Decline hits physical stats hardest.",
     "growth_close": {"21": 0.24, "22": 0.24, "23": 0.23, "24": 0.21, "25": 0.19, "26": 0.16, "27": 0.13, "28": 0.10, "29": 0.07, "30": 0.05, "31": 0.03, "32": 0.02, "33": 0.01},
     "positions": {
         "QB": {"decline_start": 33, "decline_rate": 1.2, "retire_shift": 3},
         "RB": {"decline_start": 27, "decline_rate": 1.9, "retire_shift": -2},
         "FB": {"decline_start": 29, "decline_rate": 1.5, "retire_shift": -1},
         "WR": {"decline_start": 29, "decline_rate": 1.5, "retire_shift": 0},
         "TE": {"decline_start": 30, "decline_rate": 1.4, "retire_shift": 0},
         "OL": {"decline_start": 31, "decline_rate": 1.2, "retire_shift": 1},
         "DL": {"decline_start": 29, "decline_rate": 1.5, "retire_shift": 0},
         "LB": {"decline_start": 29, "decline_rate": 1.5, "retire_shift": -1},
         "CB": {"decline_start": 28, "decline_rate": 1.7, "retire_shift": -1},
         "S": {"decline_start": 29, "decline_rate": 1.5, "retire_shift": 0}},
     "stat_class": {"physical": ["speed", "elusiveness", "strength", "power", "mobility"], "mental": ["awareness", "processing", "vision"]},
     "decline_mult": {"physical": 1.45, "technique": 0.85, "mental": 0.35},
     "growth_mult_by_class": {"physical": 0.9, "technique": 1.05, "mental": 1.1},
     "noise": 0.8,
     "xp": {"full": 1000, "low_factor": 0.75, "high_factor": 1.3},
     "auto_xp_by_tier": {"starter": 950, "role": 700, "backup": 450, "practice_squad": 300, "none": 450},
     "retire": {"by_age": {"30": 0.01, "31": 0.04, "32": 0.08, "33": 0.14, "34": 0.22, "35": 0.33, "36": 0.46, "37": 0.6, "38": 0.75, "39": 0.9, "40": 1.0},
                "weak_mult": 1.7, "weak_gap": 14, "washout_age": 26, "washout_overall": 55, "washout_chance": 0.35},
     "prospects": {"letter_weights": {"A+": 1, "A": 3, "B+": 6, "B": 10, "C+": 15, "C": 20, "D+": 20, "D": 15, "F": 10},
                   "start_by_letter": {"A+": [76, 82], "A": [73, 79], "B+": [70, 76], "B": [67, 73], "C+": [64, 70], "C": [61, 67], "D+": [58, 64], "D": [55, 61], "F": [50, 58]},
                   "age22_bonus": 1.5, "start_noise": 1.8, "gap_to_ceiling_min": 3}}
json.dump(P, open(os.path.join(ROOT, "data/career/progression.json"), "w"), indent=1)

FIRST = """Aaron Abdul Adrian Alan Albert Alex Andre Andrew Anthony Antonio Armando Austin Ben Blake Bo Brady Brandon Brendan Brent Brett Brian Bryce Caleb Calvin Cameron Carlos Carson Chad Chance Charles Chase Chris Clay Cody Cole Colin Colton Connor Corey Craig Dalton Damon Dane Daniel Darius Darnell David Dax Dean Deion Demetrius Dennis Derek Derrick Devin Devon Dexter Dominic Donovan Drake Drew Dwayne Dylan Eddie Eli Elijah Emmanuel Eric Ethan Evan Felix Frank Gabe Garrett Gavin Grant Gregory Gunnar Hakeem Hank Harrison Hunter Ian Isaac Isaiah Ivan Jabari Jace Jackson Jaden Jake Jalen Jamal James Jared Jaron Jason Javon Jaxon Jay Jeremy Jerome Jesse Joel Jonah Jordan Joseph Josh Julian Justin Kai Kareem Keegan Keenan Kelvin Kendrick Kevin Khalil Kyle Kyler Landon Lamar Lance Leo Levi Liam Logan Lorenzo Luke Malachi Malcolm Malik Marcus Mario Mason Matt Maurice Max Micah Miles Mitchell Myles Nate Neil Nico Noah Nolan Omar Oscar Owen Parker Patrick Paul Peyton Preston Quentin Quincy Rashad Ray Reed Reggie Rex Rhett Ricky Riley Rob Rodney Roman Ronnie Ryan Sam Scott Sean Shane Shawn Silas Spencer Stefon Sterling Tanner Tariq Tate Terrell Theo Tim Tobias Todd Tony Travis Trent Trevor Trey Tristan Troy Tyler Tyrese Tyson Victor Vince Wade Walker Warren Wes Will Wyatt Xavier Zach Zane Zion""".split()
LAST = """Abbott Adams Aguilar Alston Anders Archer Armstrong Atkins Austin Bailey Baker Banks Barber Barnes Barrett Bass Bates Beck Bell Bennett Benson Bishop Black Blair Blake Bolton Booker Boone Bowman Boyd Bradley Brady Branch Bridges Briggs Brooks Brown Bryant Burke Burns Burton Butler Byrd Caldwell Calhoun Cameron Campbell Carr Carson Carter Cash Chambers Chandler Chapman Clark Clay Clayton Cobb Coleman Collins Conner Cook Cooper Cox Crawford Cross Curry Daniels Davenport Davis Dawson Day Dean Dennis Dixon Dorsey Douglas Drake Duncan Dunn Edwards Elliott Ellis Evans Farmer Ferguson Fields Fisher Fleming Fletcher Flynn Ford Foster Fowler Franklin Frazier Freeman Fuller Gaines Gardner Garrett Gibson Gilbert Glover Goodwin Graham Grant Gray Green Griffin Hale Hall Hamilton Hampton Hardy Harper Harris Harrison Hart Hawkins Hayes Henderson Hicks Hill Hines Hodge Holland Holmes Hopkins House Howard Hudson Hughes Hunt Hunter Ingram Jackson Jacobs James Jenkins Jennings Johnson Jones Jordan Joseph Kane Keller Kelly Kemp Kennedy Kim King Knight Lamb Lane Lawson Lee Lewis Little Long Lowe Lynch Mack Malone Manning Marsh Martin Mason Mathis Maxwell Mays McBride McCoy McDaniel Meadows Mercer Miles Miller Mills Mitchell Monroe Moody Moore Morgan Morris Morrison Murphy Nash Neal Nelson Newman Nichols Norris Oliver Owens Palmer Parker Patterson Payne Peters Pierce Porter Potter Powell Price Pruitt Quinn Ramsey Randall Ray Reed Reese Reid Rhodes Rice Richards Riley Roberts Robinson Rogers Ross Rowe Russell Sanders Sawyer Scott Sharp Shaw Simmons Simpson Sims Singleton Smith Snyder Spencer Stanley Steele Stephens Stevens Stewart Stone Strong Sullivan Sutton Tate Taylor Terry Thomas Thompson Tucker Turner Tyler Underwood Vance Vaughn Wagner Walker Wallace Walters Ward Warren Washington Watkins Watson Weaver Webb Wells West Wheeler White Whitfield Wiggins Wilkins Williams Willis Wilson Winters Wise Wood Woods Wright Yates York Young Zimmer""".split()
json.dump({"_note": "Name pools for generated (fictional) prospects.", "first": sorted(set(FIRST)), "last": sorted(set(LAST))}, open(os.path.join(ROOT, "data/career/names.json"), "w"), indent=1)
print("ok", len(set(FIRST)), len(set(LAST)))
