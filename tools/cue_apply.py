"""Merges the output of tools/cue_fit.gd into data/choices.json as "cue_model" and tags every read with the kind of cues it uses.

python tools/cue_apply.py <file with the CUE_JSON line>

Run it again after the play mix changes a lot (new plays, new situational calling) to refit the weights.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "data", "choices.json")

KINDS = {"snap_look": "offense", "lb_key": "offense", "s_key": "offense",
         "defense_look": "defense", "front_look": "defense",
         "coverage_look": "coverage", "wr_coverage_look": "coverage", "rb_coverage_look": "coverage",
         "route_look": "route"}

STATIC = {
    "notice": {"qb": 0.95, "form": 0.9, "pers": 0.75, "dd": 1.0, "zone": 0.9, "motion": 0.7},
    "defense_notice": {"shell": 0.95, "box": 0.85, "type": 0.6, "press": 0.55},
    "inference": {
        "two": {"run": "That reads as a run set.", "pass": "That reads as a pass set."},
        "three": {"run": "That points to a run.", "pass": "That points to a straight dropback pass.",
                  "play_action": "That could be play-action: it shows run first."}},
}


def main() -> None:
    line = ""
    for ln in open(sys.argv[1], encoding="utf-8", errors="ignore"):
        if ln.startswith("CUE_JSON "):
            line = ln[len("CUE_JSON "):]
    fit = json.loads(line)
    model = {"_note": "What a player can see before the snap and what it points to. weights = naive-Bayes log-likelihood ratios fitted from simulated "
                      "snaps (tools/cue_fit.gd, merged with tools/cue_apply.py): the weight of a cue value for each play kind. notice = the chance each cue "
                      "is picked up at average awareness (scaled by the player's read accuracy). defense_notice does the same for the looks of a defense."}
    model["prior"] = fit["prior"]
    model.update(STATIC)
    model["labels"] = fit["labels"]
    model["weights"] = fit["weights"]
    model["fit_snaps"] = fit["snaps"]
    text = open(PATH, encoding="utf-8", newline="").read()
    nl = "\r\n" if "\r\n" in text else "\n"
    body = json.dumps(model, indent=2, ensure_ascii=False)
    body = body.replace("\n", nl + "  ")   # nested one level
    if '"cue_model"' in text:
        raise SystemExit("cue_model already present: remove it first")
    marker = '  "reads": {'
    assert text.count(marker) == 1
    text = text.replace(marker, '  "cue_model": ' + body + "," + nl + marker)
    i = text.index(marker)
    head, tail = text[:i], text[i:]
    for rid, kind in KINDS.items():
        pat = '    "%s": {' % rid
        assert tail.count(pat) == 1, rid
        tail = tail.replace(pat, pat + nl + '      "cues": "%s",' % kind)
    text = head + tail
    json.loads(text)
    open(PATH, "w", encoding="utf-8", newline="").write(text)
    print("cue_model written;", fit["snaps"])


main()
