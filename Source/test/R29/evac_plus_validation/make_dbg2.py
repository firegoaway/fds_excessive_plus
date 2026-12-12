# -*- coding: utf-8 -*-
"""Зонд 2: контрольные точки в init.f90 (INIT_WALL_CELL, блок R29r cut-face).
Компилируется только init_dbg.f90, остальное — из штатной сборки. Выход: _dbg/dbg2.chk"""
import os
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..'))
SRC = os.path.join(REPO, 'Source', 'fds5ng')
BUILD = os.path.join(REPO, 'Build', 'impi_intel_win_ng')
DBG = os.path.join(BUILD, '_dbg')

s = open(os.path.join(SRC, 'init.f90'), encoding='latin-1').read().replace('\r\n', '\n')


def after(anchor, text, nth=0):
    global s
    i = -1
    for _ in range(nth + 1):
        i = s.index(anchor, i + 1)
    s = s[:i + len(anchor):] + text + s[i + len(anchor):]


P = ("   IF (I_OBST>0 .AND. IOR/=0 .AND. .NOT.EVACUATION_ONLY(NM)) THEN\n"
     "      IF (MESHES(NM)%OBSTRUCTION(I_OBST)%CUT_FACE) THEN\n"
     "         WRITE(2002,'(A,2I4,6I5,3I6)') 'w',NM,I_OBST,I,J,K,IOR,SIZE(X)-2,SIZE(Y)-2,SIZE(Z)-2\n"
     "      ENDIF\n"
     "   ENDIF\n")
after("M%E_WALL(IW) = SF%EMISSIVITY\n", P)
after("      M%CFACE_CEN(:,IW) = CF_LOCAL%XYZCEN\n",
      "      WRITE(2002,'(A,4ES24.16)') '   cf',CF_LOCAL%AREA_FRAC,CF_LOCAL%VOLUME_FRAC,CF_LOCAL%AREA,OBX%XB_INPUT(5)\n", 0)
open(os.path.join(DBG, 'init_dbg.f90'), 'w', encoding='latin-1', newline='\n').write(s)

bat = open(os.path.join(DBG, 'build_dbg.bat'), encoding='latin-1').read().replace('\r\n', '\n')
lines = bat.split('\n')
out = []
for l in lines:
    if l.startswith('ifx /c '):
        l = l.replace('_dbg\\main.obj', '_dbg\\init.obj').replace('_dbg\\main_dbg.f90', '_dbg\\init_dbg.f90')
    if l.startswith('ifx -o '):
        assert l.count(' init.obj') == 1, l.count(' init.obj')
        l = l.replace(' init.obj', ' _dbg\\init.obj').replace(' _dbg\\main.obj', ' main.obj')
        l = l.replace('_dbg\\dbg.exe', '_dbg\\dbg2.exe')
    out.append(l)
open(os.path.join(DBG, 'build_dbg2.bat'), 'w', encoding='latin-1', newline='\r\n').write('\n'.join(out))
print('written; init.f90 lines', s.count('\n'))
