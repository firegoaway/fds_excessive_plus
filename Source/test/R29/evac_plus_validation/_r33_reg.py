# -*- coding: utf-8 -*-
# R33 regression chain: snapshot md5 of the existing __new outputs (R32b exe), then run the new exe
# over the 18 EVAC+ cases + 2 fire cases and compare md5 (bit identity), plus rerun_compare/reg_full.
import os, sys, json, subprocess, hashlib, shutil, glob
V = r"E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/R29/evac_plus_validation"
EXE = sys.argv[1]
SNAP = os.path.join(os.environ['LOCALAPPDATA'], 'hermes', 'cache', 'scratch', 'r33_pre_snapshot.json')
os.chdir(V)
KEEP = ('_evac.csv', '_evac_prot.csv', '_evac_dist.csv', '_evac_rescue.csv', '_evac_staff.csv', '.prt5', '_devc.csv', '_hrr.csv', '_devc_ctrl_log.csv', '_evac.out')
SKIP = ('run.log',)
def snapshot():
    d = {}
    for p in glob.glob('evacplus/*__new/**/*', recursive=True) + glob.glob('evacplus/reg_fire_new/*') + glob.glob('evacplus/reg_room_fire_new/*'):
        if not os.path.isfile(p): continue
        b = os.path.basename(p)
        if any(s in b for s in SKIP): continue
        if b.endswith(('.fds', '.bat', '.exe', '.end', '.sf', '.bf', '.q', '.smv', '.restart', '_steps.csv')): continue
        if b.endswith(('.out',)) and not b.endswith('_evac.out'): continue
        d[p.replace('\\', '/')] = hashlib.md5(open(p, 'rb').read()).hexdigest()
    return d
if os.path.exists(SNAP):
    base = json.load(open(SNAP)); print('snapshot loaded', len(base))
else:
    base = snapshot(); json.dump(base, open(SNAP, 'w')); print('snapshot created', len(base))
shutil.copyfile(EXE, os.path.join(V, 'evacplus', 'fdse_new.exe'))
log = open('reg_r33_final.log', 'w', encoding='utf-8')
def run(args):
    r = subprocess.run([sys.executable] + args, capture_output=True, text=True, timeout=3000)
    log.write('$ python ' + ' '.join(args) + '\n' + r.stdout + r.stderr + '\nEXIT=%d\n' % r.returncode); log.flush()
    return r.returncode
rc1 = run(['rerun_compare.py', 'bats']); rc2 = run(['rerun_compare.py', 'check'])
rc3 = run(['reg_full.py', 'reg_fire_new', 'reg_room_fire_new'])
now = snapshot()
same = diff = missing = 0; diffl = []
for rel, h in sorted(base.items()):
    hh = now.get(rel)
    if hh is None: missing += 1; diffl.append(rel + ' MISSING'); continue
    if hh == h: same += 1
    else: diff += 1; diffl.append(rel)
new_only = [r for r in now if r not in base]
log.write('MD5 vs pre-run snapshot (R32b exe): identical %d, different %d, missing %d, new %d\n' % (same, diff, missing, len(new_only)))
log.write('\n'.join(diffl + ['NEW: ' + r for r in new_only]) + '\n')
log.write('BATS=%d CHECK=%d FIRE=%d\n' % (rc1, rc2, rc3)); log.close()
print(open('reg_r33_final.log', encoding='utf-8').read()[-2500:])