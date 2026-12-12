# -*- coding: utf-8 -*-
"""Полная диагностическая сборка fds5ng: флаги релиза (/O2) плюс /Zi /traceback.

Каталог результата: Build/impi_intel_win_ng/_diag_full. Релизные объекты не трогает.
"""
import os

BUILD = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..',
                                      'Build', 'impi_intel_win_ng'))
OUT = os.path.join(BUILD, '_diag_full')
os.makedirs(OUT, exist_ok=True)
SRC = os.path.abspath(os.path.join(BUILD, '..', '..', 'Source', 'fds5ng'))
bs = chr(92)
FORT = ('prec cons type mesh devc func pois turb irad radi scrc smvv mpip cut_face part vege ctrl ieva evac evac_plus '
        'hvac mass wall fire velo pres init dump read divg main').split()
lines = ['@echo off',
         'call "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1',
         'cd /d "%~dp0"',
         'set I_MPI_ROOT=D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mpi' + bs + 'latest',
         'set MKLLIBDIR=D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mkl' + bs + 'latest' + bs + 'lib',
         'set INC=/I"%CD%' + bs + 'mod" /I"%MKLROOT%' + bs + 'include" /I"%I_MPI_ROOT%' + bs + 'include' + bs + 'mpi" /I"%I_MPI_ROOT%' + bs + 'include"',
         'if not exist mod mkdir mod']
lines.append('icx /c -D_WIN32 -Dpp_noappend /O2 /Zi /I"%CD%' + bs + 'mod" /Fo"%CD%' + bs + 'isob.obj" "%s" > compile_isob.log 2>&1'
             % os.path.join(SRC, 'isob.c'))
lines.append('if errorlevel 1 echo COMPILE isob FAILED')
for f in FORT:
    lines.append('ifx /c /O2 /Zi /traceback -D_WIN32 /DWITH_MKL %INC% /wrap-margin- /module:"%CD%' + bs + 'mod" '
                 '/object:"%CD%' + bs + '%s.obj" "%s" > compile_%s.log 2>&1' % (f, os.path.join(SRC, f + '.f90'), f))
    lines.append('if errorlevel 1 echo COMPILE %s FAILED' % f)
link = ('ifx -o diag_full.exe -D_WIN32 /O2 %INC% /wrap-margin- /F1000000000 /Zi /traceback '
        + ' '.join('isob.obj ' + f + '.obj' for f in FORT)
        + ' "%I_MPI_ROOT%' + bs + 'lib' + bs + 'impi.lib" "%MKLLIBDIR%' + bs + 'mkl_intel_lp64.lib" "%MKLLIBDIR%' + bs + 'mkl_core.lib" "%MKLLIBDIR%' + bs + 'mkl_sequential.lib" > link.log 2>&1')
lines.append(link)
lines.append('if errorlevel 1 (echo LINK FAILED) else (echo DIAG FULL BUILD OK)')
with open(os.path.join(OUT, 'build_diag_full.bat'), 'w', encoding='ascii', newline='') as fh:
    fh.write('\r\n'.join(lines) + '\r\n')
print(OUT)
