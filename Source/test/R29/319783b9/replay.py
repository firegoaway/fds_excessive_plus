# Faithful replay of the Fenix+ live EXTERNAL control CSV for case 319783b9.
# Usage: python3 replay.py <workdir> <exe> [--stage2-only]
# Ctrl schedule (from the complainant's .out CONTROL Activation Times):
#   CTRL_11 -> 1 at t=15.285 (stage 1) ; CTRL_7 -> 1 at t=49.135 ; CTRL_9 -> 1 at t=56.139 (stage 2)
import os, subprocess, sys, time, re

work = sys.argv[1]
exe = sys.argv[2]
stage2_only = '--stage2-only' in sys.argv
chid = '319783b9'
csv = os.path.join(work, chid + '_control.csv')
steps = os.path.join(work, chid + '_steps.csv')
state = {'CTRL_3': -1, 'CTRL_5': -1, 'CTRL_7': -1, 'CTRL_9': -1, 'CTRL_11': -1}
schedule = {'CTRL_11': 15.285, 'CTRL_7': 49.135, 'CTRL_9': 56.139}

def write_csv():
    tmp = csv + '.tmp'
    with open(tmp, 'w', newline='') as f:
        for k in ['CTRL_3', 'CTRL_5', 'CTRL_7', 'CTRL_9', 'CTRL_11']:
            f.write('CTRL, "%s", %d\n' % (k, state[k]))
    os.replace(tmp, csv)

def sim_time():
    try:
        with open(steps, 'rb') as f:
            f.seek(0, 2)
            size = f.tell()
            f.seek(max(0, size - 4000))
            tail = f.read().decode('ascii', 'replace').strip().splitlines()
        for line in reversed(tail):
            parts = line.split(',')
            if len(parts) >= 4 and parts[0].strip().isdigit():
                try:
                    return float(parts[3])  # Simulation Time (col 4; col 5 is CPU Time)
                except ValueError:
                    pass
    except Exception:
        pass
    return None

def run(fds_file, tag):
    write_csv()
    log = open(os.path.join(work, tag + '_console.log'), 'w')
    p = subprocess.Popen([exe, fds_file], cwd=work, stdout=log, stderr=subprocess.STDOUT)
    t0 = time.time()
    while p.poll() is None:
        t = sim_time()
        if t is not None:
            for k, ts in schedule.items():
                if t >= ts and state[k] < 0:
                    state[k] = 1
                    write_csv()
                    print('[%s] t=%.3f -> %s = 1' % (tag, t, k), flush=True)
        time.sleep(0.03)
    log.close()
    out = os.path.join(work, chid + '.out')
    stops = []
    if os.path.exists(out):
        with open(out, 'r', errors='replace') as f:
            stops = [l.strip() for l in f if l.startswith('STOP') or 'forrtl' in l]
    print('[%s] exit=%s wall=%.0fs stops=%s' % (tag, p.returncode, time.time() - t0, stops[-3:]), flush=True)
    return p.returncode

if not stage2_only:
    rc = run(chid + '_detectors.fds', 'stage1')
    if rc != 0:
        sys.exit('stage1 failed rc=%s' % rc)
# keep CTRL_11=1 from stage 1
run(chid + '_finish.fds', 'stage2')
