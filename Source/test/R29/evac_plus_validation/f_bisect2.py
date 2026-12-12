# -*- coding: utf-8 -*-
"""Гипотеза: отличие совместного расчёта от чисто пожарного зависит от соотношения разбиений сеток.
Варианты сетки эвакуации в сценарии 54483d3d (T_END = 3 с): 40x46 (как в F), 80x46 (как пожарная),
а также малый полигон с грубой сеткой эвакуации. Сравнение пожар + EVAC+ с чисто пожарным расчётом."""
import os
import shutil
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
EXE = os.path.join(EP, 'fdse.exe')
SRC = os.path.join(HERE, '..', '54483d3d_detectors', '54483d3d_detectors.fds')
WORK = os.path.join(EP, 'f_bisect2')
fire = open(SRC, encoding='ascii', errors='replace').read().replace('\r\n', '\n')
fire = fire.replace('T_END=360', 'T_END=3.0').replace('&DUMP DT_RESTART=360 DIAGNOSTICS_INTERVAL=1/', '&DUMP DIAGNOSTICS_INTERVAL=1, DT_HRR=0.05 /')
joint = open(os.path.join(EP, 'F_fire_single', '54483d3d_detectors_evplus.fds'), encoding='ascii', errors='replace').read().replace('\r\n', '\n')
i0 = joint.index('&MESH IJK=40,46,1')
i1 = joint.index('&TAIL')
JB = joint[i0:i1]
cases = {'evac40': JB, 'evac80': JB.replace('&MESH IJK=40,46,1', '&MESH IJK=80,46,1', 1), 'evac20': JB.replace('&MESH IJK=40,46,1', '&MESH IJK=20,23,1', 1)}

FIRE_ND = """&HEAD CHID='ndm' /
&MESH ID='FIRE', IJK=50,30,10, XB=0.0,10.0,0.0,6.0,0.0,2.4 /
&SURF ID='BURNER', HRRPUA=250.0 /
&VENT XB=4.0,6.0,2.0,4.0,0.0,0.0, SURF_ID='BURNER' /
&VENT XB=10.0,10.0,0.0,6.0,0.0,2.4, SURF_ID='OPEN' /
&TIME T_END=3.0 /
&DUMP DT_HRR=0.1 /
"""
NET = ("&MISC EVAC_PLUS=.TRUE. /\n&EVPL DT=0.1, SEED=42, NLOCAL=8 /\n&EVSG ID='S1', XB=9.0,1.0,3.0,3.0,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT='EX1' /\n"
       "&EVEX ID='EX1', XB=0.0,0.0,3.0,3.0,0.0, WIDTH=2.0 /\n")


def em(ijk):
    return "&MESH ID='EVAC', IJK=%s, XB=0.0,10.0,0.0,6.0,0.0,2.4, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /\n" % ijk


cases2 = {'nd_evac50': FIRE_ND + em('50,30,1') + NET + "&TAIL /\n",
          'nd_evac25': FIRE_ND + em('25,15,1') + NET + "&TAIL /\n",
          'nd_evac100': FIRE_ND + em('100,60,1') + NET + "&TAIL /\n"}
shutil.rmtree(WORK, ignore_errors=True)


def run(name, sub, body):
    d = os.path.join(WORK, name, sub)
    os.makedirs(d)
    open(os.path.join(d, 'x.fds'), 'w', newline='\n').write(body)
    subprocess.run('cmd /c ""%s" x.fds > run.log 2>&1"' % EXE, cwd=d, capture_output=True)
    g = [x for x in os.listdir(d) if x.endswith('_hrr.csv')]
    rows = [l.strip() for l in open(os.path.join(d, g[0]), encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:] if l.strip()] if g else None
    log = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read().splitlines()
    return rows, any('completed successfully' in l for l in log[-3:])


for name, jb in cases.items():
    a, oka = run(name, 'pure', fire.replace('&TAIL', "&TAIL"))
    b, okb = run(name, 'joint', fire.replace('&TAIL', jb + "&TAIL"))
    print('%-12s pure ok=%s joint ok=%s  hrr identical: %-5s rows %s/%s' % (name, oka, okb, a == b, len(a or []), len(b or [])))
for name, body in cases2.items():
    a, oka = run(name, 'pure', FIRE_ND + "&TAIL /\n")
    b, okb = run(name, 'joint', body)
    print('%-12s pure ok=%s joint ok=%s  hrr identical: %-5s rows %s/%s' % (name, oka, okb, a == b, len(a or []), len(b or [])))
