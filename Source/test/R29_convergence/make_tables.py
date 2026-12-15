# -*- coding: utf-8 -*-
"""Генерация markdown-таблиц отчётов из summary.json (анализ.py).
Формат fds_doc_formatting: десятичная запятая, NBSP перед единицами, «–» в заголовке таблицы.
"""
import json, os, sys
BASE = os.path.dirname(os.path.abspath(__file__))
S = json.load(open(os.path.join(BASE, "summary.json"), encoding="utf-8"))
NB = "\u00a0"
LABEL = {"dx050": "0,5", "dx025": "0,25", "dx020": "0,2", "dx010": "0,1"}
CELLS = {"2e4842c2": {"dx050": 20160, "dx025": 161280, "dx020": 315000, "dx010": 2520000},
         "648b8ef6": {"dx050": 34272, "dx025": 274176, "dx020": 535500, "dx010": 4284000},
         "8fb5e320": {"dx050": 57920, "dx025": 463360, "dx020": 905000, "dx010": 7240000}}

def n(v, d=0):
    if v is None:
        return "не выполнено"
    s = f"{v:,.{d}f}".replace(",", " ").replace(".", ",")
    return s

def hhmmss(sec):
    if sec is None:
        return "–"
    sec = int(round(sec)); h, r = divmod(sec, 3600); m, s = divmod(r, 60)
    return f"{h} ч {m:02d} мин {s:02d} с" if h else (f"{m} мин {s:02d} с")

def fmt_dt(v):
    return "–" if v is None else f"{v:.3f}".replace(".", ",")

def table_scenario(sc):
    rows = []
    for suf in ["dx050", "dx025", "dx020", "dx010"]:
        e = S["metrics"][sc].get(suf, {})
        c = S["vs_ref"][sc].get(suf, {})
        if "hrr_peak_kW" not in e:
            rows.append(f"| {LABEL[suf]} | {n(CELLS[sc][suf])} | не выполнено | – | – | – | – | – | – |")
            continue
        st, o, ti, qc = e.get("steps") or {}, e.get("out") or {}, e.get("T_info") or {}, e.get("q_check") or {}
        dH = c.get("HRR_maxabs"); dT = c.get("T_mean_maxabs")
        rows.append("| {} | {} | {} | {} | {} | {} | {} | {} | {}".format(
            LABEL[suf], n(CELLS[sc][suf]),
            n(st.get("steps")) if st else "–",
            hhmmss(o.get("wall_s")),
            f"{n(e['hrr_peak_kW'])}{NB}кВт на {n(e['hrr_peak_t'],1)}{NB}с",
            f"{n(ti.get('T_mean'),1)}{NB}°C",
            f"{n(ti.get('T_max'),1)}{NB}°C",
            ("–" if suf == "dx010" else (f"{n(dH)}{NB}кВт ({n(100*dH/max(c.get('HRR_refmax') or 1,1e-9),1)}%)" if dH is not None else "–")),
            ("–" if suf == "dx010" else (f"{n(dT,1)}{NB}°C" if dT is not None else "–")),
        ))
    return "\n".join(rows)

def table_early(sc, t_cut):
    """Ранняя фаза: HRR/Q_пред и расхождение с эталоном до t_cut."""
    rows = []
    for suf in ["dx050", "dx025", "dx020", "dx010"]:
        e = S["metrics"][sc].get(suf, {}); c = S["vs_ref"][sc].get(suf, {})
        qc = e.get("q_check")
        if not qc:
            rows.append(f"| {LABEL[suf]} | не выполнено | – | – | – |"); continue
        rows.append("| {} | {} | {} | {} | {} |".format(
            LABEL[suf],
            f"{n(qc['ratio_mean'],2)}",
            f"{n(qc['ratio_max'],2)} на {n(qc['ratio_max_t'],1)}{NB}с",
            f"{n(qc['ratio_end'],2)}",
            ("эталон" if suf == "dx010" else (f"{n(c.get('HRR_early_maxabs'))}{NB}кВт ({n(100*c.get('HRR_early_maxabs')/max(S['metrics'][sc]['dx010']['hrr_peak_kW'],1e-9),1)}% пика)" if c.get('HRR_early_maxabs') is not None else "–")),
        ))
    return "\n".join(rows)

def table_q(sc):
    rows = []
    p = S["metrics"][sc]["dx050"].get("prescribed") or S["metrics"][sc]["dx025"].get("prescribed") or {}
    for suf in ["dx050", "dx025", "dx020", "dx010"]:
        qc = S["metrics"][sc].get(suf, {}).get("q_check")
        if not qc:
            rows.append(f"| {LABEL[suf]} | – | – | – |"); continue
        rows.append(f"| {LABEL[suf]} | {n(qc['ratio_mean'],2)} | {n(qc['ratio_max'],2)} | {n(qc['ratio_end'],2)} |")
    return "\n".join(rows)

if __name__ == "__main__":
    sc = sys.argv[1]
    print("TAB_SUMMARY"); print(table_scenario(sc))
    print("TAB_Q"); print(table_q(sc))
    print("TAB_EARLY"); print(table_early(sc, None))
    for suf in ["dx050", "dx025", "dx020", "dx010"]:
        o = S["metrics"][sc].get(suf, {}).get("out") or {}
        print(suf, "warnings:", o.get("n_warnings"), o.get("warnings"), "stop:", o.get("stop"))
