# -*- coding: utf-8 -*-
"""Встречная бисекция: оголение сценария 54483d3d и добавление его особенностей в малый полигон.
Каждый вариант: чисто пожарный расчёт против пожар + EVAC+, сравнение файла тепловыделения."""
import os
import re
import shutil
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
EXE = os.path.join(EP, 'fdse.exe')
SRC = os.path.join(HERE, '..', '54483d3d_detectors', '54483d3d_detectors.fds')
CTRL = os.path.join(HERE, '..', '54483d3d_detectors', 'run_fdse_csvneg', '54483d3d_control.csv')
WORK = os.path.join(EP, 'f_bisect3')

fire = open(SRC, encoding='ascii', errors='replace').read().replace('\r\n', '\n')
fire = fire.replace('T_END=360', 'T_END=3.0').replace('&DUMP DT_RESTART=360 DIAGNOSTICS_INTERVAL=1/', '&DUMP DIAGNOSTICS_INTERVAL=1, DT_HRR=0.05 /')
joint = open(os.path.join(EP, 'F_fire_single', '54483d3d_detectors_evplus.fds'), encoding='ascii', errors='replace').read().replace('\r\n', '\n')
JB = joint[joint.index('&MESH IJK=40,46,1'):joint.index('&TAIL')]


def records(text):
    out, buf = [], None
    for l in text.split('\n'):
        s = l.strip()
        if buf is None:
            if s.startswith('&'):
                buf = l
                if re.search(r'/\s*$', l):
                    out.append(buf)
                    buf = None
            else:
                out.append(l)
        else:
            buf += '\n' + l
            if re.search(r'/\s*$', l):
                out.append(buf)
                buf = None
    return out


def grp(r):
    m = re.match(r'&([A-Z]+)', r.strip())
    return m.group(1) if m else ''


R = records(fire)
F_CASES = {}
keep = {'HEAD', 'MESH', 'TIME', 'DUMP', 'MISC', 'OBST', 'SURF', 'VENT', 'RAMP', 'CTRL', 'REAC', 'TAIL'}
F_CASES['f_core'] = [r for r in R if grp(r) in keep or grp(r) == '']
F_CASES['f_core_no_misc_extra'] = [("&MISC EXTERNAL_FILENAME='null' /" if r.strip().startswith('&MISC') else r) for r in F_CASES['f_core']]
F_CASES['f_core_no_ramp'] = [r for r in F_CASES['f_core'] if grp(r) not in ('RAMP', 'CTRL')]

ND = """&HEAD CHID='x' /
&MESH ID='FIRE', IJK=50,30,10, XB=0.0,10.0,0.0,6.0,0.0,2.4 /
&SURF ID='BURNER', HRRPUA=250.0 /
&VENT XB=4.0,6.0,2.0,4.0,0.0,0.0, SURF_ID='BURNER' /
&VENT XB=10.0,10.0,0.0,6.0,0.0,2.4, SURF_ID='OPEN' /
&TIME T_END=3.0 /
&DUMP DT_HRR=0.1 /
"""
ND_CASES = {'nd': ND}
ND_CASES['nd_tmpa38'] = ND.replace('&TIME', "&MISC TMPA=38 /\n&TIME")
ND_CASES['nd_mpi_proc'] = ND.replace("0.0,2.4 /\n&SURF", "0.0,2.4, MPI_PROCESS=0 /\n&SURF")
ND_CASES['nd_obst'] = ND.replace('&TIME', "&OBST XB=1.0,3.0,1.0,2.0,0.0,1.2 /\n&OBST XB=7.0,9.0,4.0,5.0,0.0,0.8 /\n&TIME")
ND_CASES['nd_ramp'] = ND.replace('&TIME', "&RAMP ID='R1', T=0, F=0 /\n&RAMP ID='R1', T=2, F=1 /\n&SURF ID='BURNER', HRRPUA=250.0, RAMP_Q='R1' /\n&TIME")
ND_CASES['nd_reac'] = ND.replace('&TIME', "&REAC FUEL='PROPANE', SOOT_YIELD=0.01 /\n&TIME")
ND_CASES['nd_devc'] = ND.replace('&TIME', "&DEVC ID='D1', XYZ=5.0,3.0,1.0, QUANTITY='TEMPERATURE' /\n&DEVC ID='D2', XYZ=5.0,3.0,2.0, QUANTITY='TEMPERATURE', SETPOINT=60, INITIAL_STATE=.FALSE. /\n&TIME")
ND_CASES['nd_ctrl'] = ND.replace('&TIME', "&CTRL ID='C1', FUNCTION_TYPE='ANY', INPUT_ID='D2' /\n&TIME").replace('&TIME', "&DEVC ID='D2', XYZ=5.0,3.0,2.0, QUANTITY='TEMPERATURE', SETPOINT=60, INITIAL_STATE=.FALSE. /\n&TIME", 1)
ND_CASES['nd_zone'] = ND.replace('&TIME', "&ZONE XB=0.0,10.0,0.0,6.0,0.0,2.4 /\n&TIME")
ND_CASES['nd_slcf'] = ND.replace('&TIME', "&SLCF PBY=3.0, QUANTITY='TEMPERATURE' /\n&TIME")
EV = "&MESH ID='EVAC', IJK=50,30,1, XB=0.0,10.0,0.0,6.0,0.0,2.4, EVACUATION=.TRUE., EVAC_HUMANS=.TRUE. /\n"
NET = "&MISC EVAC_PLUS=.TRUE. /\n&EVPL DT=0.1, SEED=42, NLOCAL=8 /\n&EVSG ID='S1', XB=9.0,1.0,3.0,3.0,0.0, WIDTH=2.0, KIND='HORIZONTAL', NEXT='EX1' /\n&EVEX ID='EX1', XB=0.0,0.0,3.0,3.0,0.0, WIDTH=2.0 /\n"
shutil.rmtree(WORK, ignore_errors=True)


def run(name, sub, body):
    d = os.path.join(WORK, name, sub)
    os.makedirs(d)
    open(os.path.join(d, 'x.fds'), 'w', newline='\n').write(body)
    shutil.copy(CTRL, d)
    subprocess.run('cmd /c ""%s" x.fds > run.log 2>&1"' % EXE, cwd=d, capture_output=True)
    g = [x for x in os.listdir(d) if x.endswith('_hrr.csv')]
    rows = [l.strip() for l in open(os.path.join(d, g[0]), encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:] if l.strip()] if g else None
    log = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read().splitlines()
    return rows, any('completed successfully' in l for l in log[-3:])


for name, recs in F_CASES.items():
    pure = '\n'.join(r for r in recs if not r.strip().startswith('&TAIL')) + '\n&TAIL /\n'
    jt = '\n'.join(r for r in recs if not r.strip().startswith('&TAIL')) + '\n' + JB + '&TAIL /\n'
    a, oka = run(name, 'pure', pure)
    b, okb = run(name, 'joint', jt)
    print('%-22s pure ok=%s joint ok=%s  hrr identical: %-5s rows %s/%s' % (name, oka, okb, a == b, len(a or []), len(b or [])))
for name, body in ND_CASES.items():
    a, oka = run(name, 'pure', body + "&TAIL /\n")
    b, okb = run(name, 'joint', body + EV + NET + "&TAIL /\n")
    print('%-22s pure ok=%s joint ok=%s  hrr identical: %-5s rows %s/%s' % (name, oka, okb, a == b, len(a or []), len(b or [])))
