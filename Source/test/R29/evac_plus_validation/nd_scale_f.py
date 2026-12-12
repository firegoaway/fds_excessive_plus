# -*- coding: utf-8 -*-
"""Границы отличий пожарных величин в совместном расчёте (сценарий F) от чисто пожарного."""
import csv
import os
import re

EP = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'evacplus')


def table(p):
    r = list(csv.reader(open(p, encoding='utf-8', errors='replace')))
    n = [x.strip() for x in r[1]]
    return n, [[float(x) if x.strip() else 0.0 for x in q] for q in r[2:] if len(q) == len(n)]


n, a = table(os.path.join(EP, 'reg_fire_new', '54483d3d_hrr.csv'))
j = n.index('HRR')
b = [table(os.path.join(EP, d, '54483d3d_hrr.csv'))[1] for d in ('F_fire_single', 'F_fire_single_rep')]


def interp(rows, t):
    if t < rows[0][0] or t > rows[-1][0]:
        return None
    for k in range(len(rows) - 1):
        if rows[k][0] <= t <= rows[k + 1][0]:
            t0, t1 = rows[k][0], rows[k + 1][0]
            return rows[k][j] if t1 == t0 else rows[k][j] + (rows[k + 1][j] - rows[k][j]) * (t - t0) / (t1 - t0)
    return None


print('rows', len(a), len(b[0]), len(b[1]))
eq = [k for k in range(len(a)) if abs(a[k][0] - b[0][k][0]) < 1e-6 and abs(a[k][0] - b[1][k][0]) < 1e-6]
print('equal-time rows', len(eq), 'last equal t = %.2f' % a[eq[-1]][0])
for thr in (1.0, 10.0, 100.0):
    # на общей (интерполированной) сетке времени
    worst = [0.0, 0.0, 0.0]
    tw = [0.0, 0.0, 0.0]
    for t in [k * 0.5 for k in range(1, 720)]:
        v0 = interp(a, t)
        v1, v2 = interp(b[0], t), interp(b[1], t)
        if None in (v0, v1, v2) or min(v0, v1, v2) < thr:
            continue
        for idx, val in enumerate((abs(v1 - v2), abs(v0 - v1), abs(v0 - v2))):
            rel = val / v0
            if rel > worst[idx]:
                worst[idx], tw[idx] = rel, t
    print('HRR >= %5.0f kW: max rel  run1-run2 %.2e (t=%.1f)  pure-run1 %.2e (t=%.1f)  pure-run2 %.2e (t=%.1f)'
          % (thr, worst[0], tw[0], worst[1], tw[1], worst[2], tw[2]))
hm = [max(x[j] for x in r) for r in (a, b[0], b[1])]
print('HRR max pure %.4f run1 %.4f run2 %.4f  rel to pure %.2e %.2e'
      % (hm[0], hm[1], hm[2], abs(hm[1] - hm[0]) / hm[0], abs(hm[2] - hm[0]) / hm[0]))
for d in ('F_fire_single', 'F_fire_single_rep'):
    s = open(os.path.join(EP, d, '54483d3d_evac.out'), encoding='utf-8', errors='replace').read()
    print(d, re.findall(r'Last exit time, s:\s+([\d.]+)', s), re.findall(r'Agents evacuated :\s+(\d+)', s))
