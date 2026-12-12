# -*- coding: utf-8 -*-
"""Повторные прогоны сценариев EVAC+ новым бинарником и сравнение с прежними результатами.

python rerun_compare.py bats   — создаёт каталоги <case>__new с копиями входов и bat-файлы
python rerun_compare.py check  — сравнивает выходные файлы (числовое содержимое) со старыми
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
bs = chr(92)
CASES = [('A_corridor', 'vpA_corridor.fds'), ('B_hall', 'vpB_hall.fds'), ('B0_hall_single_route', 'vpB0_hall_single_route.fds'),
         ('B2_hall_doors12', 'vpB2_hall_doors12.fds'), ('C_hall_wander', 'vpC_hall_wander.fds')]
SWEEP = sorted(os.listdir(os.path.join(EP, 'sweep')))
for s in SWEEP:
    p = os.path.join(EP, 'sweep', s)
    if os.path.isdir(p) and not s.endswith('__new') and os.path.exists(os.path.join(p, 'vpsw.fds')):
        CASES.append((os.path.join('sweep', s), 'vpsw.fds'))

NUM = ('_evac.csv', '_evac_prot.csv', '_evac_dist.csv')


def norm(path):
    out = []
    for line in open(path, encoding='utf-8', errors='replace').read().replace('\r\n', '\n').split('\n'):
        if 'wall time' in line or 'Phase time' in line or line.strip().startswith('0.00') and len(line) > 60:
            continue
        out.append(line.rstrip())
    return '\n'.join(out)


if __name__ == '__main__':
    mode = sys.argv[1]
    if mode == 'bats':
        for case, fds in CASES:
            src = os.path.join(EP, case)
            dst = os.path.join(EP, case + '__new')
            os.makedirs(dst, exist_ok=True)
            with open(os.path.join(src, fds), 'rb') as f:
                data = f.read()
            with open(os.path.join(dst, fds), 'wb') as f:
                f.write(data)
            rel = os.path.relpath(os.path.join(EP, 'fdse_new.exe'), dst)
            txt = ('@echo off\ncall "D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'setvars.bat" intel64 >nul 2>&1\n'
                   'set I_MPI_ROOT=D:' + bs + 'Intel' + bs + 'oneAPI' + bs + 'mpi' + bs + 'latest\n'
                   'cd /d "' + dst + '"\n"' + rel + '" ' + fds + ' > run.log 2>&1\n')
            with open(os.path.join(dst, 'run.bat'), 'w', newline='') as f:
                f.write(txt.replace('\n', '\r\n'))
        print('bats:', len(CASES))
    elif mode == 'check':
        bad = 0
        for case, fds in CASES:
            chid = {'vpA_corridor.fds': 'vpA', 'vpB_hall.fds': 'vpB', 'vpB0_hall_single_route.fds': 'vpB0',
                    'vpB2_hall_doors12.fds': 'vpB2', 'vpC_hall_wander.fds': 'vpC'}.get(fds, 'vpsw')
            a_dir, b_dir = os.path.join(EP, case), os.path.join(EP, case + '__new')
            res = []
            for suf in NUM:
                fa, fb = os.path.join(a_dir, chid + suf), os.path.join(b_dir, chid + suf)
                if not os.path.exists(fa) and not os.path.exists(fb):
                    continue
                if not (os.path.exists(fa) and os.path.exists(fb)):
                    res.append(suf + ':MISSING'); bad += 1; continue
                na, nb = norm(fa), norm(fb)
                res.append(suf + (':same' if na == nb else ':DIFF(%d/%d lines)' % (len(na.split('\n')), len(nb.split('\n')))))
                bad += (na != nb)
            oa, ob = os.path.join(a_dir, chid + '_evac.out'), os.path.join(b_dir, chid + '_evac.out')
            if os.path.exists(oa) and os.path.exists(ob):
                def _num(path):
                    out, skip = [], 0
                    for l in norm(path).split('\n'):
                        if skip:
                            skip -= 1
                            continue
                        if 'wall time' in l or 'Initialization time' in l:
                            continue
                        if 'Phase time' in l:
                            skip = 1
                            continue
                        _toks = l.split()
                        if len(_toks) >= 6:
                            try:
                                [float(x) for x in _toks]
                                continue
                            except ValueError:
                                pass
                        out.append(l)
                    return out
                la, lb = _num(oa), _num(ob)
                res.append('_evac.out:' + ('same' if la == lb else 'DIFF'))
                bad += (la != lb)
            ok = 'STOP: FDS completed successfully' in open(os.path.join(b_dir, 'run.log'), errors='replace').read()
            print('%-34s %s %s' % (case, 'OK ' if ok else 'FAIL', ' '.join(res)))
        print('TOTAL cases %d, mismatches %d' % (len(CASES), bad))
