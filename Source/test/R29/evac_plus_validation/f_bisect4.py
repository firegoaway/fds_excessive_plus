# -*- coding: utf-8 -*-
"""Опыт: зависит ли геометрия пожарной сетки (VOLUME_FACTOR, ALPHA_CF_W) от обработки препятствий
на сетке эвакуации. Варианты препятствий в малом полигоне (T_END = 3 с, сравнение пожар + EVAC+ с чисто пожарным)."""
import os
import shutil
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
EXE = os.path.join(EP, 'fdse.exe')
WORK = os.path.join(EP, 'f_bisect4')
ND = """&HEAD CHID='x' /
&MESH ID='FIRE', IJK=50,30,10, XB=0.0,10.0,0.0,6.0,0.0,2.4 /
&SURF ID='BURNER', HRRPUA=250.0 /
&VENT XB=4.0,6.0,2.0,4.0,0.0,0.0, SURF_ID='BURNER' /
&VENT XB=10.0,10.0,0.0,6.0,0.0,2.4, SURF_ID='OPEN' /
@OBST@
&TIME T_END=3.0 /
&DUMP DT_HRR=0.1 /
"""
O = {
    'aligned': "&OBST XB=1.0,3.0,1.0,2.0,0.0,1.2 /\n&OBST XB=7.0,9.0,4.0,5.0,0.0,0.8 /\n",
    'aligned_noevac': "&OBST XB=1.0,3.0,1.0,2.0,0.0,1.2, EVACUATION=.FALSE. /\n&OBST XB=7.0,9.0,4.0,5.0,0.0,0.8, EVACUATION=.FALSE. /\n",
    'aligned_nocut': "&OBST XB=1.0,3.0,1.0,2.0,0.0,1.2, CUT_FACE=.FALSE. /\n&OBST XB=7.0,9.0,4.0,5.0,0.0,0.8, CUT_FACE=.FALSE. /\n",
    'unaligned': "&OBST XB=1.05,3.1,1.02,2.03,0.0,1.13 /\n&OBST XB=7.01,9.07,4.03,5.02,0.0,0.77 /\n",
    'unaligned_nocut': "&OBST XB=1.05,3.1,1.02,2.03,0.0,1.13, CUT_FACE=.FALSE. /\n&OBST XB=7.01,9.07,4.03,5.02,0.0,0.77, CUT_FACE=.FALSE. /\n",
    'none': "",
}
EV = "&MESH ID='EVAC', IJK=50,30,1, XB=0.0,10.0,0.0,6.0,0.0,2.4, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /\n"
NET = "&MISC EVAC_PLUS=.TRUE. /\n&EVPL DT=0.1, SEED=42, NLOCAL=8 /\n&EVSG ID='S1', XB=9.0,1.0,3.0,3.0,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT='EX1' /\n&EVEX ID='EX1', XB=0.0,0.0,3.0,3.0,0.0, WIDTH=2.0 /\n"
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


for name, ob in O.items():
    body = ND.replace('@OBST@', ob)
    a, oka = run(name, 'pure', body + "&TAIL /\n")
    b, okb = run(name, 'joint', body + EV + NET + "&TAIL /\n")
    print('%-17s pure ok=%s joint ok=%s  hrr identical: %-5s' % (name, oka, okb, a == b))
