# -*- coding: utf-8 -*-
"""Печать списка файлов полигона для git add -f (входы, скрипты, таблицы, графики, малые числовые выходы).

Бинарники, тяжёлые выходы, bat-файлы с локальными путями и каталоги __new в список не входят.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LIST = os.path.join(HERE, 'git_files.txt')
out = open(LIST, 'w', encoding='ascii', newline='\n')
EP = os.path.join(HERE, 'evacplus')
root = os.path.abspath(os.path.join(HERE, '..', '..', '..', '..'))
keep = []
for f in sorted(os.listdir(HERE)):
    p = os.path.join(HERE, f)
    if os.path.isfile(p) and f.endswith(('.py', '.sh', '.md', '.txt')):
        keep.append(p)
for f in sorted(os.listdir(os.path.join(HERE, 'figures'))):
    if f.endswith('.png'):
        keep.append(os.path.join(HERE, 'figures', f))

RULES = {
    'A_corridor': ('.fds', '_evac.csv', '_evac.out', '_evac_prot.csv', '_evac_dist.csv'),
    'B_hall': ('.fds', '_evac.csv', '_evac.out', '_evac_prot.csv', '_evac_dist.csv'),
    'B0_hall_single_route': ('.fds', '_evac.csv', '_evac.out', '_evac_prot.csv'),
    'B2_hall_doors12': ('.fds', '_evac.csv', '_evac.out', '_evac_prot.csv'),
    'C_hall_wander': ('.fds', '_evac.csv', '_evac.out', '_evac_prot.csv', '_evac_dist.csv'),
    'S2_fire_evac_sameext': ('.fds',),
    'F_fire_54483d3d': ('.fds', '.log'),
    'F_fire_54483d3d_v2': ('.fds', '.log'),
    'F_diag_no_evplus': ('.fds', '.log'),
    'F_fire_single': ('.fds', '.log', '_evac.csv', '_evac.out', '_evac_prot.csv', '_hrr.csv', '_steps.csv', '_devc_ctrl_log.csv'),
    'F_fire_single_rep': ('.fds', '.log', '_evac.csv', '_evac.out', '_evac_prot.csv', '_hrr.csv', '_steps.csv', '_devc_ctrl_log.csv'),
    'reg_fire_old': ('.fds', '.csv', '.log'),
    'reg_fire_new': ('.fds', '.csv', '.log'),
    'reg_room_fire_old': ('.fds', '.csv', '.log'),
    'reg_room_fire_new': ('.fds', '.csv', '.log'),
}
HEAVY_OUT = ('.exe', '.dll', '.bat')
for case, exts in RULES.items():
    d = os.path.join(EP, case)
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if os.path.isfile(p) and f.endswith(exts) and os.path.getsize(p) < 3_000_000:
            keep.append(p)
sw = os.path.join(EP, 'sweep')
for s in sorted(os.listdir(sw)):
    d = os.path.join(sw, s)
    if os.path.isdir(d) and '__new' not in s:
        for f in sorted(os.listdir(d)):
            if f.endswith(('.fds', '_evac.out')):
                keep.append(os.path.join(d, f))
ndd = os.path.join(EP, 'nd')
for s in sorted(os.listdir(ndd)):
    for r in sorted(os.listdir(os.path.join(ndd, s))):
        p = os.path.join(ndd, s, r, 'nd.fds')
        if os.path.exists(p):
            keep.append(p)
od = os.path.join(HERE, 'orig')
for c in sorted(os.listdir(od)):
    d = os.path.join(od, c)
    if os.path.isdir(d):
        for f in sorted(os.listdir(d)):
            p = os.path.join(d, f)
            if os.path.isfile(p) and f.endswith(('.fds', '_evac.csv', '_evac.out', '.log')) and os.path.getsize(p) < 3_000_000:
                keep.append(p)
    elif c.endswith(('.py', '.csv')):
        keep.append(d)
for p in keep:
    if '__new' in p or p.endswith(HEAVY_OUT) or p == LIST:
        continue
    out.write(os.path.relpath(p, root).replace(os.sep, '/') + '\n')
out.close()
print('# total %d files, %.1f MB -> %s' % (len(keep), sum(os.path.getsize(p) for p in keep) / 1e6, LIST), file=sys.stderr)
