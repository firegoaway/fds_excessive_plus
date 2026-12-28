# -*- coding: utf-8 -*-
# R32b regression chain: 18 EVAC+ cases (bats/check), 2 fire cases, md5 vs the R31d baseline
import os, sys, json, subprocess, hashlib, shutil
V = r"E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/R29/evac_plus_validation"
EXE = r"E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/fdse.exe"
BASE = os.path.join(os.environ['LOCALAPPDATA'], 'hermes', 'cache', 'scratch', 'r32_baseline_md5.json')
os.chdir(V)
shutil.copyfile(EXE, os.path.join(V, 'evacplus', 'fdse_new.exe'))
log = open('reg_r32b_final.log', 'w', encoding='utf-8')
def run(args):
    r = subprocess.run([sys.executable] + args, capture_output=True, text=True, timeout=3000)
    log.write('$ python ' + ' '.join(args) + '\n' + r.stdout + r.stderr + '\nEXIT=%d\n' % r.returncode); log.flush()
    return r.returncode
rc1 = run(['rerun_compare.py', 'bats']); rc2 = run(['rerun_compare.py', 'check'])
rc3 = run(['reg_full.py', 'reg_fire_new', 'reg_room_fire_new'])
# md5 vs baseline
base = json.load(open(BASE)); same = diff = missing = 0; diffl = []
for rel, h in sorted(base.items()):
    p = os.path.join(V, rel)
    if not os.path.exists(p): missing += 1; diffl.append(rel + ' MISSING'); continue
    hh = hashlib.md5(open(p, 'rb').read()).hexdigest()
    if hh == h: same += 1
    else: diff += 1; diffl.append(rel)
log.write('MD5 vs R31d baseline: identical %d, different %d, missing %d\n' % (same, diff, missing))
log.write('\n'.join(diffl) + '\n')
log.write('BATS=%d CHECK=%d FIRE=%d\n' % (rc1, rc2, rc3)); log.close()
print(open('reg_r32b_final.log', encoding='utf-8').read()[-1500:])
