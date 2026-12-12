# -*- coding: utf-8 -*-
"""Полноразмерная регрессия на текущей сборке evacplus/fdse_new.exe (используется готовыми run.bat).
Для каждого каталога удаляются все файлы, кроме входных (*.fds, *.csv исходные, run.bat), затем выполняется run.bat.
Результаты сравнения пишутся в reg_full_result.txt."""
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
DIRS = sys.argv[1:] or ['reg_fire_new', 'F_fire_single', 'F_fire_single_rep', 'reg_room_fire_new']
OUT = os.path.join(HERE, 'reg_full_result.txt')


def clean(d):
    keep_ext = ('.fds', '.bat')
    removed = 0
    for f in os.listdir(d):
        p = os.path.join(d, f)
        if os.path.isfile(p) and not f.endswith(keep_ext) and f != '54483d3d_control.csv':
            os.remove(p)
            removed += 1
    return removed


def same(a, b, skip_last=False):
    if not (os.path.exists(a) and os.path.exists(b)):
        return 'missing'
    ra = [l.replace('\r', '').strip() for l in open(a, encoding='utf-8', errors='replace') if l.strip()]
    rb = [l.replace('\r', '').strip() for l in open(b, encoding='utf-8', errors='replace') if l.strip()]
    if skip_last:
        ra = [','.join(x.split(',')[:-1]) for x in ra]
        rb = [','.join(x.split(',')[:-1]) for x in rb]
    return 'IDENTICAL (%d rows)' % len(ra) if ra == rb else 'DIFFERENT (%d/%d rows)' % (len(ra), len(rb))


lines = []
for name in DIRS:
    d = os.path.join(EP, name)
    n = clean(d)
    t0 = time.time()
    subprocess.run(['cmd', '/c', os.path.join(d, 'run.bat')], cwd=d, capture_output=True)
    logp = os.path.join(d, 'run.log')
    last = open(logp, encoding='utf-8', errors='replace').read().splitlines()[-1][:60] if os.path.exists(logp) else 'NO LOG'
    lines.append('%-20s removed %3d, %4.0f s: %s' % (name, n, time.time() - t0, last))

E = os.path.join
P = lambda sub, f: E(EP, sub, f)
lines.append('')
lines.append('pure fire new vs a6b6 (numeric columns):')
for f in ('54483d3d_devc.csv', '54483d3d_hrr.csv', '54483d3d_devc_ctrl_log.csv', '54483d3d_steps.csv'):
    lines.append('  %-28s %s' % (f, same(P('reg_fire_old', f), P('reg_fire_new', f), skip_last=(f.endswith('steps.csv')))))
lines.append('joint run 1 vs pure fire (whole files):')
for f in ('54483d3d_devc.csv', '54483d3d_hrr.csv', '54483d3d_steps.csv', '54483d3d_devc_ctrl_log.csv'):
    lines.append('  %-28s %s' % (f, same(P('reg_fire_new', f), P('F_fire_single', f))))
lines.append('joint run 2 vs joint run 1 (whole files):')
for f in ('54483d3d_devc.csv', '54483d3d_hrr.csv', '54483d3d_steps.csv', '54483d3d_evac.csv', '54483d3d_evac.out', '54483d3d_evac_prot.csv'):
    lines.append('  %-28s %s' % (f, same(P('F_fire_single', f), P('F_fire_single_rep', f))))
lines.append('joint evac vs drill scenario B:')
lines.append('  %-28s %s' % ('evac.csv (time..end columns)', same(E(EP, 'B_hall', 'vpB_evac.csv'), P('F_fire_single', '54483d3d_evac.csv'))))
lines.append('room_fire new vs a6b6:')
for f in ('room_fire_devc.csv', 'room_fire_hrr.csv', 'room_fire_steps.csv'):
    lines.append('  %-28s %s' % (f, same(P('reg_room_fire_old', f), P('reg_room_fire_new', f), skip_last=(f.endswith('steps.csv')))))
txt = '\n'.join(lines)
open(OUT, 'w', encoding='utf-8', newline='\n').write(txt + '\n')
print(txt)
