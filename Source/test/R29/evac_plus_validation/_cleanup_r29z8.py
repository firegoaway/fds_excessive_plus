# -*- coding: utf-8 -*-
"""Уборка выходных данных после регрессии R29z8: удаляются тяжёлые выходные файлы решения
(.s3d, .smv, .q, .sf, .sz, .s3dd, .bf, .prt5, .restart), каталоги бисекции и зондовые прогоны.
Входные файлы, журналы и табличные результаты (devc, hrr, steps, evac, ctrl) сохраняются."""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
HEAVY = ('.s3d', '.smv', '.q', '.sf', '.sz', '.s3dd', '.bf', '.prt5', '.restart')
for d in ('f_bisect', 'f_bisect2', 'f_bisect3', 'f_bisect4', 'nd_cmp', 'reg_fire_old_recalc'):
    shutil.rmtree(os.path.join(EP, d), ignore_errors=True)
freed = 0
for d in ('nd_final', 'reg_fire_new', 'reg_room_fire_new', 'F_fire_single', 'F_fire_single_rep'):
    p = os.path.join(EP, d)
    for root, _, files in os.walk(p):
        for f in files:
            fp = os.path.join(root, f)
            if f.endswith(HEAVY) or f == 'fort.2002':
                freed += os.path.getsize(fp)
                os.remove(fp)
print('freed %.1f MB' % (freed / 1048576))
total = 0
n = 0
for root, _, files in os.walk(HERE):
    for f in files:
        total += os.path.getsize(os.path.join(root, f))
        n += 1
print('evac_plus_validation: %d files, %.1f MB' % (n, total / 1048576))
