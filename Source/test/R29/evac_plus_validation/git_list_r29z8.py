# -*- coding: utf-8 -*-
"""Список файлов полигона evac_plus_validation для коммита R29z8 (git add -f).
Включаются скрипты, итог регрессии и мелкие табличные результаты опыта G (evacplus/nd_final)."""
import os
import subprocess
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..'))
V = os.path.join(REPO, 'Source', 'test', 'R29', 'evac_plus_validation')
NEW_SCRIPTS = ['g_final.py', 'f_bisect.py', 'f_bisect2.py', 'f_bisect3.py', 'f_bisect4.py', 'reg_full.py', 's2_runs.py',
               'make_dbg.py', 'make_dbg2.py', '_cleanup_r29z8.py', 'reg_full_result.txt']
KEEP = ('nd.fds', 'run.log', 'nd_steps.csv', 'nd_hrr.csv', 'nd_evac.out', 'nd.out')
files = []
for s in NEW_SCRIPTS:
    p = os.path.join(V, s)
    if os.path.exists(p):
        files.append(p)
nd = os.path.join(V, 'evacplus', 'nd_final')
total = 0
for case in sorted(os.listdir(nd)):
    for rep in ('run1', 'run2'):
        d = os.path.join(nd, case, rep)
        if not os.path.isdir(d):
            continue
        for f in KEEP:
            p = os.path.join(d, f)
            if os.path.exists(p) and os.path.getsize(p) < 300000:
                files.append(p)
                total += os.path.getsize(p)
print('files:', len(files), '| nd_final bytes: %.2f MB' % (total / 1048576))
if len(sys.argv) > 1 and sys.argv[1] == 'add':
    subprocess.run(['git', 'add', '-f', '--'] + files, cwd=REPO, check=True)
    print('staged')
