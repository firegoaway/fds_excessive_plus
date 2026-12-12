# -*- coding: utf-8 -*-
"""Генерирует Build/impi_intel_win_ng/_build_r29z7.bat: компиляция изменённых файлов R29z7
(evac.f90 -> read.f90 -> main.f90) с флагами релиза и монолитная линковка без /Qipo."""
import os

BUILD = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..',
                                      'Build', 'impi_intel_win_ng'))
bs = chr(92)
mpi = 'D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mpi' + bs + 'latest'
src = '..' + bs + '..' + bs + 'Source' + bs + 'fds5ng' + bs
L = ['@echo off',
     'call "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1',
     'cd /d "%~dp0"']
FILES = ('init', 'evac', 'read', 'velo', 'main')   # R29z8: добавлен init.f90 (переключение указателей сетки)
for f in FILES:
    L.append('echo === R29z7 compile %s.f90 ===' % f)
    L.append('ifx /c /D_WIN32 /O2 /I"%s' % mpi + bs + 'include' + bs + 'mpi" /I"%s' % mpi + bs + 'include" '
             '/wrap-margin- /module:"%CD%" /object:"%CD%' + bs + '%s.obj" %s%s.f90 > compile_r29z7_%s.log 2>&1' % (f, src, f, f))
    L.append('if errorlevel 1 (echo FAILED: %s.f90 & exit /b 1)' % f)
L += ['echo === R29z7 link ===',
      'call LINK_MONOLITHIC_NO_IPO.bat > link_r29z7.log 2>&1',
      'if exist fds5_impi_intel_win.exe (echo R29Z7 BUILD OK) else (echo FAILED: link & exit /b 1)']
with open(os.path.join(BUILD, '_build_r29z7.bat'), 'w', encoding='ascii', newline='') as fh:
    fh.write('\r\n'.join(L) + '\r\n')
print(os.path.join(BUILD, '_build_r29z7.bat'))
