# Faithful replay of the Fenix+ live EXTERNAL control CSV for case 319783b9.
# Usage: python replay.py <workdir> <exe> [--times 15.285,49.135,56.139] [--poll 0.003] [--mpi N]
import os, subprocess, sys, time

work = sys.argv[1]
exe = sys.argv[2]
args = sys.argv[3:]
chid = '319783b9'
csv = os.path.join(work, chid + '_control.csv')
steps = os.path.join(work, chid + '_steps.csv')

times = [15.285, 49.135, 56.139]
lead = 0.17  # write CSV one step BEFORE the target step
poll = 0.003
mpi_n = 0
if '--times' in args:
    times = [float(x) for x in args[args.index('--times') + 1].split(',')]
if '--poll' in args:
    poll = float(args[args.index('--poll') + 1])
if '--mpi' in args:
    mpi_n = int(args[args.index('--mpi') + 1])

keys = ['CTRL_11', 'CTRL_7', 'CTRL_9']  # flip order matches times order
state = {'CTRL_3': -1, 'CTRL_5': -1, 'CTRL_7': -1, 'CTRL_9': -1, 'CTRL_11': -1}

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
                    return float(parts[3])
                except ValueError:
                    pass
    except Exception:
        pass
    return None

def run(fds_file, tag, stage_idx):
    write_csv()
    log = open(os.path.join(work, tag + '_console.log'), 'w')
    if mpi_n > 0:
        mpiexec = r'D:\Intel\oneAPI\mpi\latest\bin\mpiexec.exe'
        cmd = [mpiexec, '-n', str(mpi_n), exe, fds_file]
    else:
        cmd = [exe, fds_file]
    p = subprocess.Popen(cmd, cwd=work, stdout=log, stderr=subprocess.STDOUT)
    flipped = set()
    t0 = time.time()
    while p.poll() is None:
        t = sim_time()
        if t is not None:
            for k, ts in zip(keys, times):
                if stage_idx == 1 and k != 'CTRL_11':
                    continue
                if stage_idx == 2 and k == 'CTRL_11':
                    continue
                thr = ts - (lead if stage_idx == 1 else 0.092)
                if t >= thr and k not in flipped:
                    flipped.add(k)
                    state[k] = 1
                    write_csv()
                    print('[%s] t=%.3f -> %s = 1' % (tag, t, k), flush=True)
        time.sleep(poll)
    log.close()
    out = os.path.join(work, chid + '.out')
    stops = []
    if os.path.exists(out):
        with open(out, 'r', errors='replace') as f:
            stops = [l.strip() for l in f if l.startswith('STOP') or 'forrtl' in l]
    print('[%s] exit=%s wall=%.0fs stops=%s' % (tag, p.returncode, time.time() - t0, stops[-3:]), flush=True)
    return p.returncode

rc = run(chid + '_detectors.fds', 'stage1', 1)
if rc != 0:
    sys.exit('stage1 failed rc=%s' % rc)
run(chid + '_finish.fds', 'stage2', 2)
