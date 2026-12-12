#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Extract FDS+Evac (original, FDS 5.5.3) evacuation time series.

Reads CHID_evac.csv of both cases and writes orig_curves.csv with columns:
    case,time_s,n_inside,n_evac_total
n_inside  = AllAgents column of CHID_evac.csv
n_evac_total = sum of ExitCounter columns (cumulative agents through the exits)
Also prints a summary: last-exit time, evacuated count, per-exit distribution.
"""
import csv, os, sys

BASE = os.path.dirname(os.path.abspath(__file__))
CASES = [
    ("A", os.path.join(BASE, "A_corridor"), "A_corridor_orig"),
    ("B", os.path.join(BASE, "B_hall"),    "B_hall_orig"),
]

def read_evac_csv(path):
    with open(path, newline="", encoding="utf-8", errors="replace") as f:
        rows = [r for r in csv.reader(f) if r]
    roles = [c.strip() for c in rows[0]]   # units/roles row
    names = [c.strip() for c in rows[1]]   # object names row
    data = rows[2:]
    t_col = roles.index("s")
    inside_col = roles.index("AgentsInside")
    exit_cols = [i for i, r in enumerate(roles) if r == "ExitCounter"]
    out = []
    for r in data:
        if len(r) <= max(exit_cols + [inside_col, t_col]):
            continue
        t = float(r[t_col])
        n_in = int(r[inside_col])
        n_out = sum(int(float(r[i])) for i in exit_cols)
        out.append((t, n_in, n_out, r))
    per_exit = {names[i]: int(float(out[-1][3][i])) for i in exit_cols}
    out = [(t, n_in, n_out) for t, n_in, n_out, _ in out]
    return out, per_exit

def main():
    curves_path = os.path.join(BASE, "orig_curves.csv")
    summary = []
    with open(curves_path, "w", newline="", encoding="utf-8") as fout:
        w = csv.writer(fout)
        w.writerow(["case", "time_s", "n_inside", "n_evac_total"])
        for case, d, chid in CASES:
            p = os.path.join(d, chid + "_evac.csv")
            if not os.path.exists(p):
                print("MISSING:", p)
                continue
            series, per_exit = read_evac_csv(p)
            for t, n_in, n_out in series:
                w.writerow([case, f"{t:.5f}", n_in, n_out])
            n0 = series[0][1]
            t_evac = None
            for t, n_in, n_out in series:
                if n_in == 0 and n_out >= n0:
                    t_evac = t
                    break
            n_final = series[-1][2]
            t_last = series[-1][0]
            summary.append((case, chid, n0, n_final, t_evac, t_last, per_exit,
                            os.path.getsize(p)))
    for s in summary:
        case, chid, n0, n_final, t_evac, t_last, per_exit, sz = s
        print(f"case {case} ({chid}): initial={n0}, evacuated={n_final}, "
              f"t_last_exit={t_evac}, t_end_of_log={t_last}, "
              f"per_exit={per_exit}, csv_size={sz}")
    print("written:", curves_path)

if __name__ == "__main__":
    main()
