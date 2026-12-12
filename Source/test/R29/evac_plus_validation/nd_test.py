# -*- coding: utf-8 -*-
"""Опыт по воспроизводимости совместного расчёта (малая комната 10 x 6 x 2.4 м, пожар 2 x 2 м, 10 с).

Цель: определить, зависит ли невоспроизводимость шага по времени в совместном расчёте
от присутствия сетки эвакуации и унаследована ли она от исходного FDS+Evac.
Варианты:
  fire_only       - только пожарная сетка, сборка fds5ng
  fire_evac_old   - пожар + сетка эвакуации со штатным (агентным) движком, сборка fds5ng
  fire_evac_orig  - то же на эталонной сборке FDS 5.5.3
Каждый вариант запускается дважды (run1, run2) в отдельных каталогах.
"""
import os
import subprocess
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
ND = os.path.join(HERE, 'evacplus', 'nd')
NG = os.path.join(HERE, '..', 'fdse.exe')
ORIG = os.path.join(HERE, '..', 'FDS5', 'fds5_win_64.exe')

FIRE = """&HEAD CHID='nd', TITLE='nondeterminism test: room 10x6x2.4, fire 2x2 m' /
&MESH ID='FIRE', IJK=50,30,10, XB=0.0,10.0,0.0,6.0,0.0,2.4 /
&SURF ID='BURNER', HRRPUA=250.0 /
&VENT XB=4.0,6.0,2.0,4.0,0.0,0.0, SURF_ID='BURNER' /
&VENT XB=10.0,10.0,0.0,6.0,0.0,2.4, SURF_ID='OPEN' /
&TIME T_END=10.0 /
&DUMP DT_HRR=0.25, DIAGNOSTICS_INTERVAL=1 /
"""
EVAC = """&MISC EVACUATION_DRILL=.TRUE. /
&MESH ID='EVAC', IJK=50,30,1, XB=0.0,10.0,0.0,6.0,0.0,2.4, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /
&EXIT ID='ExitA', IOR=-1, XYZ=0.0,3.0,1.2, XB=0.0,0.0,2.0,4.0,0.0,2.4 /
&PERS ID='P1' /
&EVAC ID='PEOPLE', PERS_ID='P1', NUMBER_INITIAL_PERSONS=20, XB=6.0,9.0,2.0,4.0,0.0,2.4 /
"""
TAIL = "&TAIL /\n"
EVACP = """&MESH ID='EVAC', IJK=50,30,1, XB=0.0,10.0,0.0,6.0,0.0,2.4, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /
&MISC EVAC_PLUS=.TRUE. /
&EVPL DT=0.1, SEED=42, NLOCAL=8 /
&EVSG ID='S1', XB=9.0,1.0,3.0,3.0,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT='EX1' /
&EVEX ID='EX1', XB=0.0,0.0,3.0,3.0,0.0, WIDTH=2.0 /
&EVHR ID='H1', XB=6.0,9.0,2.0,4.0, N=20, CLASS='M0-3', T_PRE=0.0 /
"""

shutil.rmtree(ND, ignore_errors=True)
cases = [('fire_only', NG, FIRE + TAIL),
         ('fire_evac_old', NG, FIRE + EVAC + TAIL),
         ('fire_evac_orig', ORIG, FIRE + EVAC + TAIL),
         ('fire_evacplus', NG, FIRE + EVACP + TAIL),
         ('fire_evacplus_empty', NG, FIRE + EVACP.replace('&EVHR', '!EVHR') + TAIL)]
for name, exe, text in cases:
    for rep in ('run1', 'run2'):
        d = os.path.join(ND, name, rep)
        os.makedirs(d)
        with open(os.path.join(d, 'nd.fds'), 'w', newline='\n') as f:
            f.write(text)
        with open(os.path.join(d, 'run.log'), 'w') as log:
            r = subprocess.run([exe, 'nd.fds'], cwd=d, stdout=log, stderr=subprocess.STDOUT, timeout=500)
        last = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read().strip().splitlines()[-1]
        print('%-16s %s exit=%d  %s' % (name, rep, r.returncode, last[:60]))


def steps(d):
    p = os.path.join(d, 'nd_steps.csv')
    return [l.split(',') for l in open(p, encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:] if l.strip()]


def hrr(d):
    p = os.path.join(d, 'nd_hrr.csv')
    return [l for l in open(p, encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:] if l.strip()]


print()
for name, _, _ in cases:
    a, b = os.path.join(ND, name, 'run1'), os.path.join(ND, name, 'run2')
    try:
        sa, sb = steps(a), steps(b)
        eq = sum(1 for x, y in zip(sa, sb) if x[2] == y[2] and x[3] == y[3])
        print('%-16s steps(last rows) %d/%d  DT+T identical rows: %d' % (name, len(sa), len(sb), eq))
        ha, hb = hrr(a), hrr(b)
        print('%-16s hrr rows %d/%d  identical lines: %d' % ('', len(ha), len(hb), sum(1 for x, y in zip(ha, hb) if x == y)))
    except (OSError, IndexError) as e:
        print(name, 'no output', e)
