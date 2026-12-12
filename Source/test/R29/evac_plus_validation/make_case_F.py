# -*- coding: utf-8 -*-
"""Совместный сценарий F: пожарный расчёт test/R29/54483d3d_detectors + эвакуация EVAC+.

Исходный файл сценария копируется дословно. Перед строкой &TAIL дописывается
только дополнительный блок: вторая сетка эвакуации и группы EVAC+.
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SRC_DIR = os.path.abspath(os.path.join(HERE, '..', '54483d3d_detectors', 'run_fdse_csvneg'))
SRC_FDS = os.path.abspath(os.path.join(HERE, '..', '54483d3d_detectors', '54483d3d_detectors.fds'))
OUT = os.path.join(HERE, 'evacplus', 'F_fire_54483d3d')

import gen_cases

BLOCK = gen_cases.hall('F', 'F: fire case 54483d3d + EVAC+', None, tend=400.0)
lines = []
skip = True
for ln in BLOCK.splitlines():
    if ln.startswith('&EVPL'):
        skip = False
    if not skip and not ln.startswith('&TAIL'):
        lines.append(ln)
INSERT = ["! --- EVAC+ additive block (validation, polygon test/R29) ---",
          "&MESH IJK=40,23,1, XB=-20.0,20.0,-12.0,11.0,0.0,3.0, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /",
          "&MISC EVAC_PLUS=.TRUE. /"] + lines + [""]

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    raw = open(SRC_FDS, 'rb').read()
    nl = b'\r\n' if b'\r\n' in raw else b'\n'
    text = raw.decode('utf-8')
    body = text.replace('\r\n', '\n')
    idx = body.rfind('&TAIL')
    assert idx > 0
    new = body[:idx] + '\n'.join(INSERT) + '\n' + body[idx:]
    with open(os.path.join(OUT, '54483d3d_detectors_evplus.fds'), 'w', encoding='ascii', newline='') as f:
        f.write(new.replace('\n', nl.decode()))
    shutil.copy2(os.path.join(SRC_DIR, '54483d3d_control.csv'), os.path.join(OUT, '54483d3d_control.csv'))
    bat = ['@echo off',
           'call "D:\\Intel\\oneAPI\\setvars.bat" intel64 >nul 2>&1',
           'cd /d "%s"' % OUT.replace('/', '\\'),
           '..\\fdse.exe 54483d3d_detectors_evplus.fds > run.log 2>&1',
           'echo F_fire_54483d3d exit=%ERRORLEVEL%']
    with open(os.path.join(OUT, 'run.bat'), 'w', encoding='ascii', newline='\r\n') as f:
        f.write('\n'.join(bat) + '\n')
    print('written', OUT, 'inserted lines:', len(INSERT))
