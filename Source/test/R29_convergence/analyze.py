# -*- coding: utf-8 -*-
"""Сбор метрик сеточной чувствительности R29_convergence.
Читает только реальные выходные файлы вариантов; ничего не оценивает.
Использование: python analyze.py            -> summary.json + summary.md (числа)
"""
import os, re, json, sys
import numpy as np
import pandas as pd

BASE = os.path.dirname(os.path.abspath(__file__))
SCEN = ["2e4842c2", "648b8ef6", "8fb5e320"]
SUFS = ["dx050", "dx025", "dx020", "dx010"]
DX = {"dx050": 0.5, "dx025": 0.25, "dx020": 0.2, "dx010": 0.1}
COLS = ["Time", "HRR", "Q_RADI", "Q_CONV"]

def read_hrr(d, chid):
    p = os.path.join(d, f"{chid}_hrr.csv")
    if not os.path.exists(p):
        return None
    df = pd.read_csv(p, skiprows=1)
    df.columns = [c.strip() for c in df.columns]
    return df[[c for c in COLS if c in df.columns]].apply(pd.to_numeric, errors="coerce").dropna()

def read_devc_temp(d, chid, fds):
    """Средняя по группе старшая по z TEMPERATURE-DEVC температура T(t), °C."""
    p = os.path.join(d, f"{chid}_devc.csv")
    if not os.path.exists(p):
        return None, None, None, None
    txt = open(fds, "r", encoding="utf-8", errors="replace").read()
    devs = []
    for m in re.finditer(r"&DEVC ID='([^']+)' QUANTITY='TEMPERATURE' XYZ=([-\d.,]+)/", txt):
        x, y, z = [float(v) for v in m.group(2).split(",")]
        devs.append((m.group(1), z))
    if not devs:
        return None, None, None, None
    zmax = max(z for _, z in devs)
    ids = [i for i, z in devs if abs(z - zmax) < 1e-6]
    df = pd.read_csv(p, skiprows=1)
    df.columns = [c.strip() for c in df.columns]
    cols = [c for c in ids if c in df.columns]
    t = pd.to_numeric(df["Time"], errors="coerce")
    T = df[cols].apply(pd.to_numeric, errors="coerce")
    ok = t.notna() & T.notna().all(axis=1)
    t = t[ok].to_numpy(float)
    Tm = T[ok].to_numpy(float)
    return t, Tm.mean(axis=1), Tm, {"n_dev": len(cols), "z": zmax, "ids": cols,
                                   "T_mean": float(Tm.mean()), "T_max": float(Tm.max()),
                                   "T_end": float(Tm[-1].mean()),
                                   "T_dev_max": [float(x) for x in Tm.max(axis=0)]}

def read_steps(d, chid):
    p = os.path.join(d, f"{chid}_steps.csv")
    if not os.path.exists(p):
        return None
    df = pd.read_csv(p, skiprows=1)
    df.columns = ["Step", "Wall Time", "Step Size", "Simulation Time", "CPU Time"]
    n = len(df)
    ss = pd.to_numeric(df["Step Size"], errors="coerce").dropna()
    sim = pd.to_numeric(df["Simulation Time"], errors="coerce").dropna()
    cpu = pd.to_numeric(df["CPU Time"], errors="coerce").dropna()
    return {"steps": int(n),
            "dt_mean": float(ss.mean()), "dt_min": float(ss.min()),
            "t_end_sim": float(sim.iloc[-1]), "cpu_s": float(cpu.iloc[-1])}

def read_out(d, chid):
    p = os.path.join(d, f"{chid}.out")
    if not os.path.exists(p):
        return None
    raw = open(p, "rb").read().decode("utf-8", errors="replace")
    stop = re.findall(r"STOP: .*", raw)
    warn = [l.strip() for l in raw.splitlines() if "WARNING" in l.upper() or "adjacent to a solid" in l.lower()]
    inst = re.findall(r"Numerical Instability", raw)
    div = re.findall(r"Max divergence:\s+([-\d.E+]+)", raw)
    return {"stop": stop[-1] if stop else None, "n_warnings": len(warn),
            "warnings": sorted(set(warn))[:40], "instability": len(inst),
            "max_div": float(div[-1]) if div else None,
            "wall_s": None}

def wall(d):
    try:
        a = float(open(os.path.join(d, "start_epoch.txt")).read().strip())
        b = float(open(os.path.join(d, "end_epoch.txt")).read().strip())
        return b - a
    except Exception:
        return None

def prescribed(fds):
    """Q_пред(t) = HRRPUA * A_vent * F(t): пожарная SURF (с RAMP_Q), её VENT, RAMP_1, кВт."""
    txt = open(fds, "r", encoding="utf-8", errors="replace").read()
    surf = re.search(r"&SURF ID='([^']+)' HRRPUA=([\d.]+)[^\n]*RAMP_Q='RAMP_1'", txt)
    hrrpua = float(surf.group(2)); sid = surf.group(1)
    v = re.search(r"&VENT XB=([-\d.,]+) SURF_ID='%s'" % re.escape(sid), txt)
    xb = [float(x) for x in v.group(1).split(",")]
    L = [xb[1]-xb[0], xb[3]-xb[2], xb[5]-xb[4]]
    L.remove(min(L)); area = L[0]*L[1]
    rt, rf = [], []
    for m in re.finditer(r"&RAMP ID='RAMP_1' T=([\d.E+-]+) F=([\d.E+-]+)", txt):
        rt.append(float(m.group(1))); rf.append(float(m.group(2)))
    return np.array(rt), np.array(rf), {"hrrpua": hrrpua, "area": area, "peak_kW": hrrpua*area}

def q_check(d, chid, rt, rf, peak):
    """Сравнение вычисленного HRR с предписанным Q(t) = peak*F(t) (F=1 после последней точки RAMP)."""
    p = os.path.join(d, f"{chid}_hrr.csv")
    if not os.path.exists(p):
        return None
    df = pd.read_csv(p, skiprows=1); df.columns = [c.strip() for c in df.columns]
    t = pd.to_numeric(df["Time"], errors="coerce").to_numpy(float)
    h = pd.to_numeric(df["HRR"], errors="coerce").to_numpy(float)
    q = pd.to_numeric(df["Q_RADI"], errors="coerce").to_numpy(float)
    ok = ~np.isnan(t) & ~np.isnan(h); t, h, q = t[ok], h[ok], q[ok]
    if len(t) < 2:
        return None
    Qp = peak * np.interp(t, rt, rf, right=rf[-1])
    m = Qp > 0.02 * peak
    if m.sum() < 2:
        return None
    ratio = h[m] / Qp[m]
    k = np.argmax(ratio)
    # ранняя фаза – до 50 % пика предписанной кривой
    m50 = t[m][Qp[m] < 0.5*peak]
    return {"ratio_mean": float(ratio.mean()), "ratio_max": float(ratio[k]), "ratio_max_t": float(t[k]),
            "ratio_end": float(ratio[-1]), "t_last": float(t[-1]),
            "early_maxabs": float(np.abs(h[m][Qp[m] < 0.5*peak] - Qp[m][Qp[m] < 0.5*peak]).max()),
            "early_n": int(len(m50)), "q_end": float(q[-1])}

res = {}
for s in SCEN:
    res[s] = {}
    for suf in SUFS:
        d = os.path.join(BASE, s, f"{s}_finish_{suf}")
        fds = os.path.join(d, f"{s}_finish.fds")
        e = {}
        if os.path.isdir(d):
            hrr = read_hrr(d, s)
            t, Tm, Tmat, tinfo = read_devc_temp(d, s, fds)
            e["cells"] = None
            if hrr is not None:
                rt_, rf_, pinfo = prescribed(fds)
                e["prescribed"] = pinfo
                e["q_check"] = q_check(d, s, rt_, rf_, pinfo["peak_kW"])
                e["hrr"] = hrr
                e["hrr_peak_kW"] = float(hrr["HRR"].max())
                e["hrr_peak_t"] = float(hrr.loc[hrr["HRR"].idxmax(), "Time"])
                e["hrr_end_kW"] = float(hrr["HRR"].iloc[-1])
                e["t_last"] = float(hrr["Time"].iloc[-1])
            if t is not None:
                e["T"] = (t, Tm); e["T_info"] = tinfo; e["Tmat"] = (t, Tmat)
            e["steps"] = read_steps(d, s)
            o = read_out(d, s)
            if o is not None:
                o["wall_s"] = wall(d)
            e["out"] = o
        res[s][suf] = e

# Сопоставление с эталоном dx010
cmp = {}
for s in SCEN:
    ref = res[s].get("dx010", {})
    cmp[s] = {}
    tr = ref["hrr"]["Time"].to_numpy() if "hrr" in ref else None
    for suf in SUFS:
        e = res[s][suf]
        if "hrr" not in e or tr is None:
            continue
        c = {}
        if suf != "dx010":
            th = e["hrr"]["Time"].to_numpy()
            for col in ["HRR", "Q_RADI", "Q_CONV"]:
                if col not in e["hrr"]:
                    continue
                interp = np.interp(tr, th, e["hrr"][col].to_numpy())
                d_ = interp - ref["hrr"][col].to_numpy()
                c[f"{col}_maxabs"] = float(np.abs(d_).max())
                c[f"{col}_maxabs_t"] = float(tr[np.abs(d_).argmax()])
                c[f"{col}_refmax"] = float(ref["hrr"][col].abs().max())
                c[f"{col}_rel"] = float(np.abs(d_).max() / max(np.abs(ref["hrr"][col].to_numpy()).max(), 1e-9))
            # ранняя фаза: до момента достижения 50% пика эталона
            t50 = tr[np.argmax(ref["hrr"]["HRR"].to_numpy() >= 0.5 * ref["hrr_peak_kW"])]
            m = tr <= t50
            interp = np.interp(tr[m], th, e["hrr"]["HRR"].to_numpy())
            c["HRR_early_maxabs"] = float(np.abs(interp - ref["hrr"]["HRR"].to_numpy()[m]).max())
            c["early_t50"] = float(t50)
            if "T" in e and "T" in ref:
                tT, Tm = e["T"]; trT, Trm = ref["T"]
                nt = min(len(trT), len(tT))
                n = min(nt, 4000)
                tt = np.linspace(trT[0], trT[-1], n)
                a = np.interp(tt, tT, Tm); b = np.interp(tt, trT, Trm)
                c["T_mean_maxabs"] = float(np.abs(a - b).max())
                c["T_mean_maxabs_t"] = float(tt[np.abs(a - b).argmax()])
                c["T_mean_rel_end"] = float(abs(a[-1] - b[-1]) / max(abs(b[-1]), 1e-9))
        else:
            c["early_t50"] = float(tr[np.argmax(ref["hrr"]["HRR"].to_numpy() >= 0.5 * ref["hrr_peak_kW"])])
        cmp[s][suf] = c
    # попарные сравнения соседних шагов (крупный -> мелкий), эталон в паре – мелкий
    for a, b in zip(SUFS[:-1], SUFS[1:]):
        ea, eb = res[s][a], res[s][b]
        if "hrr" not in ea or "hrr" not in eb:
            continue
        tb = eb["hrr"]["Time"].to_numpy(); ta = ea["hrr"]["Time"].to_numpy()
        k = f"{a}_vs_{b}"; c = {}
        for col in ["HRR", "Q_RADI", "Q_CONV"]:
            if col not in ea["hrr"]:
                continue
            interp = np.interp(tb, ta, ea["hrr"][col].to_numpy())
            d_ = interp - eb["hrr"][col].to_numpy()
            c[f"{col}_maxabs"] = float(np.abs(d_).max()); c[f"{col}_maxabs_t"] = float(tb[np.abs(d_).argmax()])
            c[f"{col}_rel"] = float(np.abs(d_).max() / max(np.abs(eb["hrr"][col].to_numpy()).max(), 1e-9))
        pk = max(ea["hrr_peak_kW"], eb["hrr_peak_kW"])
        t50 = tb[np.argmax(eb["hrr"]["HRR"].to_numpy() >= 0.5 * eb["hrr_peak_kW"])]
        m = tb <= t50
        interp = np.interp(tb[m], ta, ea["hrr"]["HRR"].to_numpy())
        c["HRR_early_maxabs"] = float(np.abs(interp - eb["hrr"]["HRR"].to_numpy()[m]).max())
        c["HRR_early_rel_peak"] = c["HRR_early_maxabs"] / pk
        c["early_t50"] = float(t50)
        ml = tb >= t50
        c["HRR_late_maxabs"] = float(np.abs(np.interp(tb[ml], ta, ea["hrr"]["HRR"].to_numpy()) - eb["hrr"]["HRR"].to_numpy()[ml]).max())
        c["HRR_late_rel_peak"] = c["HRR_late_maxabs"] / pk
        if "T" in ea and "T" in eb:
            tT, Tm = ea["T"]; trT, Trm = eb["T"]
            n = 4000; tt = np.linspace(trT[0], trT[-1], n)
            A = np.interp(tt, tT, Tm); B = np.interp(tt, trT, Trm)
            c["T_mean_maxabs"] = float(np.abs(A - B).max()); c["T_mean_maxabs_t"] = float(tt[np.abs(A - B).argmax()])
            c["T_mean_late_maxabs"] = float(np.abs(A[tt >= t50] - B[tt >= t50]).max())
            c["T_peak_diff"] = float(ea["T_info"]["T_max"] - eb["T_info"]["T_max"])
            # по каждому извещателю группы: max|dT| по времени, статистика по группе
            if "Tmat" in ea and "Tmat" in eb and ea["T_info"]["ids"] == eb["T_info"]["ids"]:
                ta_, Ma = ea["Tmat"]; tb_, Mb = eb["Tmat"]
                n = min(len(tt), 3000); tti = np.linspace(tb_[0], tb_[-1], n)
                A2 = np.vstack([np.interp(tti, ta_, Ma[:, j]) for j in range(Ma.shape[1])])
                B2 = np.vstack([np.interp(tti, tb_, Mb[:, j]) for j in range(Mb.shape[1])])
                per = np.abs(A2 - B2).max(axis=1)
                c["T_dev_maxabs"] = float(per.max()); c["T_dev_median"] = float(np.median(per))
                c["T_dev_argmax_id"] = ea["T_info"]["ids"][int(per.argmax())]
                rise = max(np.abs(B2 - B2[0]).max(), 1e-9)
                c["T_rise_ref"] = float(rise)
                c["T_dev_maxabs_over_rise"] = float(per.max() / rise)
        cmp[s][k] = c

def clean(o):
    if isinstance(o, dict):
        return {k: clean(v) for k, v in o.items() if k not in ("hrr", "T", "Tmat")}
    if isinstance(o, (np.floating,)):
        return float(o)
    if isinstance(o, (np.integer,)):
        return int(o)
    return o

summary = {"metrics": clean(res), "vs_ref": cmp}
json.dump(summary, open(os.path.join(BASE, "summary.json"), "w"), indent=1, ensure_ascii=False)

# Краткая текстовая сводка
lines = []
for s in SCEN:
    lines.append(f"== {s}")
    for suf in SUFS:
        e = res[s][suf]; c = cmp[s].get(suf, {})
        if not e or "hrr" not in e:
            lines.append(f"  {suf}: не выполнено"); continue
        st = e["steps"] or {}; o = e["out"] or {}; ti = e["T_info"]; qc = e.get("q_check") or {}
        lines.append(f"  {suf}: steps={st.get('steps')} wall={o.get('wall_s')}s dt_mean={st.get('dt_mean'):.4f} "
                     f"HRR_peak={e['hrr_peak_kW']:.1f}@{e['hrr_peak_t']:.1f}s Tmean={ti['T_mean']:.2f} Tmax={ti['T_max']:.2f} "
                     f"dHRR={c.get('HRR_maxabs','-')} dHRR_early={c.get('HRR_early_maxabs','-')} dT={c.get('T_mean_maxabs','-')} "
                     f"Q/Qp mean={qc.get('ratio_mean','-')} max={qc.get('ratio_max','-')}@{qc.get('ratio_max_t','-')} end={qc.get('ratio_end','-')} "
                     f"warn={o.get('n_warnings')} stop={o.get('stop')}")
open(os.path.join(BASE, "summary.txt"), "w", encoding="utf-8").write("\n".join(lines))
print("\n".join(lines))
