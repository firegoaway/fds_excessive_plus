# -*- coding: utf-8 -*-
"""Опыт G (итоговый): воспроизводимость и совпадение с чисто пожарным расчётом.
Малая комната 10 x 6 x 2.4 м, очаг 2 x 2 м, 10 с. Каждый вариант в двух повторах.
Сравнение: столбцы Step, DT, T файла steps.csv и файл hrr.csv (без отметок времени)."""
import os
import shutil
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
ND = os.path.join(HERE, 'evacplus', 'nd_final')
NG = os.path.join(HERE, 'evacplus', 'fdse_new.exe')
ORIG = os.path.join(HERE, '..', 'FDS5', 'fds5_win_64.exe')

FIRE = """&HEAD CHID='nd', TITLE='experience G: room 10x6x2.4, fire 2x2 m' /
&MESH ID='FIRE', IJK=50,30,10, XB=0.0,10.0,0.0,6.0,0.0,2.4 /
&SURF ID='BURNER', HRRPUA=250.0 /
&VENT XB=4.0,6.0,2.0,4.0,0.0,0.0, SURF_ID='BURNER' /
&VENT XB=10.0,10.0,0.0,6.0,0.0,2.4, SURF_ID='OPEN' /
@OBST@
&TIME T_END=10.0 /
&DUMP DT_HRR=0.25, DIAGNOSTICS_INTERVAL=1 /
"""
OBST = "&OBST XB=1.0,3.0,1.0,2.0,0.0,1.2 /\n&OBST XB=7.01,9.07,4.03,5.02,0.0,0.77 /\n"
EM = "&MESH ID='EVAC', IJK=50,30,1, XB=0.0,10.0,0.0,6.0,0.0,2.4, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /\n"
EVACP = ("&MISC EVAC_PLUS=.TRUE. /\n&EVPL DT=0.1, SEED=42, NLOCAL=8 /\n"
         "&EVSG ID='S1', XB=9.0,1.0,3.0,3.0,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT='EX1' /\n"
         "&EVEX ID='EX1', XB=0.0,0.0,3.0,3.0,0.0, WIDTH=2.0 /\n"
         "&EVHR ID='H1', XB=6.0,9.0,2.0,4.0, N=20, CLASS='M0-3', T_PRE=0.0 /\n")
OLD = ("&MISC EVACUATION_DRILL=.FALSE. /\n" + EM +
       "&EXIT ID='ExitA', IOR=-1, XYZ=0.0,3.0,1.2, XB=0.0,0.0,2.0,4.0,0.0,2.4 /\n"
       "&PERS ID='P1' /\n&EVAC ID='PEOPLE', PERS_ID='P1', NUMBER_INITIAL_PERSONS=20, XB=6.0,9.0,2.0,4.0,0.0,2.4 /\n")
TAIL = "&TAIL /\n"

# name, exe, body, reference variant for comparison with pure fire
CASES = [
    ('G1_fire', NG, FIRE.replace('@OBST@', '') + TAIL, None),
    ('G2_fire_obst', NG, FIRE.replace('@OBST@', OBST) + TAIL, None),
    ('G3_evp', NG, FIRE.replace('@OBST@', '') + EM + EVACP + TAIL, 'G1_fire'),
    ('G4_evp_obst', NG, FIRE.replace('@OBST@', OBST) + EM + EVACP + TAIL, 'G2_fire_obst'),
    ('G5_evp_obst_nopeople', NG, FIRE.replace('@OBST@', OBST) + EM + EVACP.replace('&EVHR', '!EVHR') + TAIL, 'G2_fire_obst'),
    ('G6_stock_ng', NG, FIRE.replace('@OBST@', OBST) + OLD + TAIL, 'G2_fire_obst'),
    ('G7_stock_553', ORIG, FIRE.replace('@OBST@', OBST) + OLD + TAIL, 'G2_fire_obst'),
]
shutil.rmtree(ND, ignore_errors=True)


def run(name, rep, exe, body):
    d = os.path.join(ND, name, rep)
    os.makedirs(d)
    if exe == ORIG:
        body = body.replace(', DIAGNOSTICS_INTERVAL=1', '')
    open(os.path.join(d, 'nd.fds'), 'w', newline='\n').write(body)
    if not os.path.exists(exe):
        return None, 'no exe'
    with open(os.path.join(d, 'run.log'), 'w') as log:
        r = subprocess.run([exe, 'nd.fds'], cwd=d, stdout=log, stderr=subprocess.STDOUT, timeout=900)
    last = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read().strip().splitlines()[-1]
    ok = 'completed successfully' in last
    return d, ('ok' if ok else 'FAILED: ' + last[:70])


def steps(d):
    p = os.path.join(d, 'nd_steps.csv')
    if not os.path.exists(p):
        return None
    out = []
    for l in open(p, encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:]:
        if l.strip():
            c = l.split(',')
            out.append((c[0], c[2], c[3]))
    return out


def hrr(d):
    p = os.path.join(d, 'nd_hrr.csv')
    if not os.path.exists(p):
        return None
    return [l for l in open(p, encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:] if l.strip()]


R = {}
for name, exe, body, ref in CASES:
    for rep in ('run1', 'run2'):
        d, st = run(name, rep, exe, body)
        R[(name, rep)] = d
    a, b = R[(name, 'run1')], R[(name, 'run2')]
    if a is None or b is None:
        print('%-24s %s' % (name, st))
        continue
    sa, sb = steps(a), steps(b)
    if sa is None or sb is None:
        print('%-24s no steps file' % name)
        continue
    same = len(sa) == len(sb) and sa == sb
    line = '%-24s repeats: %-5s rows %d/%d' % (name, same, len(sa), len(sb))
    if ref:
        s0 = steps(R[(ref, 'run1')])
        eq = s0 is not None and len(sa) == len(s0) and sa == s0
        hh = hrr(a) == hrr(R[(ref, 'run1')])
        line += '  | vs %s: steps %s, hrr %s' % (ref, eq, hh)
    print(line)
