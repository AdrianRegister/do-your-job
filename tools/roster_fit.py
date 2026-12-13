# Fits data/roster_model.json from the JSON written by tools/roster_fit_data.gd.  python -I tools/roster_fit.py DATA.json [OUT_model.json]  (no numpy needed)
import json, sys, itertools
rows = json.load(open(sys.argv[1]))
def ols(X, y):
    n = len(y); k = len(X[0]) + 1
    A = [[1.0] + list(r) for r in X]
    # normal equations
    M = [[sum(A[i][a] * A[i][b] for i in range(n)) for b in range(k)] for a in range(k)]
    v = [sum(A[i][a] * y[i] for i in range(n)) for a in range(k)]
    for c in range(k):
        p = max(range(c, k), key=lambda r: abs(M[r][c])); M[c], M[p] = M[p], M[c]; v[c], v[p] = v[p], v[c]
        for r in range(c + 1, k):
            f = M[r][c] / M[c][c]
            for cc in range(c, k): M[r][cc] -= f * M[c][cc]
            v[r] -= f * v[c]
    b = [0.0] * k
    for c in range(k - 1, -1, -1):
        b[c] = (v[c] - sum(M[c][cc] * b[cc] for cc in range(c + 1, k))) / M[c][c]
    pred = [sum(b[j] * A[i][j] for j in range(k)) for i in range(n)]
    my = sum(y) / n
    ss_t = sum((yy - my) ** 2 for yy in y); ss_r = sum((y[i] - pred[i]) ** 2 for i in range(n))
    # leave-one-out error
    loo = 0.0
    for i in range(n):
        Xi = [X[j] for j in range(n) if j != i]; yi = [y[j] for j in range(n) if j != i]
        k2 = len(Xi[0]) + 1; A2 = [[1.0] + list(r) for r in Xi]; n2 = n - 1
        M2 = [[sum(A2[t][a] * A2[t][bb] for t in range(n2)) for bb in range(k2)] for a in range(k2)]
        v2 = [sum(A2[t][a] * yi[t] for t in range(n2)) for a in range(k2)]
        for c in range(k2):
            p = max(range(c, k2), key=lambda r: abs(M2[r][c])); M2[c], M2[p] = M2[p], M2[c]; v2[c], v2[p] = v2[p], v2[c]
            for r in range(c + 1, k2):
                f = M2[r][c] / M2[c][c]
                for cc in range(c, k2): M2[r][cc] -= f * M2[c][cc]
                v2[r] -= f * v2[c]
        b2 = [0.0] * k2
        for c in range(k2 - 1, -1, -1):
            b2[c] = (v2[c] - sum(M2[c][cc] * b2[cc] for cc in range(c + 1, k2))) / M2[c][c]
        loo += (y[i] - sum(b2[j] * ([1.0] + list(X[i]))[j] for j in range(k2))) ** 2
    return b, 1 - ss_r / ss_t, 1 - loo / ss_t
def mean(a): return sum(a) / len(a)
sd = lambda a: (sum((x - mean(a)) ** 2 for x in a) / len(a)) ** 0.5
print('team spreads: off_epa sd %.3f, def_epa sd %.3f, off_dvoa sd %.1f, def_dvoa sd %.1f, ppg sd %.2f' % tuple(sd([r[k] for r in rows]) for k in ('off_epa', 'def_epa', 'off_dvoa', 'def_dvoa', 'ppg')))
for tgt, feats in [('off_epa', [['off_pass'], ['off_pass', 'off_run'], ['off_pass', 'off_run', 'oc']]),
                   ('def_epa', [['def_pass'], ['def_pass', 'def_run'], ['def_pass', 'def_run', 'dc']]),
                   ('off_dvoa', [['off_pass', 'off_run']]), ('def_dvoa', [['def_pass', 'def_run']])]:
    for fs in feats:
        X = [[r[f] for f in fs] for r in rows]; y = [r[tgt] for r in rows]
        b, r2, loo = ols(X, y)
        print('%-9s ~ %-26s R2 %.3f  LOO-R2 %.3f  coef %s' % (tgt, '+'.join(fs), r2, loo, [round(x, 5) for x in b]))

if len(sys.argv) > 2:
    out = {"version": 1, "meta": {"teams": len(rows), "note": "slopes of each team's EPA per play / DVOA on its roster ratings (Team.ratings()); fitted by tools/roster_fit_data.gd + the fit script; the expected value of a team is the league's actual average plus slope x (rating - league average rating). Refit after engine rule changes."}}
    spec = {"off_epa": ["off_pass", "off_run", "oc"], "def_epa": ["def_pass", "def_run", "dc"], "off_dvoa": ["off_pass", "off_run", "oc"], "def_dvoa": ["def_pass", "def_run", "dc"]}
    for tgt, fs in spec.items():
        X = [[r[f] for f in fs] for r in rows]; y = [r[tgt] for r in rows]
        b, r2, loo = ols(X, y)
        res_sd = (sum((y[i] - (b[0] + sum(b[j + 1] * X[i][j] for j in range(len(fs))))) ** 2 for i in range(len(y))) / len(y)) ** 0.5
        out[tgt] = {"features": fs, "slope": [round(x, 6) for x in b[1:]], "r2": round(r2, 3), "loo_r2": round(loo, 3), "resid_sd": round(res_sd, 4)}
    json.dump(out, open(sys.argv[2], 'w'), indent=2)
    print('written', sys.argv[2])
