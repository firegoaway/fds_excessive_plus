# -*- coding: utf-8 -*-
# R32: run the rescue/escalator scenarios with evacplus/fdse_new.exe and print key evidence
import os, subprocess, re, sys
V = r"E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\evac_plus_validation"
CASES = ['S11_rescue_single_floor','S12_rescue_multi_floor','S13a_rescue_no_staff','S13b_rescue_odd_staff','S13c_rescue_trip_limit',
         'S14a_escalator_standing','S14b_escalator_walking','S14c_escalator_queue','S15_rescue_ramp']
only = sys.argv[1:] or CASES
for c in CASES:
    if c not in only: continue
    d = os.path.join(V, c); chid = os.path.basename(c).split('_')[0]
    for f in os.listdir(d):
        if f.endswith(('.out','.csv','.prt5','.smv','.log')) and not f.endswith('.fds'): os.remove(os.path.join(d, f))
    subprocess.run(['cmd', '/c', os.path.join(d, 'run.bat')], cwd=d, capture_output=True)
    log = open(os.path.join(d, 'run.log'), 'rb').read().decode('utf-8', 'replace')
    print(f'===== {c}')
    m = re.findall(r'(ERROR[^\n]*|WARNING[^\n]*|forrtl[^\n]*)', log)
    for x in m[:4]: print('  ', x.strip()[:160])
    last = [l for l in log.strip().splitlines()[-1:]]
    print('  last:', (last[0] if last else 'NO LOG')[:120])
    for f in ('_evac_rescue.csv', '_evac_staff.csv'):
        p = os.path.join(d, chid + f)
        if os.path.exists(p):
            lines = open(p, encoding='utf-8', errors='replace').read().splitlines()
            hdr = lines[0].split(',')
            for row in lines[1:]:
                vals = row.split(',')
                print(f'  {f}:', ' | '.join(f'{h}={v.strip()}' for h, v in zip(hdr, vals) if not h.startswith(('Distance', 'GoDistance', 'CarryDistance')) or abs(float(v)) > 1e-9))
    p = os.path.join(d, chid + '_evac.out')
    if os.path.exists(p):
        t = open(p, encoding='utf-8', errors='replace').read()
        for key in ('t_rsp', 'Last exit time', 'Pair ', 'floor ', 'Immobile people'):
            for l in t.splitlines():
                if key in l: print('  out:', l.strip()[:150])
    p = os.path.join(d, chid + '_evac.csv')
    if os.path.exists(p):
        rows = open(p).read().splitlines(); print('  evac.csv header:', rows[0][:80]); print('  evac.csv last:', rows[-1][:80])
