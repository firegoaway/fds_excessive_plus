# -*- coding: utf-8 -*-
"""Сравнение последовательности шага пожарной сетки (файл CHID_steps.csv) между прогонами опыта nd."""
import os
import sys

ND = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'evacplus', 'nd')


def seq(d):
    out = []
    for l in open(os.path.join(ND, d, 'nd_steps.csv'), encoding='utf-8', errors='replace'):
        c = [x.strip() for x in l.strip().split(',')]
        if len(c) >= 5 and c[0].isdigit():
            try:
                out.append((float(c[-3]), float(c[-2])))
            except ValueError:
                pass
    return out


names = sys.argv[1:] or ['fire_only/run1', 'fire_evac_old/run1', 'fire_evacplus_empty/run1', 'fire_evacplus_empty/run2']
S = [seq(n) for n in names]
print('columns (DT/T):', '  |  '.join(names))
print('rows', [len(x) for x in S])
n = min(len(x) for x in S)
nd = 0
for i in range(n):
    row = ['%.5f/%.4f' % x[i] for x in S]
    mark = ''
    if len(set(r.split('/')[0] for r in row)) > 1:
        mark = '<<'
        nd += 1
    if i < 30 or mark:
        print('%3d  %s  %s' % (i + 1, '  |  '.join(row), mark))
    if i > 400:
        break
print('rows with differing DT: %d of %d' % (nd, n))
