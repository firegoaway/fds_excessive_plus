# -*- coding: utf-8 -*-
"""Генератор расчётных сценариев EVAC+ на полигоне test/R29.

Геометрия полигона принята по сценарию Source/test/R29/54483d3d_detectors
(зал 40 x 23 м, сетка расчетной области x = -20..20 м, y = -12..11 м).
Скрипт только создаёт входные файлы, исходный код решателя не затрагивается.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'evacplus')
EXE_SRC = os.path.abspath(os.path.join(HERE, '..', 'fdse.exe'))

HEAD_A = """&HEAD CHID='vp{tag}' TITLE='EVAC+ validation {title}' /
! Scenario {name}. Polygon test/R29 (54483d3d): {desc}
&MESH IJK=40,20,1, XB=0.0,40.0,0.0,2.0,0.0,3.0, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /
&TIME T_END={tend} /
&MISC EVACUATION_DRILL=.TRUE., EVAC_PLUS=.TRUE. /

&EVPL DT=0.1, SEED=42, NLOCAL=8, PROTOCOL_DT=1.0{wander} /
&EVSG ID='CORR', XB=0.0,40.0,1.0,1.0,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT='EXIT1' /
&EVEX ID='EXIT1', XB=40.0,40.0,1.0,1.0,0.0, WIDTH=2.0 /
&EVHR ID='P1', XB=0.0,10.0,0.0,2.0, N=100, CLASS='M0-3', T_PRE=0.0 /

&TAIL /
"""

AISLES = [('A1', -7.0), ('A2', -0.5), ('A3', 6.0)]
ZONES = [(-18.0, -6.0), (-6.0, 6.0), (6.0, 18.0)]
GROUPS = [('M0-3', 24), ('M1', 10), ('M2', 6)]


def hall(tag, title, door_w, wander='', tend=400.0, split=True, scale=1):
    """split=True: six half aisles, each with its own exit.
    split=False: three through aisles with two exits each (route is chosen
    for the segment as a whole, not for the agent position)."""
    L = []
    L.append("&HEAD CHID='vp%s' TITLE='EVAC+ validation %s' /" % (tag, title))
    L.append("! Scenario %s. Polygon test/R29 (54483d3d): hall 40 x 23 m, three aisles 2 m wide," % title)
    L.append("! six exits in the end walls. 120 persons per aisle: 60 %% M0-3, 25 %% M1, 15 %% M2.")
    L.append("&MESH IJK=40,23,1, XB=-20.0,20.0,-12.0,11.0,0.0,3.0, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /")
    L.append("&TIME T_END=%.1f /" % tend)
    L.append("&MISC EVACUATION_DRILL=.TRUE., EVAC_PLUS=.TRUE. /")
    L.append("")
    L.append("&EVPL DT=0.1, SEED=42, NLOCAL=8, PROTOCOL_DT=10.0%s /" % wander)
    for name, y in AISLES:
        if split:
            for side, x1, x2 in (('w', -20.0, 0.0), ('e', 0.0, 20.0)):
                nxt = "'D%s%s'" % (name, side) if door_w is not None else "'EX%s%s'" % (name, side)
                L.append("&EVSG ID='%s%s', XB=%.1f,%.1f,%.1f,%.1f,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT=%s /"
                         % (name, side, x1, x2, y, y, nxt))
        else:
            nxt = "'D%sw','D%se'" % (name, name) if door_w is not None else "'EX%sw','EX%se'" % (name, name)
            L.append("&EVSG ID='%s', XB=-20.0,20.0,%.1f,%.1f,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT=%s /" % (name, y, y, nxt))
    for name, y in AISLES:
        for side, x in (('w', -20.0), ('e', 20.0)):
            if door_w is not None:
                L.append("&EVSG ID='D%s%s', XB=%.1f,%.1f,%.1f,%.1f,0.0, WIDTH=%.1f, KIND='DOOR', NEXT='EX%s%s' /"
                         % (name, side, x, x, y, y, door_w, name, side))
            L.append("&EVEX ID='EX%s%s', XB=%.1f,%.1f,%.1f,%.1f,0.0, WIDTH=%.1f /" % (name, side, x, x, y, y, door_w or 2.0))
    if split:
        zones = [(-18.0, -6.0, 2), (-6.0, 0.0, 1), (0.0, 6.0, 1), (6.0, 18.0, 2)]
    else:
        zones = [(-18.0, -6.0, 2), (-6.0, 6.0, 2), (6.0, 18.0, 2)]
    for name, y in AISLES:
        for zi, (x1, x2, k) in enumerate(zones, 1):
            for cls, n in GROUPS:
                L.append("&EVHR ID='%s_Z%d_%s', XB=%.1f,%.1f,%.1f,%.1f, N=%d, CLASS='%s', T_PRE=0.0 /"
                         % (name, zi, cls, x1, x2, y - 1.0, y + 1.0, n * k * scale // 2, cls))
    L.append("")
    L.append("&TAIL /")
    return "\n".join(L) + "\n"


CASES = {
    'A_corridor': HEAD_A.format(tag='A', name='A', title='A: corridor 40 x 2 m, 100 persons',
                                desc='axial aisle 40 m', tend=150.0, wander=''),
    'B_hall': hall('B', 'B: hall 40 x 23 m, 360 persons', None),
    'B0_hall_single_route': hall('B0', 'B0: hall, three through aisles', None, split=False),
    'B2_hall_doors12': hall('B2', 'B2: hall, doors 1.2 m', 1.2),
    'C_hall_wander': hall('C', 'C: hall, WANDER 100 runs', None, wander=", MODE='WANDER', RUNS=100, PROB=0.999"),
}

SWEEP = []
for _w in (0.9, 1.2, 1.5, 1.8, 2.4):
    for _sc in (1, 2):
        SWEEP.append(('sw_w%03d_n%d' % (int(_w * 100), _sc * 360),
                      hall('sw', 'sweep', _w, scale=_sc)))
for _sc in (1, 2, 3):
    SWEEP.append(('sw_open_n%d' % (_sc * 360), hall('sw', 'sweep', None, tend=600.0, scale=_sc)))

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for tag, text in CASES.items():
        d = os.path.join(OUT, tag)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, 'vp%s.fds' % tag), 'w', encoding='ascii', newline='\n') as f:
            f.write(text)
        print('written', os.path.join(d, 'vp%s.fds' % tag), len(text.splitlines()), 'lines')
    lines = ['@echo off', 'call "D:\\Intel\\oneAPI\\setvars.bat" intel64 >nul 2>&1']
    for tag in CASES:
        lines.append('cd /d "%s"' % os.path.join(OUT, tag).replace('/', '\\'))
        lines.append('..\\fdse.exe vp%s.fds > run.log 2>&1' % tag)
        lines.append('echo %s exit=%%ERRORLEVEL%%' % tag)
    with open(os.path.join(OUT, 'run_all.bat'), 'w', encoding='ascii', newline='\r\n') as f:
        f.write("\n".join(lines) + "\n")
    import shutil
    if not os.path.exists(os.path.join(OUT, 'fdse.exe')):
        shutil.copy2(EXE_SRC, os.path.join(OUT, 'fdse.exe'))
    print('fdse.exe copied from', EXE_SRC)
