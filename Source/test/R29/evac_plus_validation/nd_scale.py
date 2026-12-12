# -*- coding: utf-8 -*-
"""Оценка масштаба невоспроизводимости совместного расчёта (опыт nd и сценарий F)."""
import csv
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ND = os.path.join(HERE, 'evacplus', 'nd')
EP = os.path.join(HERE, 'evacplus')


def table(path):
    r = list(csv.reader(open(path, encoding='utf-8', errors='replace')))
    n = [x.strip() for x in r[1]]
    rows = [[float(x) if x.strip() else 0.0 for x in q] for q in r[2:] if len(q) == len(n)]
    return n, rows


print('== ND (small room): rows with equal time in all runs')
runs = ['fire_only/run1', 'fire_evacplus_empty/run1', 'fire_evacplus_empty/run2', 'fire_evacplus/run1', 'fire_evacplus/run2']
T = [table(os.path.join(ND, r, 'nd_hrr.csv')) for r in runs]
n = T[0][0]
j = n.index('HRR')
same_t = [k for k in range(min(len(t[1]) for t in T)) if len(set('%.6f' % t[1][k][0] for t in T)) == 1]
print('equal-time rows:', len(same_t), 'of', min(len(t[1]) for t in T))
for k in same_t[:6]:
    v = [t[1][k][j] for t in T]
    print('  t=%.4f  HRR pure %.4f  co-run spread %.4f..%.4f  rel %.1e' % (T[0][1][k][0], v[0], min(v[1:]), max(v[1:]),
          (max(v[1:]) - min(v[1:])) / max(abs(v[0]), 1e-9)))

print('== F scenario: two co-runs of the same build vs pure fire')
n, a = table(os.path.join(EP, 'reg_fire_new', '54483d3d_hrr.csv'))
j = n.index('HRR')
b = [table(os.path.join(EP, d, '54483d3d_hrr.csv'))[1] for d in ('F_fire_single', 'F_fire_single_rep')]
for k in range(min(len(x) for x in b)):
    if abs(a[k][0] - b[0][k][0]) < 1e-6 and abs(a[k][0] - b[1][k][0]) < 1e-6:
        v = [a[k][j], b[0][k][j], b[1][k][j]]
        print('  t=%.2f  pure %.4f  run1 %.4f  run2 %.4f  rel(run1-run2) %.1e' % (a[k][0], v[0], v[1], v[2], abs(v[1] - v[2]) / max(abs(v[0]), 1.0)))
print('  HRR max: pure %.4f run1 %.4f run2 %.4f' % (max(x[j] for x in a), max(x[j] for x in b[0]), max(x[j] for x in b[1])))

# приборы: максимальное относительное расхождение между двумя совместными прогонами
def devc(path):
    r = list(csv.reader(open(path, encoding='utf-8', errors='replace')))
    units = r[0]
    ids = [x.strip() for x in r[1]]
    rows = [[float(x) if x.strip() else 0.0 for x in q] for q in r[2:] if len(q) == len(ids)]
    return units, ids, rows


u, ids, d0 = devc(os.path.join(EP, 'F_fire_single', '54483d3d_devc.csv'))
_, _, d1 = devc(os.path.join(EP, 'F_fire_single_rep', '54483d3d_devc.csv'))
m = min(len(d0), len(d1))
worst = []
for c in range(1, len(ids)):
    num = [k for k in range(m) if abs(d0[k][0] - d1[k][0]) < 1e-9]
    if not num:
        continue
    mx = max(abs(d0[k][c] - d1[k][c]) for k in num)
    sc = max(max(abs(d0[k][c]) for k in num), 1e-12)
    worst.append((mx / sc, mx, sc, ids[c], u[c]))
worst.sort(reverse=True)
print('== F devc columns compared:', len(worst))
print('  columns identical:', sum(1 for w in worst if w[1] == 0.0))
print('  columns with abs diff < 1e-9:', sum(1 for w in worst if w[1] < 1e-9))
print('  columns with rel diff < 1e-6:', sum(1 for w in worst if w[0] < 1e-6))
print('  largest:')
for w in worst[:6]:
    print('   rel %.1e  abs %.3e  scale %.3e  %s [%s]' % w)
