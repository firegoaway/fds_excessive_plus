# -*- coding: utf-8 -*-
"""
_ref1140.py -- reference hand calculation (Методика 1140) for the two neutral
FLOW-mode test cases T33_flow_queue and T33_flow_merge (revision R33).

Clause numbers below refer to: приказ МЧС России от 14.11.2022 N 1140,
приложение N 2 (parameters of movement) and приложение N 6 (simplified
analytical model of evacuation).

Implemented formulas
--------------------
П6.3 (density on a segment):      D_i = N_i / (l_i * b_i)            [pers/m2]
Dimensionless density (прил. 2, п. 11 and П2.2 usage):  Ddim_i = D_i * f
П2.1 (speed vs density, Table П2.6 row М0-3):
    v = V0                                    if Ddim <= D0
    v = V0 * (1 - a * ln(Ddim / D0))          if Ddim >  D0
    horizontal path:  V0=100.0, a=0.295, D0=0.51
    door (проём):     V0=100.0, a=0.295, D0=0.65
m coefficient (прил. 2, п. 11, door influence at a boundary):
    m = 1                  at Ddim < 0.5 m2/m2
    m = 1.25 - 0.05 * Ddim at Ddim >= 0.5 m2/m2
П2.2 (intensity):  q = Ddim * v * m   [m/min]
П2.8 (caps, Table П2.8):
    q_max: horizontal 16.5 m/min, door 19.6 m/min  -> v is capped so q <= q_max
    q_Dmax (crowd regime at a door of width b < 1.6 m): q_Dmax = 2.5 + 3.75 * b
П6.1, П6.2 (movement time):  t_i = l_i / v_i  [min]
Boundary flow (by-plot balance, прил. 6, П6.7, П6.10-П6.12):
    Q_free = min(q_i, q_max_kind) * b / (60 * f)      [pers/s]
    Q_crowd(door) = q_Dmax * b / (60 * f)             [pers/s]
    Q_used  = min(Q_free, Q_crowd)
Total evacuation time (by-plot method, приложение N 6):
    t = max over bottlenecks ( t_mov_to_bottleneck + N_remaining / Q_used )
f = 0.1 m2/pers for М0-3 in summer clothing (прил. 2, п. 10; Table П2.6, row 3).
"""
import math
import sys

F = 0.1          # m2/pers, horizontal projection area, прил. 2 п. 10, Table П2.6 (М0-3)
V0H, AH, D0H = 100.0, 0.295, 0.51   # horizontal path, Table П2.6 row М0-3
V0D, AD, D0D = 100.0, 0.295, 0.65   # door (проём), Table П2.6 row М0-3
QMAX_H = 16.5    # m/min, Table П2.8
QMAX_D = 19.6    # m/min, Table П2.8


def q_dmax_door(b):
    """Table П2.8: crowd intensity at a door, m/min."""
    return 8.5 if b >= 1.6 else 2.5 + 3.75 * b


def speed(n, dimless_density, kind):
    """П2.1 speed with the m coefficient and the П2.8 q_max cap, m/min."""
    if kind == 'H':
        V0, a, D0, qmax = V0H, AH, D0H, QMAX_H
    else:  # 'D' door path itself
        V0, a, D0, qmax = V0D, AD, D0D, QMAX_D
    if n == 0 or dimless_density <= D0:
        v = V0
    else:
        v = V0 * (1.0 - a * math.log(dimless_density / D0))
    if kind == 'D' and dimless_density >= 0.5:       # m coefficient (doors only), прил. 2 п. 11
        v *= 1.25 - 0.05 * dimless_density
    q = dimless_density * v
    if q > qmax:                                    # П2.8 cap
        v = qmax / dimless_density
    return v


def segment_row(name, n, length, width, kind='H'):
    """Compute and print one segment row; returns dict."""
    area = length * width
    d_pers = n / area if n else 0.0                 # П6.3, pers/m2
    ddim = d_pers * F                               # dimensionless, m2/m2
    v = speed(n, ddim, kind) if length > 0 else 0.0
    q = ddim * v                                    # П2.2, m/min
    t_min = length / v if v > 0 else 0.0            # П6.2
    t_s = t_min * 60.0
    print(f"  {name:<22} {n:>4} {d_pers:>7.3f} {ddim:>7.3f} {v:>8.2f} {q:>8.2f} {'-':>8} {t_s:>8.2f}")
    return dict(name=name, n=n, d_pers=d_pers, ddim=ddim, v=v, q=q, t_s=t_s)


def boundary_row(name, q_in, b, q_crowd=None):
    """Flow through a boundary; q_in in m/min, b in m. Returns Q_used in pers/s."""
    q_free_cap_h = QMAX_H if q_crowd is None else QMAX_D
    q_capped = min(q_in, q_free_cap_h)
    q_free = q_capped * b / (60.0 * F)              # pers/s
    q_crowd_v = (q_dmax_door(b) * b / (60.0 * F)) if q_crowd else None
    q_used = min(q_free, q_crowd_v) if q_crowd_v is not None else q_free
    reg = 'crowd' if (q_crowd_v is not None and q_crowd_v < q_free) else 'free'
    extra = f"{q_crowd_v:>8.3f}" if q_crowd_v is not None else f"{'-':>8}"
    print(f"  {name:<22} {'':>4} {'':>7} {'':>7} {'':>8} {q_capped:>8.2f} {q_free:>8.3f} {'-':>8}  "
          f"Q_crowd={extra}  -> Q_used={q_used:.3f} ({reg})")
    return q_used


def report_queue():
    print("=" * 78)
    print("CASE T33_flow_queue: corridor 2 x 30 m, N=50 (M0-3), door 1.0 m, exit at x=30")
    print("Route: CORR1 (l=30 m, b=2 m) -> DOOR1 (b=1.0 m, zero length) -> EX1")
    print("-" * 78)
    hdr = (f"  {'segment/boundary':<22} {'N':>4} {'D pers/m2':>9} {'D m2/m2':>9} "
           f"{'v m/min':>8} {'q m/min':>9} {'Q pers/s':>9} {'t_i s':>9}")
    print(hdr)
    seg = segment_row("CORR1 (movement)", 50, 30.0, 2.0, 'H')
    t_head_to_door = seg['t_s']
    q_door_crowd = q_dmax_door(1.0)
    print(f"  q_Dmax(door b=1.0) = 2.5 + 3.75*1.0 = {q_door_crowd:.2f} m/min   (Table П2.8)")
    q_used = boundary_row("CORR1 -> DOOR1 (b=1.0)", seg['q'], 1.0, q_crowd=True)
    t_discharge = 50.0 / q_used
    t_total = t_head_to_door + t_discharge
    print("-" * 78)
    print(f"  By-plot (прил. N 6, П6.11-type): t = t_head_to_door + N/Q = "
          f"{t_head_to_door:.2f} + 50/{q_used:.3f} = {t_total:.2f} s")
    print(f"  Steady flow through the 1.0 m door:")
    print(f"    crowd regime:    q_Dmax = {q_door_crowd:.2f} m/min -> "
          f"Q = {q_door_crowd * 1.0 / (60.0 * F):.3f} pers/s")
    print(f"    free-flow cap:   q_max  = {QMAX_D:.2f} m/min -> "
          f"Q = {QMAX_D * 1.0 / (60.0 * F):.3f} pers/s")
    print(f"  ESTIMATED EVACUATION TIME (queue case): {t_total:.1f} s")
    return t_total


def report_merge():
    print("=" * 78)
    print("CASE T33_flow_merge: A and B 2 x 20 m (40 pers each) -> MERGE1 2 x 2 m -> "
          "C 2 x 18 m -> door 1.2 m -> exit")
    print("Route: CORRA/CORRB (l=20 m, b=2 m) -> MERGE1 (l=2 m) -> CORRC (l=18 m) -> "
          "DOOR1 (b=1.2 m) -> EX1")
    print("-" * 78)
    hdr = (f"  {'segment/boundary':<22} {'N':>4} {'D pers/m2':>9} {'D m2/m2':>9} "
           f"{'v m/min':>8} {'q m/min':>9} {'Q pers/s':>9} {'t_i s':>9}")
    print(hdr)
    sa = segment_row("CORRA (movement)", 40, 20.0, 2.0, 'H')
    sb = segment_row("CORRB (movement)", 40, 20.0, 2.0, 'H')
    q_in_branch = sa['q']                           # same for B
    print(f"  Merge entrance (прил. N 6, П6.6/П6.7): q_sum = {q_in_branch} + {q_in_branch} "
          f"= {2 * q_in_branch:.1f} m/min > q_max = {QMAX_H} -> crowd forms")
    q_merge = boundary_row("CORRA/CORRB -> MERGE1 (b=2.0)", 2 * q_in_branch, 2.0)
    # MERGE1 and CORRC start empty: the head of the flow traverses them at free
    # speed (П6.2 with the initial density of an empty segment). The crowd fed
    # into them behind the head moves in the regime q = q_max = 16.5 m/min at
    # D = 0.9 (П6.x: "при значении D = 0,9 и более"), i.e. v ~ 18.3 m/min.
    v_crowd = QMAX_H / 0.9
    print(f"  MERGE1/CORRC start empty: head passes at free speed 100.00 m/min; "
          f"filling stream behind the head: q = {QMAX_H:.2f} m/min at D = 0.9 -> "
          f"v = {v_crowd:.2f} m/min (П6.x, П6.13)")
    sm = segment_row("MERGE1 (head, empty)", 0, 2.0, 2.0, 'H')
    sc = segment_row("CORRC (head, empty)", 0, 18.0, 2.0, 'H')
    t_head_to_merge = sa['t_s']
    t_head_to_door = sa['t_s'] + sm['t_s'] + sc['t_s']
    print(f"  Head of the flow: reaches merge at {t_head_to_merge:.2f} s, "
          f"reaches the door at {t_head_to_door:.2f} s")
    q_door_crowd = q_dmax_door(1.2)
    print(f"  q_Dmax(door b=1.2) = 2.5 + 3.75*1.2 = {q_door_crowd:.2f} m/min   (Table П2.8)")
    q_used_door = boundary_row("CORRC -> DOOR1 (b=1.2)", QMAX_H, 1.2, q_crowd=True)
    t_discharge = 80.0 / q_used_door
    t_via_merge = t_head_to_merge + 80.0 / q_merge
    t_total = max(t_via_merge, t_head_to_door + t_discharge)
    print("-" * 78)
    print(f"  By-plot candidates:")
    print(f"    merge entrance:  {t_head_to_merge:.2f} + 80/{q_merge:.3f} = {t_via_merge:.2f} s")
    print(f"    door:            {t_head_to_door:.2f} + 80/{q_used_door:.3f} = "
          f"{t_head_to_door + t_discharge:.2f} s")
    print(f"  ESTIMATED EVACUATION TIME (merge case): {t_total:.1f} s")
    return t_total


def main():
    try:
        sys.stdout.reconfigure(encoding='utf-8')
    except Exception:
        pass
    tq = report_queue()
    tm = report_merge()
    print("=" * 78)
    print("SUMMARY: T33_flow_queue ~ %.1f s, T33_flow_merge ~ %.1f s (hand calc, Методика 1140)"
          % (tq, tm))


if __name__ == '__main__':
    main()
