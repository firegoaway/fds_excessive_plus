# -*- coding: utf-8 -*-
"""Бисекция причины отличия совместного расчёта (пожар + EVAC+) от чисто пожарного на сценарии 54483d3d.

Для каждой группы namelist строится вариант входа без этой группы (или с изменённым параметром),
T_END = T_BIS секунд. Каждый вариант считается дважды: только пожар и пожар + EVAC+. Выводятся
результаты сравнения файлов hrr и steps. Входные файлы тестов R29 не изменяются.
"""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
EXE = os.path.join(EP, 'fdse.exe')
SRC = os.path.join(HERE, '..', '54483d3d_detectors', '54483d3d_detectors.fds')
CTRL = os.path.join(HERE, '..', '54483d3d_detectors', 'run_fdse_csvneg', '54483d3d_control.csv')
WORK = os.path.join(EP, 'f_bisect')
T_BIS = float(sys.argv[1]) if len(sys.argv) > 1 else 3.0

text = open(SRC, encoding='ascii', errors='replace').read()
lines = text.replace('\r\n', '\n').split('\n')
joint_src = open(os.path.join(EP, 'F_fire_single', '54483d3d_detectors_evplus.fds'), encoding='ascii', errors='replace').read()
jl = joint_src.replace('\r\n', '\n').split('\n')
i0 = next(i for i, l in enumerate(jl) if 'EVACUATION=.TRUE.' in l and l.startswith('&MESH'))
i1 = next(i for i, l in enumerate(jl) if l.startswith('&TAIL'))
JOINT = '\n'.join(jl[i0:i1]) + '\n'

# разбор записей: комментарий-строки и записи namelist
records = []
buf = None
for l in lines:
    s = l.strip()
    if buf is None:
        if s.startswith('!') or s == '':
            records.append(('text', l))
        elif s.startswith('&'):
            buf = l
            if re.search(r'/\s*$', l):
                records.append(('rec', buf))
                buf = None
    else:
        buf += '\n' + l
        if re.search(r'/\s*$', l):
            records.append(('rec', buf))
            buf = None


def group(rec):
    m = re.match(r'&([A-Z]+)', rec.strip())
    return m.group(1) if m else '?'


def find(group_name):
    return [r for k, r in records if k == 'rec' and group(r) == group_name]


groups = sorted(set(group(r) for k, r in records if k == 'rec'))
print('groups in fire input:', ', '.join('%s=%d' % (g, len(find(g))) for g in groups))
time_rec = find('TIME')[0]
new_time = re.sub(r'T_END=*[0-9.]+', 'T_END=%.2f' % T_BIS, time_rec)
new_time = re.sub(r'DT_EXTERNAL=*[0-9.]+', '', new_time)
dump_rec = find('DUMP')[0]
new_dump = '&DUMP DIAGNOSTICS_INTERVAL=1, DT_HRR=0.05, DT_DEVC=0.1 /'
misc = find('MISC')[0]
new_misc = re.sub(r"EXTERNAL_FILENAME='[^']*'", "EXTERNAL_FILENAME='null'", misc)

VARIANTS = [('base', lambda k, r: None)]
for g in groups:
    if g in ('HEAD', 'MESH', 'TIME', 'TAIL', 'MISC', 'DUMP'):
        continue
    VARIANTS.append(('no_' + g, (lambda g: (lambda k, r: 'skip' if k == 'rec' and group(r) == g else None))(g)))
VARIANTS = [('base', lambda k, r: None),
           ('no_chem', lambda k, r: 'skip' if k == 'rec' and group(r) in ('SPEC', 'REAC', 'RADI') else None),
           ('no_spec_only', lambda k, r: 'skip' if k == 'rec' and group(r) == 'SPEC' else None),
           ('no_reac_only', lambda k, r: 'skip' if k == 'rec' and group(r) == 'REAC' else None),
           ('plain_misc', lambda k, r: 'skip' if k == 'rec' and r is misc else None),
           ('coarse_mesh', lambda k, r: None),
]
_unused = []
for g in []:
    pass
VARIANTS.append(('no_external', lambda k, r: 'skip' if k == 'rec' and r is misc else None))


def build(skip, with_joint):
    out = []
    for k, r in records:
        act = skip(k, r) if skip else None
        if act == 'skip':
            continue
        if k == 'rec' and r is time_rec:
            out.append(new_time)
            continue
        if k == 'rec' and r is dump_rec:
            out.append(new_dump)
            continue
        if k == 'rec' and r is misc:
            out.append(new_misc if skip.__name__ == '<lambda>' and False else (new_misc if 'no_external' == CUR[0] else r))
            continue
        out.append(r)
    body = '\n'.join(out)
    body = body.replace('&TAIL', JOINT + '&TAIL') if with_joint else body
    return body + '\n'


CUR = ['']


def run(name, sub, body):
    d = os.path.join(WORK, name, sub)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    open(os.path.join(d, 'fb.fds'), 'w', newline='\n').write(body)
    shutil.copy(CTRL, d)
    subprocess.run('cmd /c ""%s" fb.fds > run.log 2>&1"' % EXE, cwd=d, capture_output=True)
    res = {}
    for f in ('hrr', 'devc'):
        g = [x for x in os.listdir(d) if x.endswith('_%s.csv' % f) and 'ctrl' not in x]
        p = os.path.join(d, g[0]) if g else os.path.join(d, 'none')
        res[f] = [l.strip() for l in open(p, encoding='utf-8', errors='replace').read().replace('\r', '').split('\n')[2:] if l.strip()] if os.path.exists(p) else None
    log = open(os.path.join(d, 'run.log'), encoding='utf-8', errors='replace').read().splitlines()
    res['ok'] = any('completed successfully' in l for l in log[-3:])
    return res


shutil.rmtree(WORK, ignore_errors=True)
print('T_END = %.2f s' % T_BIS)
for name, skip in VARIANTS:
    CUR[0] = name
    a = run(name, 'pure', build(skip, False))
    b = run(name, 'joint', build(skip, True))
    if not (a['ok'] and b['ok']):
        print('%-14s run failed (pure ok=%s, joint ok=%s)' % (name, a['ok'], b['ok']))
        continue
    same_h = a['hrr'] == b['hrr']
    same_s = 'n/a'
    if a.get('steps') is not None and b.get('steps') is not None:
        sa = [x.split(',') for x in a['steps']]
        sb = [x.split(',') for x in b['steps']]
        same_s = len(sa) == len(sb) and all(x[2:4] == y[2:4] for x, y in zip(sa, sb))
    same_d = a['devc'] == b['devc']; print('%-14s hrr identical: %-5s  devc identical: %-5s  rows %d/%d, devc rows %d/%d' % (name, same_h, same_d, len(a['hrr'] or []), len(b['hrr'] or []), len(a['devc'] or []), len(b['devc'] or [])))
