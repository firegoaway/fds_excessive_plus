# -*- coding: utf-8 -*-
"""Отладочная сборка с контрольными суммами полей пожарной сетки (исходник main.f90 не изменяется).

Копия main.f90 с вставками пишется в Build/impi_intel_win_ng/_dbg/main_dbg.f90, компилируется с флагами
релиза и линкуется с остальными объектами релиза в _dbg/dbg.exe. Контрольные точки (файл dbg.chk):
  c0 - начало шага (до EVAC_MAIN_LOOP), c1 - после EVAC_MAIN_LOOP, c2 - после COMPUTE_FINITE_DIFFERENCES_1,
  c3 - после подбора шага и решения давления, c4 - после продвижения времени, c5 - после корректора.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..', '..'))
BUILD = os.path.join(ROOT, 'Build', 'impi_intel_win_ng')
DBG = os.path.join(BUILD, '_dbg')
bs = chr(92)
src = open(os.path.join(ROOT, 'Source', 'fds5ng', 'main.f90'), 'rb').read().decode('latin-1').replace('\r\n', '\n')

NC = int(sys.argv[1]) if len(sys.argv) > 1 else 3


def chk(tag):
    t = tag.replace('%', '%%')
    return ('   IF (ICYC<=@NC@) THEN\n'
            '      WRITE(2001,\'(A,I4,3ES24.16)\') \'@T@ t dt dtn\',ICYC,T(1),MESHES(1)%DT,MESHES(1)%DT_NEXT\n'
            '      WRITE(2001,\'(A,6ES24.16)\') \'@T@ U V W US VS WS\',SUM(MESHES(1)%U),SUM(MESHES(1)%V),SUM(MESHES(1)%W),SUM(MESHES(1)%US),SUM(MESHES(1)%VS),SUM(MESHES(1)%WS)\n'
            '      WRITE(2001,\'(A,6ES24.16)\') \'@T@ D DS H HS FVX FVY\',SUM(MESHES(1)%D),SUM(MESHES(1)%DS),SUM(MESHES(1)%H),SUM(MESHES(1)%HS),SUM(MESHES(1)%FVX),SUM(MESHES(1)%FVY)\n'
            '      WRITE(2001,\'(A,6ES24.16)\') \'@T@ FVZ KRES RHO RHOS TMP\',SUM(MESHES(1)%FVZ),SUM(MESHES(1)%KRES),SUM(MESHES(1)%RHO),SUM(MESHES(1)%RHOS),SUM(MESHES(1)%TMP)\n'
            '   ENDIF\n').replace('@NC@', str(NC)).replace('@T@', t)


def after(anchor, text, nth=0):
    global src
    assert src.count(anchor) >= nth + 1, (src.count(anchor), anchor)
    i = -1
    for _ in range(nth + 1):
        i = src.index(anchor, i + 1)
    i += len(anchor)
    src = src[:i] + '\n' + text + src[i:]


after('MAIN_LOOP: DO  ', "   OPEN(2001,FILE='dbg.chk',STATUS='REPLACE',ACTION='WRITE')")
after('   N_REQ = 0          ! Counter for MPI requests', chk('c0'))
after('   CALL EVAC_MAIN_LOOP', chk('c1'))
after('   ENDDO COMPUTE_FINITE_DIFFERENCES_1', chk('c2'))
after('   CHANGE_TIME_STEP = .FALSE.', chk('c3'))
after('   ENDDO UPDATE_TIME', chk('c4'))
after('   CALL EVAC_EXCHANGE', "   IF (ICYC<=@NC@) THEN\n      WRITE(2001,'(A)') 'c5 ---'\n      IF (ICYC==@NC@) CLOSE(2001)\n   ENDIF\n".replace('@NC@', str(NC)))

if len(sys.argv) > 2 and sys.argv[2] == 'fine':
    g = ("      WRITE(2001,'(A,5ES24.16)') 'g0 geom VOLF ACF AW D DH',SUM(MESHES(1)%VOLUME_FACTOR),SUM(MESHES(1)%ALPHA_CF_W),"
         "SUM(MESHES(1)%AW),SUM(MESHES(1)%D),SUM(MESHES(1)%DH)\n")
    after('   CALL INITIALIZE_MESH_DUMPS(NM)', "      IF (NM==1) OPEN(2001,FILE='dbg.chk',STATUS='REPLACE',ACTION='WRITE')\n" + g +
          "      IF (NM==1) THEN\n"
          "         WRITE(2001,'(A,I6)') 'g1 n_obst', SIZE(MESHES(1)%OBSTRUCTION)\n"
          "         DO NN=1,SIZE(MESHES(1)%OBSTRUCTION)\n"
          "            WRITE(2001,'(A,I3,L2,6F8.3,6I4)') 'g2 obst',NN,MESHES(1)%OBSTRUCTION(NN)%CUT_FACE,MESHES(1)%OBSTRUCTION(NN)%XB_INPUT,MESHES(1)%OBSTRUCTION(NN)%I1,MESHES(1)%OBSTRUCTION(NN)%I2,MESHES(1)%OBSTRUCTION(NN)%J1,MESHES(1)%OBSTRUCTION(NN)%J2,MESHES(1)%OBSTRUCTION(NN)%K1,MESHES(1)%OBSTRUCTION(NN)%K2\n"
          "         ENDDO\n"
          "      ENDIF\n", 0)
    q = ("      WRITE(2001,'(A,6ES24.16)') '@T@',SUM(MESHES(1)%D),SUM(MESHES(1)%DS),SUM(MESHES(1)%H),SUM(MESHES(1)%HS),"
         "SUM(MESHES(1)%FVX),SUM(MESHES(1)%FVY)\n")
    after('      ENDDO COMPUTE_DENSITY_LOOP\n', q.replace('@T@', 'c2a density'))
    after('      IF (FIRST_PASS .OR. SYNCHRONIZE) CALL MESH_EXCHANGE(1)', q.replace('@T@', 'c2b exchange1'))
    after('      ENDDO COMPUTE_DIVERGENCE_LOOP\n', q.replace('@T@', 'c2c flux2'))
    after('      ENDDO COMPUTE_WALL_BC_LOOP_A', q.replace('@T@', 'c2d wallbc'))
    after('      ENDDO FINISH_DIVERGENCE_LOOP\n', q.replace('@T@', 'c2e div2'))
    after('   CALL PRESSURE_ITERATION_SCHEME\n', q.replace('@T@', 'c2f press'))
    after('   CALL EVAC_PRESSURE_ITERATION_SCHEME\n', q.replace('@T@', 'c2g evacpress'))
    after('      ENDDO PREDICT_VELOCITY_LOOP', q.replace('@T@', 'c2h velpred'))
    after('   CALL EVAC_EXCHANGE', "   IF (ICYC==@NC@) CLOSE(2001)\n".replace('@NC@', str(NC)))
    os.makedirs(DBG, exist_ok=True)
    open(os.path.join(DBG, 'main_dbg.f90'), 'w', encoding='latin-1', newline='\n').write(src)
    print('fine-mode source written')
    sys.exit(0)

if len(sys.argv) > 2 and sys.argv[2] == 'init':
    def ichk(tag):
        return ('   WRITE(2001,\'(A,9ES24.16)\') \'@T@ U V W US VS WS KRES D H\',SUM(MESHES(1)%U),SUM(MESHES(1)%V),SUM(MESHES(1)%W),SUM(MESHES(1)%US),SUM(MESHES(1)%VS),SUM(MESHES(1)%WS),SUM(MESHES(1)%KRES),SUM(MESHES(1)%D),SUM(MESHES(1)%H)\n').replace('@T@', tag)
    after('   CALL INITIALIZE_MESH_DUMPS(NM)', "      IF (NM==1) OPEN(2001,FILE='dbg.chk',STATUS='REPLACE',ACTION='WRITE')\n      WRITE(2001,'(A,3ES24.16)') 'i0 dumps',SUM(MESHES(1)%U),SUM(MESHES(1)%V),SUM(MESHES(1)%W)")
    after('      CALL DUMP_MESH_OUTPUTS(T(NM),NM)', "      WRITE(2001,'(A,3ES24.16)') 'i1 dump0',SUM(MESHES(1)%U),SUM(MESHES(1)%V),SUM(MESHES(1)%W)")
    after('   CALL UPDATE_CONTROLS(T)', ichk('i2 after_evac'), 0)
    after('   CALL DUMP_GLOBAL_OUTPUTS(T(1))', ichk('i3 after_ctrl_dump'), 0)
    after('MAIN_LOOP: DO  ', "   WRITE(2001,'(A,3ES24.16)') 'i4 loop',SUM(MESHES(1)%U),SUM(MESHES(1)%V),SUM(MESHES(1)%W)")
    _o = "   OPEN(2001,FILE='dbg.chk',STATUS='REPLACE',ACTION='WRITE')"
    assert src.count(_o) == 1
    src = src.replace(_o + '\n', '')
    os.makedirs(DBG, exist_ok=True)
    open(os.path.join(DBG, 'main_dbg.f90'), 'w', encoding='latin-1', newline='\n').write(src)
    print('init-mode source written, checkpoints: i0..i4')
    sys.exit(0)

os.makedirs(DBG, exist_ok=True)
open(os.path.join(DBG, 'main_dbg.f90'), 'w', encoding='latin-1', newline='\n').write(src)
link = open(os.path.join(BUILD, 'LINK_MONOLITHIC_NO_IPO.bat'), encoding='ascii', errors='replace').read().replace('\r\n', '\n')
assert link.count(' main.obj') == 1
link = link.replace('-o fds5_impi_intel_win.exe', '-o _dbg' + bs + 'dbg.exe').replace(' main.obj', ' _dbg' + bs + 'main.obj')
link = link.replace('fds5_impi_intel_win.exe', '_dbg' + bs + 'dbg.exe')
mpi = 'D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mpi' + bs + 'latest'
bat = ['@echo off',
       'call "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1',
       'cd /d "%~dp0.."',
       'ifx /c /D_WIN32 /O2 /I"%s' % mpi + bs + 'include' + bs + 'mpi" /I"%s' % mpi + bs + 'include" '
       '/wrap-margin- /module:"%CD%' + bs + '_dbg" /object:"%CD%' + bs + '_dbg' + bs + 'main.obj" _dbg' + bs + 'main_dbg.f90 > _dbg' + bs + 'compile_dbg.log 2>&1',
       'if errorlevel 1 (echo FAILED compile & type _dbg' + bs + 'compile_dbg.log & exit /b 1)',
       link.replace('cd /d "%~dp0"', 'cd /d "%~dp0.."')]
open(os.path.join(DBG, 'build_dbg.bat'), 'w', encoding='ascii', newline='').write('\r\n'.join(bat) + '\r\n')
print(os.path.join(DBG, 'build_dbg.bat'))
