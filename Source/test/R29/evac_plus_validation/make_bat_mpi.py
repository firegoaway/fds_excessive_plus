# -*- coding: utf-8 -*-
"""Пишет bat-файл запуска fdse.exe через mpiexec -n <N> (ASCII, CRLF).

Аргументы: <подпапка внутри evacplus> <input.fds> <N> [имя bat без расширения]
"""
import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
sub, fds, n = sys.argv[1], sys.argv[2], sys.argv[3]
name = sys.argv[4] if len(sys.argv) > 4 else 'run_mpi'
bs = chr(92)
d = os.path.abspath(os.path.join(here, 'evacplus', sub))
txt = ('@echo off\n'
       'call "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1\n'
       'set I_MPI_ROOT=D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mpi' + bs + 'latest\n'
       'cd /d "' + d + '"\n'
       'mpiexec -n ' + n + ' -localonly ..' + bs + 'fdse.exe ' + fds + ' > run.log 2>&1\n'
       'echo exit=%ERRORLEVEL%\n')
with open(os.path.join(d, name + '.bat'), 'w', encoding='ascii', newline='') as f:
    f.write(txt.replace('\n', '\r\n'))
print(os.path.join(d, name + '.bat'))
