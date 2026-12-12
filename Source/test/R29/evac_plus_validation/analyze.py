# -*- coding: utf-8 -*-
"""Обработка результатов валидации EVAC+ / FDS+Evac на полигоне test/R29.

Читает выходные файлы прогонов, строит графики (figures/*.png) и печатает
таблицы разметки Markdown. Ничего в каталогах прогонов не меняет, кроме
создания каталога figures.
"""
import csv
import os
import re
import sys

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

HERE = os.path.dirname(os.path.abspath(__file__))
EP = os.path.join(HERE, 'evacplus')
FIG = os.path.join(HERE, 'figures')
os.makedirs(FIG, exist_ok=True)

plt.rcParams['font.family'] = 'DejaVu Sans'
plt.rcParams['font.size'] = 10
plt.rcParams['axes.grid'] = True
plt.rcParams['grid.alpha'] = 0.3


def read_csv(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        rows = list(csv.reader(f))
    head = [c.strip() for c in rows[0]]
    data = [[c.strip() for c in r] for r in rows[1:] if len(r) == len(head) and r[0].strip()]
    return head, data


def evac_curve(chid, d):
    head, data = read_csv(os.path.join(d, chid + '_evac.csv'))
    t = [float(r[0]) for r in data]
    cols = {name: [float(r[i]) for r in data] for i, name in enumerate(head)}
    return t, cols, head


def out_field(text, pattern, idx):
    m = re.search(pattern, text)
    return float(m.group(1).split()[idx]) if m else None


def summary(chid, d):
    text = open(os.path.join(d, chid + '_evac.out'), encoding='utf-8', errors='replace').read().replace('\r\n', '\n')
    s = {}
    s['generated'] = int(re.search(r'Agents generated :\s+(\d+)', text).group(1))
    s['evacuated'] = int(re.search(r'Agents evacuated :\s+(\d+)', text).group(1))
    s['remaining'] = int(re.search(r'Agents remaining :\s+(\d+)', text).group(1))
    s['steps'] = int(re.search(r'Steps executed\s*:\s+(\d+)', text).group(1))
    s['last'] = float(re.search(r'Last exit time, s:\s+([\d.]+)', text).group(1))
    m = re.search(r'Engine wall time, s:\s+([\d.]+)', text)
    s['wall'] = float(m.group(1)) if m else None
    s['exits'] = {e: (int(n), float(t)) for e, n, t in
                  re.findall(r'Exit (\S+) passed:\s+(\d+)\n\s+Exit \1 last at, s:\s+([\d.]+)', text)}
    s['classes'] = {c: (int(g), int(e), int(r), float(t)) for c, g, e, r, t in
                    re.findall(r'Class (\S+): generated\s+(\d+); evacuated\s+(\d+); remaining\s+(\d+); last exit at, s:\s+([\d.]+)', text)}
    s['balance'] = {b: int(v) for b, v in re.findall(r'^\s+(\S+): placed.*balance\s+(-?\d+)', text, re.M)}
    s['eps_mean'] = float(re.search(r'Mean epsilon\s+:\s+([\d.]+)', text).group(1))
    s['eps_max'] = float(re.search(r'Max  epsilon \(link\)\s+:\s+([\d.]+)', text).group(1))
    s['resync'] = int(re.search(r'Resynchronizations\s+:\s+(\d+)', text).group(1))
    s['cmp'] = int(re.search(r'Comparisons\s+:\s+(\d+)', text).group(1))
    blocks = re.findall(r'Boundary\s+:\s+(\S+)\n\s+Passed, agents\s+:\s+(\d+)\n\s+Mean t_d, s\s+:\s+([\d.]+)\n'
                        r'\s+Max  t_d, s\s+:\s+([\d.]+)\n\s+Max queue, agents\s+:\s+(\d+)\n\s+Crowd episodes\s+:\s+(\d+)\n'
                        r'\s+Sum t_cr \(meas.\), s :\s+([\d.]+)\n\s+Sum t_cr \(16\), s\s+:\s+([\d.]+)', text)
    s['bnd'] = {b: dict(n=int(n), td=float(td), tdmax=float(tdm), qmax=int(q), ep=int(ep), tcr=float(tcr), tcr16=float(t16))
                for b, n, td, tdm, q, ep, tcr, t16 in blocks}
    m = re.search(r'T_quantile, s\s*:\s*([\d.]+)\s+Reference median, s\s*:\s*([\d.]+)\s+Reference P=0\.95, s\s*:\s*([\d.]+)\s+'
                  r'Sample min / max, s\s*:\s*([\d.]+)\s*/\s*([\d.]+)\s+Sample mean, s\s*:\s*([\d.]+)\s+Sample sigma, s\s*:\s*([\d.]+)', text)
    if m:
        s['stoch'] = dict(q=float(m.group(1)), med=float(m.group(2)), p95=float(m.group(3)), mn=float(m.group(4)),
                          mx=float(m.group(5)), mean=float(m.group(6)), sig=float(m.group(7)))
    return s



def loc(axs):
    """Десятичная запятая в подписях легенды."""
    if not hasattr(axs, '__iter__'):
        axs = [axs]
    for a in axs:
        lg = a.get_legend()
        if lg is not None:
            for t in lg.get_texts():
                t.set_text(re.sub(r'(\d)\.(\d)', r'\1,\2', t.get_text()))


def md_table(head, rows):
    out = ['| ' + ' | '.join(head) + ' |', '|' + '---|' * len(head)]
    for r in rows:
        out.append('| ' + ' | '.join(str(x) for x in r) + ' |')
    return '\n'.join(out)


if __name__ == '__main__':
    A = summary('vpA', os.path.join(EP, 'A_corridor'))
    B = summary('vpB', os.path.join(EP, 'B_hall'))
    B0 = summary('vpB0', os.path.join(EP, 'B0_hall_single_route'))
    B2 = summary('vpB2', os.path.join(EP, 'B2_hall_doors12'))
    C = summary('vpC', os.path.join(EP, 'C_hall_wander'))
    tA, cA, hA = evac_curve('vpA', os.path.join(EP, 'A_corridor'))
    tB, cB, hB = evac_curve('vpB', os.path.join(EP, 'B_hall'))
    tB0, cB0, _ = evac_curve('vpB0', os.path.join(EP, 'B0_hall_single_route'))
    tB2, cB2, _ = evac_curve('vpB2', os.path.join(EP, 'B2_hall_doors12'))

    orig = {}
    p_orig = os.path.join(HERE, 'orig', 'orig_curves.csv')
    if os.path.exists(p_orig):
        with open(p_orig, encoding='utf-8', errors='replace') as f:
            for r in csv.DictReader(f):
                orig.setdefault(r['case'], []).append((float(r['time_s']), float(r['n_evac_total'])))

    # ---- Figure 1: evacuation curves
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2))
    nA = A['generated']
    ax[0].plot(tA, [nA - x for x in cA['N_evac_total']], lw=2, label='EVAC+ (FIXED), T = %.2f s' % A['last'])
    if 'A' in orig:
        o = sorted(orig['A'])
        _tot = max(y for _, y in o)
        _t = [x for x, y in o if y >= _tot][0]
        ax[0].plot([x for x, _ in o], [nA - y for _, y in o], lw=2, ls='--', label='FDS+Evac 5.5.3, T = %s с' % ('%.2f' % _t).replace('.', ','))
    ax[0].axvline(55.2, color='k', ls=':', lw=1, label='Аналитика П6.2: 55,2 с')
    ax[0].set(xlabel='Время, с', ylabel='Число людей в здании, чел.', title='А: коридор 40 x 2 м, 100 чел.')
    ax[0].set_xlim(0, max(70, A['last'] * 1.08))
    ax[0].legend(fontsize=8)
    nB = B['generated']
    ax[1].plot(tB, cB['N_inside'], lw=2, label='B: выходы 2 м, T = %.1f с' % B['last'])
    ax[1].plot(tB2, cB2['N_inside'], lw=2, label='B2: проёмы 1,2 м, T = %.1f с' % B2['last'])
    ax[1].plot(tB0, cB0['N_inside'], lw=2, label='B0: три сквозных прохода, T = %.1f с' % B0['last'])
    if 'B' in orig:
        o = sorted(orig['B'])
        _tot = max(y for _, y in o)
        _t = [x for x, y in o if y >= _tot][0]
        ax[1].plot([x for x, _ in o], [nB - y for _, y in o], lw=2, ls='--', label='FDS+Evac 5.5.3, T = %s с' % ('%.2f' % _t).replace('.', ','))
    ax[1].set(xlabel='Время, с', title='Зал 40 x 23 м, 360 чел., три группы мобильности')
    ax[1].set_xlim(0, max(100, max(B0['last'], B['last'], B2['last']) * 1.08))
    ax[1].legend(fontsize=8)
    loc(ax)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, 'fig1_curves.png'), dpi=150)
    plt.close(fig)

    # ---- Figure 2: exits in B and B0
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2))
    ex = [c for c in hB if c.startswith('Exit_')]
    styles = ['-', '--', '-.', ':', (0, (3, 1, 1, 1)), (0, (5, 1))]
    for i, c in enumerate(ex):
        ax[0].plot(tB, cB[c], lw=1.8, ls=styles[i % 6], label=c[5:])
    ax[0].set(xlabel='Время, с', ylabel='Вышло через выход, чел.', title='B: накопленное число вышедших по выходам')
    ax[0].legend(fontsize=8, ncol=2)
    for i, c in enumerate(ex):
        ax[1].plot(tB0, cB0[c], lw=1.8, ls=styles[i % 6], label=c[5:])
    ax[1].set(xlabel='Время, с', title='B0: накопленное число вышедших по выходам')
    ax[1].legend(fontsize=8, ncol=2)
    loc(ax)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, 'fig2_exits.png'), dpi=150)
    plt.close(fig)

    # ---- Figure 3: queue at the door (B2)
    _, prot = read_csv(os.path.join(EP, 'B2_hall_doors12', 'vpB2_evac_prot.csv'))
    prot = [r for r in prot if len(r) == 11]
    seg = [(float(r[0]), float(r[5]), float(r[6]), float(r[4])) for r in prot if r[1] == 'SEG' and r[2] == 'A1w']
    bnd_w = [(float(r[0]), float(r[8])) for r in prot if r[1] == 'BND' and r[2] == 'DA1w']
    bnd_e = [(float(r[0]), float(r[8])) for r in prot if r[1] == 'BND' and r[2] == 'DA1e']
    fig, ax = plt.subplots(figsize=(8, 4.2))
    ax.plot([x for x, _ in bnd_w], [y for _, y in bnd_w], lw=2, marker='o', ms=3, label='Очередь перед проёмом DA1w (запад), чел.')
    ax.plot([x for x, _ in bnd_e], [y for _, y in bnd_e], lw=2, marker='s', ms=3, label='Очередь перед проёмом DA1e (восток), чел.')
    ax.set(xlabel='Время, с', ylabel='Длина очереди, чел.', title='B2: очереди перед дверными проёмами шириной 1,2 м',
           xlim=(0, 60))
    ax2 = ax.twinx()
    ax2.plot([x for x, _, _, _ in seg], [v / 60.0 for _, v, _, _ in seg], lw=1.6, color='tab:red', label='Скорость на участке A1w, м/с')
    ax2.set_ylabel('Расчётная скорость потока, м/с', color='tab:red')
    ax2.grid(False)
    h1, l1 = ax.get_legend_handles_labels()
    h2, l2 = ax2.get_legend_handles_labels()
    ax.legend(h1 + h2, l1 + l2, fontsize=8, loc='upper right')
    loc(ax)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, 'fig3_door_queue.png'), dpi=150)
    plt.close(fig)

    # ---- Figure 4: stochastic batch
    _, dist = read_csv(os.path.join(EP, 'C_hall_wander', 'vpC_evac_dist.csv'))
    tv = [float(r[2]) for r in dist if r[0].strip().isdigit()]
    fig, ax = plt.subplots(figsize=(8, 4.2))
    ax.hist(tv, bins=12, color='tab:blue', edgecolor='k', alpha=0.8)
    st = C['stoch']
    for val, lab, col in ((st['med'], 'медиана %.2f с' % st['med'], 'tab:green'),
                          (st['p95'], 'P = 0,95: %.2f с' % st['p95'], 'tab:orange'),
                          (st['q'], 'квантиль 0,999: %.2f с' % st['q'], 'tab:red')):
        ax.axvline(val, color=col, lw=2, label=lab)
    ax.axvline(B['last'], color='k', ls=':', lw=1.5, label='Детерминированный расчёт: %.1f с' % B['last'])
    ax.set(xlabel='Расчётное время эвакуации, с', ylabel='Число прогонов',
           title='C: распределение времени эвакуации, 100 независимых прогонов')
    ax.legend(fontsize=8)
    loc(ax)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, 'fig4_stochastic.png'), dpi=150)
    plt.close(fig)

    # ---- Figure 5: sweep
    sw = {}
    for d in sorted(os.listdir(os.path.join(EP, 'sweep'))):
        p = os.path.join(EP, 'sweep', d)
        if not os.path.isdir(p) or not os.path.exists(os.path.join(p, 'vpsw_evac.out')):
            continue
        s = summary('vpsw', p)
        m = re.match(r'sw_w(\d+)_n(\d+)', d)
        m2 = re.match(r'sw_open_n(\d+)', d)
        if m:
            sw[(float(m.group(1)) / 100.0, int(m.group(2)))] = s
        elif m2:
            sw[('open', int(m2.group(1)))] = s
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2))
    for n, col in ((360, 'tab:blue'), (720, 'tab:red')):
        pts = sorted((w, s['last']) for (w, nn), s in sw.items() if w != 'open' and nn == n)
        ax[0].plot([p[0] for p in pts], [p[1] for p in pts], marker='o', lw=2, color=col, label='%d чел.' % n)
        if ('open', n) in sw:
            ax[0].axhline(sw[('open', n)]['last'], color=col, ls='--', lw=1)
    ax[0].set_xlim(0.85, 2.45)
    ax[0].set(xlabel='Ширина дверного проёма, м', ylabel='Расчётное время эвакуации, с',
              title='Время эвакуации от ширины проёма\n(штрих – выход без двери)')
    ax[0].legend()
    pts = sorted((n, s['last']) for (w, n), s in sw.items() if w == 'open')
    ax[1].plot([p[0] for p in pts], [p[1] for p in pts], marker='o', lw=2, label='Выходы 2 м без двери')
    for w in (0.9, 1.2):
        pts = sorted((n, s['last']) for (ww, n), s in sw.items() if ww == w)
        ax[1].plot([p[0] for p in pts], [p[1] for p in pts], marker='s', lw=2, label=('Проёмы %.1f м' % w).replace('.', ','))
    ax[1].set(xlabel='Численность, чел.', ylabel='Расчётное время эвакуации, с', title='Время эвакуации от численности')
    ax[1].legend()
    loc(ax)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, 'fig5_sweep.png'), dpi=150)
    plt.close(fig)

    # ---- tables
    print('## T1 Сводка прогонов')
    rows = []
    for name, s in (('A', A), ('B', B), ('B0', B0), ('B2', B2), ('C (прогон 100)', C)):
        rows.append([name, s['generated'], s['evacuated'], s['remaining'], '%.2f' % s['last'], s['steps'],
                     '%.3f' % (s['wall'] or 0)])
    print(md_table(['Сценарий', 'Размещено', 'Эвакуировано', 'Осталось', 'Последний выход, с', 'Шагов', 'Время счёта, с'], rows))
    print()
    print('## T2 Классы мобильности')
    rows = []
    for name, s in (('B', B), ('B2', B2)):
        for c in ('M0-3', 'M1', 'M2'):
            g, e, r, t = s['classes'][c]
            rows.append([name, c, g, e, r, '%.1f' % t])
    print(md_table(['Сценарий', 'Класс', 'Размещено', 'Эвакуировано', 'Осталось', 'Последний выход, с'], rows))
    print()
    print('## T3 Выходы B')
    print(md_table(['Выход', 'Вышло, чел.', 'Последний выход, с'], [[k, v[0], '%.1f' % v[1]] for k, v in B['exits'].items()]))
    print()
    print('## T3b Выходы B0')
    print(md_table(['Выход', 'Вышло, чел.', 'Последний выход, с'], [[k, v[0], '%.1f' % v[1]] for k, v in B0['exits'].items()]))
    print()
    print('## T4 Границы B2')
    print(md_table(['Граница', 'Тип', 'Пропущено, чел.', 'Среднее t_з, с', 'Макс. t_з, с', 'Макс. очередь, чел.', 'Эпизодов скопления', 't_ск изм., с', 't_ск (16), с'],
                   [[k, 'проём' if k.startswith('D') else 'выход', v['n'], '%.2f' % v['td'], '%.2f' % v['tdmax'], v['qmax'], v['ep'],
                     '%.2f' % v['tcr'], '%.2f' % v['tcr16']] for k, v in B2['bnd'].items()]))
    print()
    print('## T5 Стохастика C')
    print(md_table(['Величина', 'Значение, с'], [[k, '%.2f' % v] for k, v in C['stoch'].items()]))
    print('runs:', len(tv), 'min', min(tv), 'max', max(tv))
    print()
    print('## T6 Контроль баланса')
    print(md_table(['Сценарий', 'Сравнений', 'Среднее eps', 'Макс. eps', 'Ресинхронизаций', 'Баланс участков'],
                   [[n, s['cmp'], '%.5f' % s['eps_mean'], '%.5f' % s['eps_max'], s['resync'], sum(abs(v) for v in s['balance'].values())]
                    for n, s in (('A', A), ('B', B), ('B0', B0), ('B2', B2), ('C', C))]))
    print()
    print('## T7 Серия')
    rows = []
    for (w, n), s in sorted(sw.items(), key=lambda kv: (str(kv[0][0]) if kv[0][0] != 'open' else 'z', kv[0][1])):
        b = s['bnd']
        doors = [v for k, v in b.items() if k.startswith('D')]
        rows.append(['открытый выход 2 м' if w == 'open' else '%.1f' % w, n, '%.1f' % s['last'],
                     '%.1f' % s['classes']['M0-3'][3], '%.1f' % s['classes']['M1'][3], '%.1f' % s['classes']['M2'][3],
                     max([v['qmax'] for v in doors], default=0),
                     max([v['tdmax'] for v in doors], default=0.0),
                     max([v['ep'] for v in doors], default=0), s['evacuated']])
    print(md_table(['Ширина проёма, м', 'Численность, чел.', 'T_эвак, с', 'М0-3, с', 'М1, с', 'М2, с', 'Макс. очередь, чел.', 'Макс. t_з, с', 'Эпизодов', 'Эвакуировано'], rows))
    print()
    # protocol sample for A
    _, pA = read_csv(os.path.join(EP, 'A_corridor', 'vpA_evac_prot.csv'))
    print('## Protocol A samples (t, seg, N, D, V, q)')
    for r in pA:
        if len(r) == 11 and r[1] == 'SEG' and abs(float(r[0]) - round(float(r[0]))) < 1e-6 and int(round(float(r[0]))) in (0, 10, 20, 30, 40, 50) and int(round(float(r[0]))) > 0:
            print(r[0], r[2], r[3], r[4], r[5], r[6])
