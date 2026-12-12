# -*- coding: utf-8 -*-
"""Три запуска минимального примера S2 (пожарная сетка + сетка эвакуации): один процесс, два, три.

Используются готовые run.bat, run_n2.bat, run_n3.bat (ссылаются на ..\\fdse.exe). Удаляются только
выходные файлы с префиксом s2_ в нижнем регистре, входной файл S2_fire_evac_sameext.fds не трогается.
"""
import glob
import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
S2 = os.path.join(HERE, 'evacplus', 'S2_fire_evac_sameext')
assert os.path.exists(os.path.join(S2, 'S2_fire_evac_sameext.fds')), 'input file missing'


def outputs():
    keep = {'S2_fire_evac_sameext.fds', 'run.bat', 'run_n2.bat', 'run_n3.bat', 'run_gdb.bat'}
    return [os.path.join(S2, f) for f in os.listdir(S2) if f not in keep]


def clean():
    for p in outputs():
        if os.path.isfile(p):
            os.remove(p)


clean()
for b in ('run', 'run_n2', 'run_n3'):
    subprocess.run(['cmd', '/c', os.path.join(S2, b + '.bat')], cwd=S2, capture_output=True)
    logp = os.path.join(S2, 'run.log')
    lines = open(logp, encoding='utf-8', errors='replace').read().splitlines() if os.path.exists(logp) else []
    key = [l.strip() for l in lines if 'STOP' in l or 'ERROR: ev' in l or 'forrtl' in l or 'does not exist' in l]
    print('%-7s %s' % (b, ' | '.join(key[:2])[:150]))
    clean()
print('files left:', sorted(os.listdir(S2)))
