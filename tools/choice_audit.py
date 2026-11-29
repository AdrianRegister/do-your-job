"""Report of tools/choice_audit.gd logs: for every role, choice group and option, what choosing it really does.
python tools/choice_audit.py /tmp/ca2 [role_prefix ...]
Every snap of a log had each offered group set to a RANDOM option, so an option's average is its effect with everything else averaged out.
Metrics: rep win (the role's own primary matchup), offence yards on the snap, turnover / explosive / penalty rates, and on snaps where the
ball went to the man he covers or is: completion, interception, pass breakup. Verdicts are printed per group.
"""
import csv, glob, json, math, os, sys, collections

DIR = sys.argv[1] if len(sys.argv) > 1 else '/tmp/ca2'
ONLY = sys.argv[2:]
choices = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data', 'choices.json')))
OFFENSE = {'OL', 'TE', 'WR', 'RB'}
FAMILY = {'short': ['slant', 'curl', 'flat', 'drag', 'spot', 'stick', 'swing', 'texas', 'shallow'], 'deep': ['go', 'seam', 'post', 'sail', 'wheel', 'corner', 'fade']}


def family(route):
    for k, v in FAMILY.items():
        if route in v:
            return k
    return 'break'


def ms(xs):
    n = len(xs)
    if n == 0:
        return 0.0, 0.0
    m = sum(xs) / n
    v = sum((x - m) ** 2 for x in xs) / max(n - 1, 1)
    return m, math.sqrt(v / n)


def parse_choices(s):
    out = {}
    for part in (s or '').split('|'):
        if not part:
            continue
        bits = part.split(':')
        out[bits[0]] = {'opt': bits[1], 'bonus': float(bits[2]), 'read': ':'.join(bits[3:])}
    return out


def truth_of(read, row):
    t = choices['reads'][read]['truth']
    if t == 'def_call':
        return row['def']
    if t == 'def_coverage':
        return row['cov']
    if t == 'play_type':
        return row['off_type']
    if t == 'play_kind':
        return 'run' if row['off_type'] == 'run' else ('play_action' if row['pa'] == '1' else 'pass')
    if t == 'route_family':
        return family(row['route'])
    return '?'


def load():
    data = collections.defaultdict(list)
    for fp in sorted(glob.glob(os.path.join(DIR, '*.tsv'))):
        name = os.path.basename(fp)[:-4]
        base = name.rstrip('0123456789') if name.startswith('RB') else name
        if ONLY and not any(base.startswith(o) for o in ONLY):
            continue
        for r in csv.DictReader(open(fp), delimiter='\t'):
            if r.get('choices') is None or r.get('sack') is None:
                continue
            data[base].append(r)
    return data


def main():
    data = load()
    summary = []
    for base, rows in sorted(data.items()):
        role, slot = base.split('_', 1)
        print('=' * 118)
        print('%s %s: %d snaps with a primary matchup in %d games' % (role, slot, len(rows), len({(r['game']) for r in rows})))
        print('  matchup kinds: ' + ', '.join('%s %d' % kv for kv in collections.Counter(r['mrole'] for r in rows).most_common()))
        per_group = collections.defaultdict(list)
        for r in rows:
            for g, c in parse_choices(r['choices']).items():
                per_group[g].append((r, c))
        for g, items in sorted(per_group.items()):
            gd = choices['groups'][g]
            opts = [o['key'] for o in gd['options']]
            ref = gd['default']
            print('  --- %s (%s%s): offered on %d snaps (%.0f%% of this role\'s snaps)' % (g, gd['handler'], ', read ' + gd['read'] if gd.get('read') else '', len(items), 100.0 * len(items) / len(rows)))
            M = {}
            rushing = sum(1 for r, c in items[:300] if r['mrole'] == 'rush') > 60
            for o in gd['options']:
                k = o['key']
                sub = [(r, c) for r, c in items if c['opt'] == k]
                tg = [(r, c) for r, c in sub if r['tgt'] == '1']
                M[k] = {
                    'n': len(sub), 'win': [1.0 if r['won'] == '1' else 0.0 for r, c in sub],
                    'yds': [float(r['yards']) for r, c in sub],
                    'to': [1.0 if r['outcome'] in ('interception', 'fumble_lost') else 0.0 for r, c in sub],
                    'ex': [1.0 if r['expl'] == '1' else 0.0 for r, c in sub],
                    'pen': [1.0 if r['outcome'] == 'penalty' else 0.0 for r, c in sub],
                    'nt': len(tg), 'comp': [1.0 if r['outcome'] == 'complete' else 0.0 for r, c in tg],
                    'int': [1.0 if r['outcome'] == 'interception' else 0.0 for r, c in tg],
                    'pbu': [1.0 if r['pbu'] == '1' else 0.0 for r, c in tg],
                    'tgt_ex': [1.0 if r['expl'] == '1' else 0.0 for r, c in tg],
                    'sack': [1.0 if r['outcome'] == 'sack' else 0.0 for r, c in sub],
                    'ff': [1.0 if r['ff'] == '1' else 0.0 for r, c in sub],
                    'bh': [1.0 if r['bighit'] == '1' else 0.0 for r, c in sub],
                    'bonus': [c['bonus'] for r, c in sub],
                    'stam': float(o.get('stamina', 1.0)), 'hold': float(o.get('hold', 1.0)), 'fx': o.get('fx', {}),
                }
            wref = ms(M[ref]['win'])
            for o in gd['options']:
                k = o['key']
                m = M[k]
                w, wse = ms(m['win'])
                d = w - wref[0]
                z = d / math.sqrt(wse ** 2 + wref[1] ** 2) if (wse > 0 or wref[1] > 0) else 0.0
                extra = []
                if m['nt'] >= 30:
                    extra.append('targeted n %d: comp %.0f%% int %.1f%% pbu %.0f%% expl %.0f%%' % (m['nt'], 100 * ms(m['comp'])[0], 100 * ms(m['int'])[0], 100 * ms(m['pbu'])[0], 100 * ms(m['tgt_ex'])[0]))
                if rushing:
                    extra.append('sack %.1f%%' % (100 * ms(m['sack'])[0]))
                if sum(m['ff']) + sum(m['bh']) > 0:
                    extra.append('forced fumble %.2f%% big hit %.2f%%' % (100 * ms(m['ff'])[0], 100 * ms(m['bh'])[0]))
                print('      %-12s n %5d  rep win %4.1f%% (%+5.1fpp, z %+4.1f) | off yds %+5.2f  turnover %4.1f%%  expl %4.1f%%  penalty %4.1f%% | nominal %+5.2f  stamina x%.2f hold x%.2f %s' % (
                    k, m['n'], 100 * w, 100 * d, z, ms(m['yds'])[0], 100 * ms(m['to'])[0], 100 * ms(m['ex'])[0], 100 * ms(m['pen'])[0], ms(m['bonus'])[0], m['stam'], m['hold'], ('| ' + '; '.join(extra)) if extra else ''))
                m['d'] = d
                m['z'] = z
            verdict = []
            others = [k for k in opts if k != ref]
            if others:
                better = [k for k in others if M[k]['z'] >= 2.0 and M[k]['stam'] <= M[ref]['stam'] + 0.16]
                if len(better) >= max(len(others) - 1, 1) and all(M[k]['d'] >= -0.005 for k in others):
                    verdict.append('DEFAULT DOMINATED (every other option wins more reps: %s)' % ', '.join('%s %+.1fpp' % (k, 100 * M[k]['d']) for k in others))
                pure = [k for k in others if M[k]['z'] >= 2.5 and M[k]['stam'] <= M[ref]['stam'] and M[k]['hold'] <= 1.0 + 1e-9]
                if pure:
                    verdict.append('FREE LUNCH (%s: more wins and no extra stamina or holding risk)' % ', '.join(pure))
                traps = [k for k in others if M[k]['z'] <= -2.5]
                if traps:
                    verdict.append('TRAP (%s loses reps vs the default)' % ', '.join('%s %+.1fpp' % (k, 100 * M[k]['d']) for k in traps))
            spread_w = max(ms(M[k]['win'])[0] for k in opts) - min(ms(M[k]['win'])[0] for k in opts)
            fx_visible = any(abs(ms(M[k]['int'])[0] - ms(M[ref]['int'])[0]) > 0.01 or abs(ms(M[k]['pen'])[0] - ms(M[ref]['pen'])[0]) > 0.006 or abs(ms(M[k]['tgt_ex'])[0] - ms(M[ref]['tgt_ex'])[0]) > 0.02 for k in others)
            if spread_w < 0.025 and not fx_visible:
                verdict.append('NO MEASURABLE EFFECT (all options within %.1fpp on rep wins and no visible side effect)' % (100 * spread_w))
            for k in [k for k in opts if M[k]['hold'] >= 1.9]:
                dp = ms(M[k]['pen'])[0] - ms(M[ref]['pen'])[0]
                if dp < 0.004:
                    verdict.append('HOLDING RISK NOT VISIBLE (%s is hold x%.1f yet penalties only %+.1fpp vs the default)' % (k, M[k]['hold'], 100 * dp))
            if any(kk.startswith('vs_') and kk[3:] in ('speed', 'power', 'fast', 'tech', 'sticky') for o in gd['options'] for kk in o.get('bonus', {})):
                degen = []
                for k in opts:
                    ob = [o2 for o2 in gd['options'] if o2['key'] == k][0].get('bonus', {})
                    if not any(kk.startswith('vs_') and kk[3:] in ('speed', 'power', 'fast', 'tech', 'sticky') for kk in ob):
                        continue
                    vals = collections.Counter(round(b, 2) for b in M[k]['bonus'])
                    if vals and len(M[k]['bonus']) >= 30:
                        top, cnt = vals.most_common(1)[0]
                        if cnt / len(M[k]['bonus']) >= 0.93 and abs(top) >= 0.2:
                            degen.append('%s always %+.2f' % (k, top))
                if degen:
                    verdict.append('STYLE SPLIT NEVER HAPPENS (the opponent is always the same type: %s)' % ', '.join(degen))
            rd = gd.get('read', '')
            if rd:
                matrix = choices['reads'][rd]['matrix']
                bytruth = collections.defaultdict(lambda: collections.defaultdict(list))
                bycall = collections.defaultdict(lambda: collections.defaultdict(list))
                for r, c in items:
                    w1 = 1.0 if r['won'] == '1' else 0.0
                    bytruth[truth_of(rd, r)][c['opt']].append(w1)
                    if choices['reads'][rd]['truth'] == 'def_coverage':
                        bycall[r['def']][c['opt']].append(w1)
                agree = tot = 0
                lines = []
                for tk, od in sorted(bytruth.items()):
                    n_t = sum(len(v) for v in od.values())
                    if tk not in matrix or n_t < 60:
                        continue
                    means = {k: ms(v)[0] for k, v in od.items() if len(v) >= 15}
                    if len(means) < 2:
                        continue
                    emp = max(means, key=means.get)
                    mrow = matrix[tk]
                    mb = max(mrow, key=mrow.get) if mrow else gd['default']
                    ok = emp == mb or means[emp] - means.get(mb, 0.0) < 0.03
                    tot += 1
                    agree += 1 if ok else 0
                    lines.append('        %-14s n %5d  matrix says %-11s data says %-11s%s  (%s)' % (tk, n_t, mb, emp, '' if ok else '  <-- MISMATCH', ' '.join('%s %.0f%%' % (k, 100 * means[k]) for k in sorted(means))))
                print('      read matrix vs data (a tie within 3pp counts as agreement): %d of %d truths agree' % (agree, tot))
                for ln in lines[:30]:
                    print(ln)
                if bycall:
                    mism = []
                    for ck, od in sorted(bycall.items()):
                        means2 = {k: ms(v)[0] for k, v in od.items() if len(v) >= 25}
                        if len(means2) < 2:
                            continue
                        emp2 = max(means2, key=means2.get)
                        cov = next((r['cov'] for r, c in items if r['def'] == ck), '')
                        mrow = matrix.get(cov, {})
                        mb = max(mrow, key=mrow.get) if mrow else ''
                        if emp2 != mb and means2[emp2] - means2.get(mb, 0.0) >= 0.05:
                            mism.append('%s(%s): %s %.0f%% > %s %.0f%%' % (ck, cov, emp2, 100 * means2[emp2], mb, 100 * means2.get(mb, 0.0)))
                    print('      call by call, the coverage matrix is 5pp+ off in %d of %d calls: %s' % (len(mism), len(bycall), '; '.join(mism[:10])))
                # what is the read worth? expected rep win of: always the default / acting on the matrix with what he SAW / the matrix with the truth /
                # the best option per truth in this data (the ceiling)
                wr = {}
                for tk, od in bytruth.items():
                    wr[tk] = {k: ms(v)[0] for k, v in od.items() if len(v) >= 15}
                def cell(tk, o):
                    return wr.get(tk, {}).get(o)
                tot_n = 0
                acc = {'default': 0.0, 'saw': 0.0, 'truth': 0.0, 'ceiling': 0.0}
                for r, c in items:
                    tk = truth_of(rd, r)
                    if tk not in matrix or tk not in wr:
                        continue
                    seen = c['read'].split(':')[-1] if c['read'] else tk
                    if seen not in matrix:
                        seen = tk
                    mrow_s = matrix[seen]
                    o_saw = max(mrow_s, key=mrow_s.get) if mrow_s else gd['default']
                    mrow_t = matrix[tk]
                    o_truth = max(mrow_t, key=mrow_t.get) if mrow_t else gd['default']
                    vals = [cell(tk, gd['default']), cell(tk, o_saw), cell(tk, o_truth), (max(wr[tk].values()) if wr[tk] else None)]
                    if any(v is None for v in vals):
                        continue
                    tot_n += 1
                    for kk, v in zip(['default', 'saw', 'truth', 'ceiling'], vals):
                        acc[kk] += v
                if tot_n:
                    print('      what the read is worth (rep win): always default %.1f%% | acting on the matrix with the hint he sees %.1f%% | matrix with the truth %.1f%% | best option per truth in this data %.1f%%' % tuple(100 * acc[k] / tot_n for k in ['default', 'saw', 'truth', 'ceiling']))
                    if acc['saw'] < acc['default'] - 0.002 * tot_n:
                        verdict.append('ACTING ON THE READ HURTS (%.1fpp below just playing the default)' % (100 * (acc['default'] - acc['saw']) / tot_n))
                    elif acc['truth'] - acc['default'] < 0.01 * tot_n:
                        verdict.append('THE READ IS WORTH LITTLE (perfect information with the matrix gains only %.1fpp over the default)' % (100 * (acc['truth'] - acc['default']) / tot_n))
                if tot and agree / tot < 0.6:
                    verdict.append('READ MATRIX UNRELIABLE (data agrees with it in %d of %d truths)' % (agree, tot))
            for v in verdict:
                print('      >>> %s' % v)
            summary.append((base, g, verdict))
    print()
    print('#' * 118)
    print('VERDICT SUMMARY')
    for base, g, v in summary:
        if v:
            print('  %-9s %-18s %s' % (base, g, ' | '.join(v)))


main()
