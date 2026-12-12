# -*- coding: utf-8 -*-
"""Диагностический бинарник: пересборка перечисленных файлов + линковка в _diag_full/diag_full.exe.

Использование: python make_diag_patch.py velo pres [..]
Требует предварительно собранного _diag_full (build_diag_full.bat).
"""
import os
import sys

BUILD = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..',
                                      'Build', 'impi_intel_win_ng'))
D = os.path.join(BUILD, '_diag_full')
SRC = os.path.abspath(os.path.join(BUILD, '..', '..', 'Source', 'fds5ng'))
bs = chr(92)
fort = ('prec cons type mesh devc func pois turb irad radi scrc smvv mpip cut_face part vege ctrl ieva evac evac_plus '
        'hvac mass wall fire velo pres init dump read divg main').split()
inc = ('set INC=/I"%CD%' + bs + 'mod" /I"%MKLROOT%' + bs + 'include" /I"%I_MPI_ROOT%' + bs + 'include' + bs
       + 'mpi" /I"%I_MPI_ROOT%' + bs + 'include"\n')
L = ['@echo off',
     'call "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1',
     'cd /d "%~dp0"',
     'set I_MPI_ROOT=D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mpi' + bs + 'latest',
     'set MKLLIBDIR=D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mkl' + bs + 'latest' + bs + 'lib',
     inc.rstrip('\n')]
for f in sys.argv[1:]:
    L.append('ifx /c /O2 /Zi /traceback -D_WIN32 /DWITH_MKL %INC% /wrap-margin- /module:"%CD%' + bs + 'mod" '
             '/object:"%CD%' + bs + '%s.obj" "%s" > compile_%s.log 2>&1' % (f, os.path.join(SRC, f + '.f90'), f))
    L.append('if errorlevel 1 (echo COMPILE %s FAILED & exit /b 1)' % f)
L.append('ifx -o diag_full.exe -D_WIN32 /O2 %INC% /wrap-margin- /F1000000000 /Zi /traceback isob.obj '
         + ' '.join(f + '.obj' for f in fort)
         + ' "%I_MPI_ROOT%' + bs + 'lib' + bs + 'impi.lib" "%MKLLIBDIR%' + bs + 'mkl_intel_lp64.lib" "%MKLLIBDIR%'
         + bs + 'mkl_core.lib" "%MKLLIBDIR%' + bs + 'mkl_sequential.lib" > link_patch.log 2>&1')
L.append('if errorlevel 1 (echo LINK FAILED) else (echo DIAG PATCH OK)')
with open(os.path.join(D, 'build_patch.bat'), 'w', encoding='ascii', newline='') as fh:
    fh.write('\r\n'.join(L) + '\r\n')
print(os.path.join(D, 'build_patch.bat'))
