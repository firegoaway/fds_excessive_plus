# Summarize the three faithful replays (pre-fix FDSE / fixed FDSE / FDS6) of case 319783b9.
import re, os, sys

base = sys.argv[1]
runs = [('FDSE pre-fix (fdse_orig.exe)', 'fdse_orig_live'),
        ('FDSE fixed (test/R29/fdse.exe)', 'fdse_live'),
        ('FDS 6.11.1 (fds6.exe)', 'fds6_live')]
chid = '319783b9'

def stage2_text(out):
    with open(out, 'r', errors='replace') as f:
        t = f.read()
    i = t.find('STOP: FDS was stopped by KILL')
    return t[:i], t[i:]

def steps(txt):
    # returns list of (dt, t, cfl, cfl_loc, div, div_loc)
    res = []
    for blk in re.split(r'\n\s+Time Step\s+\d+', txt)[1:]:
        m1 = re.search(r'(?:Time step|Step Size):\s*([0-9.E+-]+) s, Total [Tt]ime:\s*([0-9.]+) s', blk)
        m2 = re.search(r'Max CFL number:\s*([0-9.E+-]+) at \(\s*(\d+),\s*(\d+),\s*(\d+)\)', blk)
        m3 = re.search(r'Max divergence:\s*([0-9.E+-]+) at \(\s*(\d+),\s*(\d+),\s*(\d+)\)', blk)
        if m1 and m3:
            res.append((float(m1.group(1)), float(m1.group(2)), m2.group(1) if m2 else '?',
                        '(%s,%s,%s)' % (m2.group(2), m2.group(3), m2.group(4)) if m2 else '?',
                        m3.group(1), '(%s,%s,%s)' % (m3.group(2), m3.group(3), m3.group(4))))
    return res

def hrr_rows(path):
    rows = []
    with open(path, 'r', errors='replace') as f:
        for line in f:
            p = line.strip().split(',')
            try:
                t = float(p[0]); hrr = float(p[1]); zone = float(p[14])
                rows.append((t, hrr, zone))
            except Exception:
                pass
    return rows

for name, d in runs:
    w = os.path.join(base, d)
    s1, s2 = stage2_text(os.path.join(w, chid + '.out'))
    st1, st2 = steps(s1), steps(s2)
    print('=' * 70)
    print(name)
    print('  stage1: steps=%d  last t=%.2f  DT=%.4f  maxdiv=%s at %s' % (len(st1), st1[-1][1], st1[-1][0], st1[-1][4], st1[-1][5]))
    print('  stage2: steps=%d  last t=%.2f' % (len(st2), st2[-1][1]))
    print('  final STOP lines:', [l.strip() for l in s2.splitlines() if l.startswith('STOP')])
    hr = hrr_rows(os.path.join(w, chid + '_hrr.csv'))
    s2h = [r for r in hr if r[0] > st2[0][1] - 0.2]
    print('  stage2 HRR csv: rows=%d' % len(s2h))
    for lo, hi in [(76.9, 77.45), (77.45, 78.1), (78.1, 79.0), (105.5, 106.5)]:
        sel = [r for r in s2h if lo <= r[0] <= hi]
        if sel:
            print('    t in [%.2f,%.2f]: ' % (lo, hi) + ' | '.join('t=%.2f HRR=%.0fkW ZONE_01=%.0fPa' % r for r in sel[:4]))
    win = [s for s in st2 if 77.35 <= s[1] <= 78.0]
    print('  stage2 window 77.35..78.0 s:')
    for s in win:
        print('    DT=%.5f t=%.2f CFL=%s%s maxdiv=%s%s' % s)
    print('  min DT in stage2 up to t=110: %.5f' % min(s[0] for s in st2 if s[1] <= 110.5))
    smv = os.path.join(w, chid + '.smv')
    if os.path.exists(smv):
        with open(smv, 'r', errors='replace') as f:
            lines = f.read().splitlines()
        for i, l in enumerate(lines):
            if 'HIDE_OBST' in l or 'SHOW_OBST' in l:
                print('  smv:', l.strip(), lines[i + 1].strip())
    if 'fds6' in d:
        print('  FDS6 warnings of interest:')
        for l in (s1 + s2).splitlines():
            if 'WARNING' in l or 'LEAK' in l or 'duct' in l.lower():
                print('    ', l.strip()[:150])
