# -*- coding: utf-8 -*-
"""Пишет ASCII/CRLF bat-файл запуска (без %-форматирования, во избежание искажений в оболочке)."""
import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
exe = sys.argv[1]            # например ..\fdse.exe
fds = sys.argv[2]            # имя входного файла
sub = sys.argv[3] if len(sys.argv) > 3 else ''   # подпапка
bs = chr(92)
d = os.path.abspath(os.path.join(here, 'evacplus', sub))
txt = ('@echo off\n'
       'call "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1\n'
       'cd /d "' + d + '"\n'
       + exe + ' ' + fds + ' > run.log 2>&1\n')
with open(os.path.join(d, 'run.bat'), 'w', encoding='ascii', newline='') as f:
    f.write(txt.replace('\n', '\r\n'))
print(txt)
