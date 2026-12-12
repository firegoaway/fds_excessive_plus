# -*- coding: utf-8 -*-
"""Серия расчётов EVAC+: ширина дверного проёма x численность (полигон test/R29, зал 40 x 23 м).

Шесть полупроходов, каждый со своим выходом. Состав: 60 % М0-3, 25 % М1, 15 % М2.
"""
import os
import gen_cases

OUT = os.path.join(gen_cases.OUT, 'sweep')
CASES = []
for w in (0.9, 1.2, 1.5, 1.8, 2.4):
    for sc in (1, 2):
        CASES.append(('sw_w%03d_n%d' % (int(round(w * 100)), sc * 360), w, sc))
for sc in (1, 2, 3):
    CASES.append(('sw_open_n%d' % (sc * 360), None, sc))

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    lines = ['@echo off', 'call "D:\\Intel\\oneAPI\\setvars.bat" intel64 >nul 2>&1']
    for tag, w, sc in CASES:
        text = gen_cases.hall('sw', 'sweep %s' % tag, w, tend=600.0, scale=sc)
        d = os.path.join(OUT, tag)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, 'vpsw.fds'), 'w', encoding='ascii', newline='\n') as f:
            f.write(text)
        lines.append('cd /d "%s"' % d.replace('/', '\\'))
        lines.append('..\\..\\fdse.exe vpsw.fds > run.log 2>&1')
        lines.append('echo %s exit=%%ERRORLEVEL%%' % tag)
    with open(os.path.join(OUT, 'run_sweep.bat'), 'w', encoding='ascii', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')
    print('cases:', len(CASES))
