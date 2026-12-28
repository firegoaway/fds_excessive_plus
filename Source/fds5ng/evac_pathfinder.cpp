// evac_pathfinder.cpp -- automatic evacuation graph builder for FDS EXCESSIVE+ (EVAC+)
// Queue 1 (R29z9a): one walkable surface of one evacuation mesh.
//
// Deterministic: fixed traversal order, ties resolved by lower cell index,
// no clock, no random numbers, no file I/O.  STL is used internally only;
// no exceptions and no heap objects cross the C boundary.
//
// Pipeline:
//   1. passability raster -> squared Euclidean distance transform (Felzenszwalb)
//   2. skeleton = asymmetric local maxima of the distance map (the lower/left
//      cell of a plateau wins, so 2-cell corridors become one line)
//      + saddle bridges + component stitching through walkable cells
//   3. skeleton graph (nodes = cells of degree != 2), dead-end pruning
//   4. exits and sources attached by straight feeders (walkability sampled)
//   5. edges -> straight segments planned as cell ranges (DOOR runs cut out first,
//      short straight ranges merged into their straightest neighbour, segments
//      created last so no orphan remains); junction = union of adjacent edge-end
//      cells, gate ring for 3+ ends or any node with a direct exit, direct link
//      for 2 ends; short "ear" pieces with both ends in one node are dropped
//   6. NEXT connectivity, BFS reachability validation, deterministic ordering

#include "evac_pathfinder.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>

#ifdef EVPF_DEBUG
#include <cstdio>
#define DBG(...) std::fprintf(stderr, __VA_ARGS__)
#else
#define DBG(...) ((void)0)
#endif

namespace {

constexpr double EPS_W = 1e-9;
constexpr long long DINF = 1LL << 40;

struct Cell { int i = 0, j = 0; };

inline long long dof(const std::vector<long long>& D, int nx, int ny, int i, int j) {
    if (i < 0 || i >= nx || j < 0 || j >= ny) return -1;
    return D[(size_t)i + (size_t)j * nx];
}

// 1-D squared distance transform (Felzenszwalb-Huttenlocher, integer arithmetic)
void edt1d(const std::vector<long long>& f, std::vector<long long>& d, int n) {
    d.assign((size_t)n, DINF);
    std::vector<int> v((size_t)n, 0);
    std::vector<long long> z((size_t)n + 1, 0);
    int k = 0;
    v[0] = 0; z[0] = -DINF; z[1] = DINF;
    for (int q = 1; q < n; ++q) {
        long long s;
        while (1) {
            s = ((long long)q * q + f[q] - ((long long)v[k] * v[k] + f[v[k]])) / (2LL * q - 2LL * v[k]);
            if (s <= z[k]) { if (k == 0) break; --k; } else break;
        }
        ++k;
        v[k] = q; z[k] = s; z[k + 1] = DINF;
    }
    for (int q = 0, m = 0; q < n; ++q) {
        while (z[m + 1] < q) ++m;
        long long dd = q - v[m];
        d[q] = dd * dd + f[v[m]];
    }
}

struct Grid {
    int nx = 0, ny = 0;
    double x0 = 0, y0 = 0, dx = 1, dy = 1, z = 0, wq = 0.05, wMin = 0.45, wNorm = 0.7;
    std::vector<unsigned char> pass, sk;
    std::vector<long long> D;
    std::vector<unsigned char> runBoundedX, runBoundedY;
    std::vector<int> runx, runy;

    int idx(int i, int j) const { return i + j * nx; }
    bool in(int i, int j) const { return i >= 0 && i < nx && j >= 0 && j < ny; }
    bool freeAt(int i, int j) const { return in(i, j) && pass[(size_t)idx(i, j)] != 0; }
    bool spine(int i, int j) const { return in(i, j) && sk[(size_t)idx(i, j)] != 0; }
    double cx(int i) const { return x0 + (i + 0.5) * dx; }
    double cy(int j) const { return y0 + (j + 0.5) * dy; }

    // Squared EDT with the grid boundary treated as virtually blocked (a blocked
    // ring is padded around the raster), so open areas get a ridge inside.
    void computeDistance() {
        std::vector<long long> f((size_t)std::max(nx, ny) + 2, 0), d((size_t)std::max(nx, ny) + 2, 0);
        std::vector<long long> tmp((size_t)nx * ny, 0);
        for (int j = 0; j < ny; ++j) {
            f[0] = 0; f[nx + 1] = 0;
            for (int i = 0; i < nx; ++i) f[i + 1] = pass[(size_t)idx(i, j)] ? DINF : 0;
            edt1d(f, d, nx + 2);
            for (int i = 0; i < nx; ++i) tmp[(size_t)idx(i, j)] = d[i + 1];
        }
        D.assign((size_t)nx * ny, 0);
        for (int i = 0; i < nx; ++i) {
            f[0] = 0; f[ny + 1] = 0;
            for (int j = 0; j < ny; ++j) f[j + 1] = tmp[(size_t)idx(i, j)];
            edt1d(f, d, ny + 2);
            for (int j = 0; j < ny; ++j) D[(size_t)idx(i, j)] = d[j + 1];
        }
    }

    void computeRuns() {
        runx.assign((size_t)nx * ny, 0);
        runy.assign((size_t)nx * ny, 0);
        for (int j = 0; j < ny; ++j) {
            int i = 0;
            while (i < nx) {
                if (!freeAt(i, j)) { ++i; continue; }
                int a = i;
                while (i < nx && freeAt(i, j)) ++i;
                for (int t = a; t < i; ++t) runx[(size_t)idx(t, j)] = i - a;
            }
        }
        for (int i = 0; i < nx; ++i) {
            int j = 0;
            while (j < ny) {
                if (!freeAt(i, j)) { ++j; continue; }
                int a = j;
                while (j < ny && freeAt(i, j)) ++j;
                for (int t = a; t < j; ++t) runy[(size_t)idx(i, t)] = j - a;
            }
        }
    }

    // width = the shorter walkable run through the cell (across the corridor),
    // quantised up to wq
    double widthAt(int i, int j) const {
        int rx = runx[(size_t)idx(i, j)], ry = runy[(size_t)idx(i, j)];
        double w = (rx <= ry) ? rx * dx : ry * dy;
        if (w <= EPS_W) w = (rx <= ry) ? dx : dy;
        // a doorway snapped by the mesh to just under the normative width keeps
        // its design width (Order 1140: paths narrower than 0.7 m are not counted)
        if (w >= wMin - EPS_W && w < wNorm - EPS_W) w = wNorm;
        return std::ceil((w - EPS_W) / wq) * wq;
    }

    // runs of equal distance bounded by lower/blocked/outside on both ends
    // sampled walkability of the straight segment between two points (cell centres inclusive)
    bool lineWalkable(double x1, double y1, double x2, double y2) const {
        double len = std::sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1));
        int n = std::max(1, (int)std::ceil(len / std::min(dx, dy) * 4.0));
        for (int t = 0; t <= n; ++t) {
            double u = (double)t / n, px = x1 + u * (x2 - x1), py = y1 + u * (y2 - y1);
            int i = (int)std::floor((px - x0) / dx), j = (int)std::floor((py - y0) / dy);
            if (i < 0 || i >= nx || j < 0 || j >= ny || !pass[(size_t)idx(i, j)]) return false;
        }
        return true;
    }

    void computeRunsBounded() {
        runBoundedX.assign((size_t)nx * ny, 0);
        runBoundedY.assign((size_t)nx * ny, 0);
        auto lower = [&](long long a, long long b) { return b < 0 || b < a; };   // outside (-1) or blocked (0) counts as lower for a > 0
        for (int j = 0; j < ny; ++j) {
            int i = 0;
            while (i < nx) {
                long long d = D[(size_t)idx(i, j)];
                int a = i;
                while (i < nx && D[(size_t)idx(i, j)] == d) ++i;
                bool bl = (a == 0) || lower(d, D[(size_t)idx(a - 1, j)]);
                bool br = (i == nx) || lower(d, D[(size_t)idx(i, j)]);
                if (d > 0 && bl && br) for (int t = a; t < i; ++t) runBoundedX[(size_t)idx(t, j)] = 1;
            }
        }
        for (int i = 0; i < nx; ++i) {
            int j = 0;
            while (j < ny) {
                long long d = D[(size_t)idx(i, j)];
                int a = j;
                while (j < ny && D[(size_t)idx(i, j)] == d) ++j;
                bool bl = (a == 0) || lower(d, D[(size_t)idx(i, a - 1)]);
                bool br = (j == ny) || lower(d, D[(size_t)idx(i, j)]);
                if (d > 0 && bl && br) for (int t = a; t < j; ++t) runBoundedY[(size_t)idx(i, t)] = 1;
            }
        }
    }

    void computeSkeleton() {
        computeRunsBounded();
        sk.assign((size_t)nx * ny, 0);
        for (int j = 0; j < ny; ++j)
            for (int i = 0; i < nx; ++i) {
                if (!freeAt(i, j)) continue;
                long long d = dof(D, nx, ny, i, j);
                // ridge along x: the run of equal D through the cell is bounded by
                // lower values (or blocked cells / boundary) on both ends, and the
                // cell is the asymmetric maximum across (lower/left wins a tie)
                bool xr = d > 0 && runBoundedX[(size_t)idx(i, j)] && d > dof(D, nx, ny, i, j - 1) && d >= dof(D, nx, ny, i, j + 1);
                bool yr = d > 0 && runBoundedY[(size_t)idx(i, j)] && d > dof(D, nx, ny, i - 1, j) && d >= dof(D, nx, ny, i + 1, j);
                if (xr || yr) sk[(size_t)idx(i, j)] = 1;
            }
        for (int pass_no = 0; pass_no < 3; ++pass_no) {   // saddle bridges
            std::vector<unsigned char> add((size_t)nx * ny, 0);
            bool any = false;
            for (int j = 0; j < ny; ++j)
                for (int i = 0; i < nx; ++i) {
                    if (!freeAt(i, j) || sk[(size_t)idx(i, j)]) continue;
                    bool lx = i > 0 && i + 1 < nx && sk[(size_t)idx(i - 1, j)] && sk[(size_t)idx(i + 1, j)];
                    bool ly = j > 0 && j + 1 < ny && sk[(size_t)idx(i, j - 1)] && sk[(size_t)idx(i, j + 1)];
                    if (lx || ly) { add[(size_t)idx(i, j)] = 1; any = true; }
                }
            if (!any) break;
            for (int t = 0; t < nx * ny; ++t) if (add[(size_t)t]) sk[(size_t)t] = 1;
        }
    }

    // Zhang-Suen thinning of the skeleton set itself (1-cell-wide lines,
    // connectivity preserved, fixed scan order, both sub-iterations)
    void thinSkeleton() {
        auto skAt = [&](int i, int j) -> int { return spine(i, j) ? 1 : 0; };
        std::vector<Cell> marks;
        for (int iter = 0; iter < 10000; ++iter) {
            bool changed = false;
            for (int sub = 0; sub < 2; ++sub) {
                marks.clear();
                for (int j = 0; j < ny; ++j)
                    for (int i = 0; i < nx; ++i) {
                        if (!skAt(i, j)) continue;
                        int p2 = skAt(i, j - 1), p3 = skAt(i + 1, j - 1), p4 = skAt(i + 1, j), p5 = skAt(i + 1, j + 1);
                        int p6 = skAt(i, j + 1), p7 = skAt(i - 1, j + 1), p8 = skAt(i - 1, j), p9 = skAt(i - 1, j - 1);
                        int b = p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9;
                        if (b < 2 || b > 6) continue;
                        int seq[9] = {p2, p3, p4, p5, p6, p7, p8, p9, p2};
                        int a = 0;
                        for (int t = 0; t < 8; ++t) if (seq[t] == 0 && seq[t + 1] == 1) ++a;
                        if (a != 1) continue;
                        bool del;
                        if (sub == 0) del = (p2 * p4 * p6 == 0) && (p4 * p6 * p8 == 0);
                        else del = (p2 * p4 * p8 == 0) && (p2 * p6 * p8 == 0);
                        if (del) marks.push_back(Cell{i, j});
                    }
                for (auto& c : marks) { sk[(size_t)idx(c.i, c.j)] = 0; changed = true; }
            }
            if (!changed) break;
        }
    }

    // Remove short spur branches of the ridge (staircase artefacts of the medial
    // axis at fine cells): a path from a degree-1 cell to the first node that is
    // at most maxCells long and keeps no protected cell is deleted.  Iterated.
    void pruneShortSpurs(int maxCells, const std::vector<unsigned char>& protect) {
        auto degAt = [&](int i, int j) { return (spine(i - 1, j) ? 1 : 0) + (spine(i + 1, j) ? 1 : 0) + (spine(i, j - 1) ? 1 : 0) + (spine(i, j + 1) ? 1 : 0); };
        for (int guard = 0; guard < 1000; ++guard) {
            bool changed = false;
            for (int j = 0; j < ny; ++j)
                for (int i = 0; i < nx; ++i) {
                    if (!spine(i, j) || degAt(i, j) != 1) continue;
                    // walk the spur
                    std::vector<Cell> path; int ci = i, cj = j, pi = -1, pj = -1; bool ok = true, prot = false;
                    while (true) {
                        path.push_back(Cell{ci, cj});
                        if (protect.size() == sk.size() && protect[(size_t)idx(ci, cj)]) prot = true;
                        if ((int)path.size() > maxCells + 1) { ok = false; break; }
                        int d = degAt(ci, cj);
                        if (d >= 3) break;            // reached a node: the spur is complete
                        if (d == 0) break;            // isolated cell
                        const int di[4] = {1, -1, 0, 0}, dj[4] = {0, 0, 1, -1};
                        int ni = -1, nj = -1;
                        for (int t = 0; t < 4; ++t) { int ii = ci + di[t], jj = cj + dj[t]; if ((ii != pi || jj != pj) && spine(ii, jj)) { ni = ii; nj = jj; break; } }
                        if (ni < 0) break;
                        pi = ci; pj = cj; ci = ni; cj = nj;
                    }
                    if (!ok || prot) continue;
                    // the last cell (node) stays
                    for (size_t t = 0; t + 1 < path.size(); ++t) sk[(size_t)idx(path[t].i, path[t].j)] = 0;
                    changed = true;
                }
            if (!changed) break;
        }
    }

    // Connect ridge components by straight walkable lines (Bresenham) between
    // the nearest spine cells of different components; deterministic (lowest
    // indices on ties).  Repeated until one component or no connectable pair.
    void stitchComponents() {
        int n = nx * ny;
        std::vector<int> comp((size_t)n, -1), q;
        int ncomp = 0;
        auto label = [&]() {
            std::fill(comp.begin(), comp.end(), -1);
            ncomp = 0;
            for (int s = 0; s < n; ++s) {
                if (!sk[(size_t)s] || comp[(size_t)s] >= 0) continue;
                comp[(size_t)s] = ncomp; q.clear(); q.push_back(s);
                for (size_t h = 0; h < q.size(); ++h) {
                    int c = q[h], i = c % nx, j = c / nx;
                    const int di[4] = {1, -1, 0, 0}, dj[4] = {0, 0, 1, -1};
                    for (int t = 0; t < 4; ++t) {
                        int ii = i + di[t], jj = j + dj[t];
                        if (!spine(ii, jj)) continue;
                        int cc = idx(ii, jj);
                        if (comp[(size_t)cc] < 0) { comp[(size_t)cc] = ncomp; q.push_back(cc); }
                    }
                }
                ++ncomp;
            }
        };
        label();
        DBG("stitch: components before=%d\n", ncomp);
        int guard = 0;
        std::vector<std::pair<int, int>> banned;   // pairs that cannot be joined
        auto isBanned = [&](int a, int b) { for (auto& pr : banned) if ((pr.first == a && pr.second == b) || (pr.first == b && pr.second == a)) return true; return false; };
        while (ncomp > 1 && guard++ < 100000) {
            long long best = -1; int ba = -1, bb = -1;   // score = dist^2 (+ penalty unless axis-aligned)
            for (int j = 0; j < ny; ++j)
                for (int i = 0; i < nx; ++i) {
                    if (!spine(i, j)) continue;
                    int ca = idx(i, j);
                    for (int j2 = 0; j2 < ny; ++j2)
                        for (int i2 = 0; i2 < nx; ++i2) {
                            if (!spine(i2, j2) || comp[(size_t)idx(i2, j2)] == comp[(size_t)ca]) continue;
                            long long dd = (long long)(i - i2) * (i - i2) + (long long)(j - j2) * (j - j2);
                            long long score = dd + ((i == i2 || j == j2) ? 0 : 9);   // straight joins first
                            if (best >= 0 && score >= best) continue;
                            if (isBanned(ca, idx(i2, j2))) continue;
                            if (!lineWalkable(cx(i), cy(j), cx(i2), cy(j2))) continue;
                            best = score; ba = ca; bb = idx(i2, j2);
                        }
                }
            if (ba >= 0 && std::abs(ba % nx - bb % nx) == 1 && std::abs(ba / nx - bb / nx) == 1) {   // diagonal neighbours
                int i0 = ba % nx, j0 = ba / nx, i1 = bb % nx, j1 = bb / nx;
                bool added = false;
                if (freeAt(i1, j0) && !spine(i1, j0)) { sk[(size_t)idx(i1, j0)] = 1; added = true; }
                else if (freeAt(i0, j1) && !spine(i0, j1)) { sk[(size_t)idx(i0, j1)] = 1; added = true; }
                if (!added) { banned.push_back({ba, bb}); continue; }
                label();
                continue;
            }
            if (ba < 0) { DBG("stitch: no connectable pair, spine cells=%d, lw test (0,0)-(1,1)=%d\n", (int)std::count(sk.begin(), sk.end(), (unsigned char)1), (int)lineWalkable(cx(0), cy(0), cx(1), cy(1))); break; }
            int i0 = ba % nx, j0 = ba / nx, i1 = bb % nx, j1 = bb / nx;
            int di = std::abs(i1 - i0), dj = std::abs(j1 - j0), si = i0 < i1 ? 1 : -1, sj = j0 < j1 ? 1 : -1;
            int err = di - dj, ci = i0, cj = j0;
            int ncompBefore = ncomp;
            while (true) {
                sk[(size_t)idx(ci, cj)] = 1;
                if (ci == i1 && cj == j1) break;
                int e2 = 2 * err;
                int pi = ci, pj = cj;
                if (e2 > -dj) { err -= dj; ci += si; }
                if (e2 < di) { err += di; cj += sj; }
                // R32b: a diagonal step is bridged by a walkable orthogonal cell so the
                // joined line is 4-connected (the component labelling is 4-connected)
                if (ci != pi && cj != pj) {
                    bool viaI = freeAt(ci, pj), viaJ = freeAt(pi, cj);
                    if (viaI && (!viaJ || D[(size_t)idx(ci, pj)] >= D[(size_t)idx(pi, cj)])) sk[(size_t)idx(ci, pj)] = 1;
                    else if (viaJ) sk[(size_t)idx(pi, cj)] = 1;
                }
            }
            label();
            // R32b: progress guarantee - a join that merged nothing is banned, otherwise
            // the same pair is selected again forever (real-plan rasters with many
            // components used to hang here)
            if (ncomp >= ncompBefore) { banned.push_back({ba, bb}); continue; }
        }
        DBG("stitch: components after=%d\n", ncomp);
    }

};

struct Seg {
    double x1 = 0, y1 = 0, x2 = 0, y2 = 0, w = 1;
    int kind = EVPF_KIND_HORIZONTAL;
    int next1 = 0, next2 = 0;   // temp ids >0, exit -k, none 0
    int order = 0;
    bool dead = false;          // dropped by the junction step (not emitted, never referenced)
    double len() const { return std::sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1)); }
};

struct EdgeC {
    std::vector<Cell> cells;
    bool hasSource = false, alive = true, hasExit = false;
    bool deadEndA = false, deadEndB = false;
    bool cycle = false;                 // closed ring without nodes
};

struct Builder {
    Grid g;
    double doorW = 2.4, doorL = 1.0, minLen = 1.0;
    int n_src = 0, n_exit = 0;
    const double* src_rect = nullptr;
    const double* exit_xy = nullptr;
    std::vector<Seg> segs;
    std::vector<EdgeC> edges;
    int order_counter = 0;

    int newSeg(const Seg& s) {
        Seg c = s;
        c.order = order_counter++;
        segs.push_back(c);
        return (int)segs.size();
    }
    int deg(int i, int j) const {
        int d = 0;
        const int di[4] = {1, -1, 0, 0}, dj[4] = {0, 0, 1, -1};
        for (int t = 0; t < 4; ++t) if (g.spine(i + di[t], j + dj[t])) ++d;
        return d;
    }

    std::vector<unsigned char> forced;   // cells that must become nodes (exit/source attach)
    void buildEdges() {
        int n = g.nx * g.ny;
        std::vector<unsigned char> isNode((size_t)n, 0), used((size_t)n, 0);
        for (int j = 0; j < g.ny; ++j)
            for (int i = 0; i < g.nx; ++i)
                if (g.sk[(size_t)g.idx(i, j)] && (deg(i, j) != 2 || (forced.size() == g.sk.size() && forced[(size_t)g.idx(i, j)]))) isNode[(size_t)g.idx(i, j)] = 1;
        if (g.nx <= 60 && g.ny <= 40) {   // ASCII map of nodes: 'N' node, 'o' spine, '.' free, '#' blocked
            for (int j = g.ny - 1; j >= 0; --j) { std::string row; for (int i = 0; i < g.nx; ++i) row += isNode[(size_t)g.idx(i, j)] ? 'N' : (g.sk[(size_t)g.idx(i, j)] ? 'o' : (g.pass[(size_t)g.idx(i, j)] ? '.' : '#')); DBG("%s" "\n", row.c_str()); }
        }
        const int di[4] = {1, -1, 0, 0}, dj[4] = {0, 0, 1, -1};
        for (int j = 0; j < g.ny; ++j)
            for (int i = 0; i < g.nx; ++i) {
                int c0 = g.idx(i, j);
                if (!g.sk[(size_t)c0] || used[(size_t)c0] || !isNode[(size_t)c0]) continue;
                for (int t = 0; t < 4; ++t) {
                    int ii = i + di[t], jj = j + dj[t];
                    if (!g.spine(ii, jj) || used[(size_t)g.idx(ii, jj)]) continue;
                    // R32b: an edge between two adjacent nodes is built once - towards a node
                    // that is not processed yet (the other end is no longer consumed as an end)
                    if (isNode[(size_t)g.idx(ii, jj)] && used[(size_t)g.idx(ii, jj)]) continue;
                    EdgeC e;
                    e.cells.push_back(Cell{i, j});
                    int pi = i, pj = j, ci = ii, cj = jj;
                    used[(size_t)g.idx(ii, jj)] = 1;
                    e.cells.push_back(Cell{ci, cj});
                    while (!isNode[(size_t)g.idx(ci, cj)]) {
                        int ni = -1, nj = -1;
                        for (int t2 = 0; t2 < 4; ++t2) {
                            int xi = ci + di[t2], xj = cj + dj[t2];
                            // R32b: cells already consumed are skipped, otherwise the walk
                            // spins forever in a skeleton cycle around a room
                            if (!g.spine(xi, xj) || used[(size_t)g.idx(xi, xj)] || (xi == pi && xj == pj)) continue;
                            ni = xi; nj = xj; break;
                        }
                        if (ni < 0) break;
                        pi = ci; pj = cj; ci = ni; cj = nj;
                        // R32b: a node reached as the end of an edge is not consumed - it must
                        // still start its own remaining edges, otherwise its other chains are
                        // orphaned and swallowed by the cycle pass below (broken junctions)
                        if (!isNode[(size_t)g.idx(ci, cj)]) used[(size_t)g.idx(ci, cj)] = 1;
                        e.cells.push_back(Cell{ci, cj});
                    }
                    edges.push_back(e);
                }
                used[(size_t)c0] = 1;   // the start node is consumed after all its edges
            }
        for (int j = 0; j < g.ny; ++j)          // chains and cycles without a node at the start
            for (int i = 0; i < g.nx; ++i) {
                int c0 = g.idx(i, j);
                if (!g.sk[(size_t)c0] || used[(size_t)c0] || deg(i, j) != 2) continue;
                EdgeC e;
                e.cells.push_back(Cell{i, j});
                int pi = -1, pj = -1, ci = i, cj = j;
                used[(size_t)c0] = 1;
                bool closed = false, hitNode = false;
                while (true) {
                    int ni = -1, nj = -1;
                    for (int t2 = 0; t2 < 4; ++t2) {
                        int xi = ci + di[t2], xj = cj + dj[t2];
                        // R32b: consumed cells are skipped and the walk stops at a node - a chain
                        // must not be carried through junction cells (its end belongs to the node)
                        if (!g.spine(xi, xj) || used[(size_t)g.idx(xi, xj)] || (xi == pi && xj == pj)) continue;
                        ni = xi; nj = xj; break;
                    }
                    if (ni < 0) break;
                    pi = ci; pj = cj; ci = ni; cj = nj;
                    if (g.idx(ci, cj) == c0) { closed = true; break; }
                    if (isNode[(size_t)g.idx(ci, cj)]) { hitNode = true; e.cells.push_back(Cell{ci, cj}); break; }
                    used[(size_t)g.idx(ci, cj)] = 1;
                    e.cells.push_back(Cell{ci, cj});
                }
                // a closed loop is a cycle; a chain that ends at a node or at a dead end is an
                // ordinary edge (the junction pass wires or prunes it)
                if (closed || hitNode) { e.cycle = closed; edges.push_back(e); }
            }
    }

    void markSources() {
        for (auto& e : edges) {
            e.hasSource = false;
            for (size_t t = 0; t < e.cells.size() && !e.hasSource; ++t) {
                double x = g.cx(e.cells[t].i), y = g.cy(e.cells[t].j);
                for (int s = 0; s < n_src; ++s) {
                    if (x > src_rect[4 * s] - EPS_W && x < src_rect[4 * s + 1] + EPS_W &&
                        y > src_rect[4 * s + 2] - EPS_W && y < src_rect[4 * s + 3] + EPS_W) { e.hasSource = true; break; }
                }
            }
        }
    }

    bool lineWalkable(double ax, double ay, double bx, double by) const {
        double tx = bx - ax, ty = by - ay, tl = std::sqrt(tx * tx + ty * ty);
        if (tl <= EPS_W) return true;
        double step = 0.25 * std::min(g.dx, g.dy);
        for (double s = step; s < tl - EPS_W; s += step) {
            double px = ax + tx * s / tl, py = ay + ty * s / tl;
            if (!g.freeAt((int)std::floor((px - g.x0) / g.dx), (int)std::floor((py - g.y0) / g.dy))) return false;
        }
        return true;
    }

    void markDeadEnds() {
        for (auto& e : edges) {
            if (!e.alive) continue;
            Cell a = e.cells.front(), b = e.cells.back();
            e.deadEndA = !(a.i == b.i && a.j == b.j) && deg(a.i, a.j) == 1;
            e.deadEndB = !(a.i == b.i && a.j == b.j) && deg(b.i, b.j) == 1;
        }
    }

    // iterative pruning of dead-end edges without sources (fixed order)
    void pruneLeaves() {
        bool changed = true;
        int guard = 0;
        while (changed && guard++ < 10000) {
            changed = false;
            std::vector<int> cnt((size_t)g.nx * g.ny, 0);
            for (auto& e : edges) {
                if (!e.alive) continue;
                ++cnt[(size_t)g.idx(e.cells.front().i, e.cells.front().j)];
                ++cnt[(size_t)g.idx(e.cells.back().i, e.cells.back().j)];
            }
            for (auto& e : edges) {
                if (!e.alive || e.hasSource || e.hasExit) continue;
                int da = cnt[(size_t)g.idx(e.cells.front().i, e.cells.front().j)];
                int db = cnt[(size_t)g.idx(e.cells.back().i, e.cells.back().j)];
                bool leafA = e.deadEndA && da == 1, leafB = e.deadEndB && db == 1;
                if ((leafA && db >= 2) || (leafB && da >= 2) || (leafA && leafB)) { e.alive = false; changed = true; }
            }
        }
    }
};

}  // namespace

// ---------------------------------------------------------------------------
extern "C" int evpf_build_graph(
    int nx, int ny, double x0, double y0, double dx, double dy, double z_floor,
    const unsigned char* pass,
    int n_src, const double* src_rect,
    int n_exit, const double* exit_xy,
    double door_max_width, double door_max_len, double min_seg_len, double width_quantum,
    double path_min_width, double width_tolerance,
    int max_seg, int* n_seg,
    double* seg, int* next1, int* next2, int* src_entry,
    int* diag_code, int* diag_index, double* diag_xy) {
    try {
        if (n_seg) *n_seg = 0;
        if (diag_code) *diag_code = EVPF_OK;
        if (diag_index) *diag_index = 0;
        if (diag_xy) { diag_xy[0] = 0.0; diag_xy[1] = 0.0; }
        if (!n_seg || nx < 2 || ny < 2 || !(dx > 0) || !(dy > 0) || !pass || n_src < 0 || n_exit < 1 ||
            (n_src > 0 && !src_rect) || !exit_xy || !(door_max_width > 0) || !(door_max_len > 0) ||
            !(min_seg_len > 0) || !(width_quantum > 0) || !(path_min_width > 0) || !(width_tolerance >= 0) || !(width_tolerance < path_min_width)) {
            if (diag_code) *diag_code = EVPF_ERR_BAD_ARGS;
            return EVPF_ERR_BAD_ARGS;
        }

        Grid g;
        g.nx = nx; g.ny = ny; g.x0 = x0; g.y0 = y0; g.dx = dx; g.dy = dy; g.z = z_floor; g.wq = width_quantum;
        g.wMin = path_min_width - width_tolerance; g.wNorm = path_min_width;
        g.pass.assign(pass, pass + (size_t)nx * ny);
        long long nfree = 0;
        for (int t = 0; t < nx * ny; ++t) if (g.pass[(size_t)t]) ++nfree;
        if (nfree == 0) {
            if (diag_code) *diag_code = EVPF_ERR_NO_WALKABLE;
            return EVPF_ERR_NO_WALKABLE;
        }
        // passages narrower than (normative width - tolerance) are not paths: the
        // obstacles on both sides are treated as one (Order 1140 tolerance rule)
        g.computeRuns();
        for (int j = 0; j < ny; ++j)
            for (int i = 0; i < nx; ++i) {
                if (!g.pass[(size_t)g.idx(i, j)]) continue;
                double aw = std::min(g.runx[(size_t)g.idx(i, j)] * dx, g.runy[(size_t)g.idx(i, j)] * dy);
                if (aw < g.wMin - EPS_W) g.pass[(size_t)g.idx(i, j)] = 0;
            }
        nfree = 0;
        for (int t = 0; t < nx * ny; ++t) if (g.pass[(size_t)t]) ++nfree;
        if (nfree == 0) {
            if (diag_code) *diag_code = EVPF_ERR_NO_WALKABLE;
            return EVPF_ERR_NO_WALKABLE;
        }
        g.computeDistance();
        g.computeRuns();
        g.computeSkeleton();
        // (Zhang-Suen thinning of the ridge set is intentionally not used: it erodes
        //  thin ridge structures in rooms; dead-end pruning removes spur branches)
        g.stitchComponents();
        {   // short spurs of the ridge go before anything attaches to them
            std::vector<unsigned char> protect((size_t)nx * ny, 0);
            int maxCells = std::max(2, (int)std::ceil(min_seg_len / std::min(dx, dy)));
            g.pruneShortSpurs(maxCells, protect);
        }
        {   // drop isolated cells (no spine neighbour): they can carry no edge
            for (int j = 0; j < g.ny; ++j)
                for (int i = 0; i < g.nx; ++i) {
                    if (!g.spine(i, j)) continue;
                    if (!g.spine(i - 1, j) && !g.spine(i + 1, j) && !g.spine(i, j - 1) && !g.spine(i, j + 1)) g.sk[(size_t)g.idx(i, j)] = 0;
                }
        }

        Builder B;
        B.g = g;
        B.doorW = door_max_width; B.doorL = door_max_len; B.minLen = min_seg_len;
        B.n_src = n_src; B.n_exit = n_exit; B.src_rect = src_rect; B.exit_xy = exit_xy;
        { int nsk = 0; for (auto v : g.sk) nsk += v; DBG("skel cells=%d\n", nsk); }
        if (nx <= 60 && ny <= 40 && dx < 0.5) {   // distance map rows (debug)
            for (int j = ny - 1; j >= 0; --j) { std::string row; for (int i = 0; i < nx; ++i) { long long v = g.D[(size_t)g.idx(i, j)]; row += (v >= 100 ? "  #" : (v >= 10 ? " " + std::to_string(v) : "  " + std::to_string(v))); } DBG("%s\n", row.c_str()); }
        }
        if (nx <= 60 && ny <= 40) {   // ASCII map: '#' blocked, '.' free, 'o' skeleton
            for (int j = ny - 1; j >= 0; --j) { std::string row; for (int i = 0; i < nx; ++i) row += g.spine(i, j) ? 'o' : (g.pass[(size_t)g.idx(i, j)] ? '.' : '#'); DBG("%s" "\n", row.c_str()); }
        }

        auto fail = [&](int code, int idx, double x, double y) {
            if (diag_code) *diag_code = code;
            if (diag_index) *diag_index = idx;
            if (diag_xy) { diag_xy[0] = x; diag_xy[1] = y; }
            return code;
        };

        // Attach cells of exits and sources are forced nodes: the edges split there,
        // so every exit and every source joins the graph at an edge end (never mid-chain).
        std::vector<int> exitCell(n_exit, -1);
        std::vector<int> srcEntryCell(n_src, -1), srcFeeder(n_src, 0);
        B.forced.assign((size_t)nx * ny, 0);
        for (int xk = 0; xk < n_exit; ++xk) {
            double ex = exit_xy[2 * xk], ey = exit_xy[2 * xk + 1], best = 1e18;
            int cc = -1;
            for (int j = 0; j < ny; ++j)
                for (int i = 0; i < nx; ++i) {
                    if (!g.spine(i, j)) continue;
                    double ddx = g.cx(i) - ex, ddy = g.cy(j) - ey, dd = ddx * ddx + ddy * ddy;
                    if (dd >= best - 1e-12 || !B.lineWalkable(ex, ey, g.cx(i), g.cy(j))) continue;
                    best = dd; cc = g.idx(i, j);
                }
            DBG("exit %d: attach cell=%d dist=%.3f\n", xk, cc, std::sqrt(best));
            if (cc < 0) return fail(EVPF_ERR_EXIT_UNREACHABLE, xk + 1, ex, ey);
            exitCell[xk] = cc; B.forced[(size_t)cc] = 1;
        }
        for (int s = 0; s < n_src; ++s) {
            double x1 = src_rect[4 * s], x2 = src_rect[4 * s + 1], y1 = src_rect[4 * s + 2], y2 = src_rect[4 * s + 3];
            for (int j = 0; j < ny && srcEntryCell[s] < 0; ++j)
                for (int i = 0; i < nx; ++i) {
                    if (!g.spine(i, j)) continue;
                    double x = g.cx(i), y = g.cy(j);
                    if (x > x1 - EPS_W && x < x2 + EPS_W && y > y1 - EPS_W && y < y2 + EPS_W) { srcEntryCell[s] = g.idx(i, j); break; }
                }
            if (srcEntryCell[s] >= 0) { B.forced[(size_t)srcEntryCell[s]] = 1; continue; }
            double cxr = 0.5 * (x1 + x2), cyr = 0.5 * (y1 + y2), bestd = 1e18;
            int cc = -1;
            for (int j = 0; j < ny; ++j)
                for (int i = 0; i < nx; ++i) {
                    if (!g.spine(i, j)) continue;
                    double ddx = g.cx(i) - cxr, ddy = g.cy(j) - cyr, dd = ddx * ddx + ddy * ddy;
                    if (dd >= bestd - 1e-12 || !B.lineWalkable(cxr, cyr, g.cx(i), g.cy(j))) continue;
                    bestd = dd; cc = g.idx(i, j);
                }
            if (cc < 0) return fail(EVPF_ERR_SOURCE_NOT_COVERED, s + 1, cxr, cyr);
            srcEntryCell[s] = cc; B.forced[(size_t)cc] = 1;
        }

        B.buildEdges();
        {   // spine cells that belong to no edge (dangling stubs) cannot carry segments
            std::vector<unsigned char> inEdge((size_t)nx * ny, 0);
            for (auto& e : B.edges) for (auto& c : e.cells) inEdge[(size_t)g.idx(c.i, c.j)] = 1;
            for (int t = 0; t < nx * ny; ++t) if (g.sk[(size_t)t] && !inEdge[(size_t)t]) g.sk[(size_t)t] = 0;
        }
        B.markSources();
        DBG("edges=%d alive=%d\n", (int)B.edges.size(), (int)std::count_if(B.edges.begin(), B.edges.end(), [](const EdgeC& e){return e.alive;}));
        for (auto& e : B.edges) { DBG("  edge cells=%d (%d,%d)->(%d,%d) deg %d/%d\n", (int)e.cells.size(), e.cells.front().i, e.cells.front().j, e.cells.back().i, e.cells.back().j, B.deg(e.cells.front().i, e.cells.front().j), B.deg(e.cells.back().i, e.cells.back().j));
            if (e.cells.size() > 20) { DBG("   cells:"); for (auto& c : e.cells) DBG(" %d,%d", c.i, c.j); DBG("\n"); } }

        // --- exits: owner edge / end, feeder when the exit point is off the skeleton ------
        std::vector<int> exitAtA(B.edges.size(), 0), exitAtB(B.edges.size(), 0), exitFeeder(n_exit, 0), exitEdgeOf(n_exit, -1), exitSide(n_exit, 0);
        for (int xk = 0; xk < n_exit; ++xk) {
            double ex = exit_xy[2 * xk], ey = exit_xy[2 * xk + 1];
            // the exit joins the NODE at its attach cell: every edge ending there is
            // protected (the node stays alive), the first alive edge is the owner
            int cc = exitCell[xk], owner = -1, endno = 0;
            for (size_t t = 0; t < B.edges.size(); ++t) {
                if (!B.edges[t].alive) continue;
                int side = 0;
                if (g.idx(B.edges[t].cells.front().i, B.edges[t].cells.front().j) == cc) side = 1;
                else if (g.idx(B.edges[t].cells.back().i, B.edges[t].cells.back().j) == cc) side = 2;
                if (!side) continue;
                if (side == 1) { exitAtA[t] = xk + 1; B.edges[t].deadEndA = false; }
                else { exitAtB[t] = xk + 1; B.edges[t].deadEndB = false; }
                B.edges[t].hasExit = true;
                if (owner < 0) { owner = (int)t; endno = side; }
            }
            if (owner < 0) {   // the attach cell carries no edge (isolated stub): nearest edge cell
                double best = 1e18; int cc2 = -1;
                for (size_t t = 0; t < B.edges.size(); ++t) {
                    if (!B.edges[t].alive) continue;
                    for (auto& c : B.edges[t].cells) {
                        double ddx = g.cx(c.i) - ex, ddy = g.cy(c.j) - ey, dd = ddx * ddx + ddy * ddy;
                        if (dd >= best - 1e-12 || !B.lineWalkable(ex, ey, g.cx(c.i), g.cy(c.j))) continue;
                        best = dd; cc2 = g.idx(c.i, c.j);
                    }
                }
                if (cc2 < 0) return fail(EVPF_ERR_EXIT_UNREACHABLE, xk + 1, ex, ey);
                cc = cc2; exitCell[xk] = cc2;
                for (size_t t = 0; t < B.edges.size(); ++t) {
                    if (!B.edges[t].alive) continue;
                    if (g.idx(B.edges[t].cells.front().i, B.edges[t].cells.front().j) == cc) { owner = (int)t; endno = 1; exitAtA[t] = xk + 1; B.edges[t].deadEndA = false; }
                    else if (g.idx(B.edges[t].cells.back().i, B.edges[t].cells.back().j) == cc) { owner = (int)t; endno = 2; exitAtB[t] = xk + 1; B.edges[t].deadEndB = false; }
                    B.edges[t].hasExit = true;
                }
                if (owner < 0) {   // mid-edge attach: the feeder joins through the node step
                    owner = 0;
                    for (size_t t = 0; t < B.edges.size(); ++t)
                        for (auto& c : B.edges[t].cells) if (B.edges[t].alive && g.idx(c.i, c.j) == cc) { owner = (int)t; endno = 0; }
                }
                DBG("exit %d: re-attached to cell %d (endno %d)\n", xk, cc, endno);
            }
            int ci = cc % nx, cj = cc / nx;
            double tl = std::sqrt((g.cx(ci) - ex) * (g.cx(ci) - ex) + (g.cy(cj) - ey) * (g.cy(cj) - ey));
            exitEdgeOf[xk] = owner; exitSide[xk] = endno;
            if (tl > EPS_W) {
                Seg fs;
                fs.x1 = g.cx(ci); fs.y1 = g.cy(cj); fs.x2 = ex; fs.y2 = ey;   // node side -> exit point
                fs.w = g.widthAt(ci, cj);
                exitFeeder[xk] = B.newSeg(fs);
                B.segs[(size_t)exitFeeder[xk] - 1].next1 = -(xk + 1);
            }
        }
        // --- sources: feeder from the rectangle centre to its attach cell ------------------
        for (int s = 0; s < n_src; ++s) {
            double x1 = src_rect[4 * s], x2 = src_rect[4 * s + 1], y1 = src_rect[4 * s + 2], y2 = src_rect[4 * s + 3];
            double cxr = 0.5 * (x1 + x2), cyr = 0.5 * (y1 + y2);
            bool inEdge = false;
            for (size_t t = 0; t < B.edges.size() && !inEdge; ++t)
                for (auto& c : B.edges[t].cells) if (B.edges[t].alive && g.idx(c.i, c.j) == srcEntryCell[s]) { inEdge = true; break; }
            if (!inEdge) {   // the chosen cell carries no edge: feeder to the nearest edge cell
                double best = 1e18; int cc2 = -1;
                for (size_t t = 0; t < B.edges.size(); ++t) {
                    if (!B.edges[t].alive) continue;
                    for (auto& c : B.edges[t].cells) {
                        double ddx = g.cx(c.i) - cxr, ddy = g.cy(c.j) - cyr, dd = ddx * ddx + ddy * ddy;
                        if (dd >= best - 1e-12 || !B.lineWalkable(cxr, cyr, g.cx(c.i), g.cy(c.j))) continue;
                        best = dd; cc2 = g.idx(c.i, c.j);
                    }
                }
                if (cc2 < 0) return fail(EVPF_ERR_SOURCE_NOT_COVERED, s + 1, cxr, cyr);
                srcEntryCell[s] = cc2;
                DBG("src %d: re-attached to cell %d\n", s, cc2);
            }
            int cc = srcEntryCell[s];
            int ci = cc % nx, cj = cc / nx;
            double tl = std::sqrt((g.cx(ci) - cxr) * (g.cx(ci) - cxr) + (g.cy(cj) - cyr) * (g.cy(cj) - cyr));
            bool inside = g.cx(ci) > x1 - EPS_W && g.cx(ci) < x2 + EPS_W && g.cy(cj) > y1 - EPS_W && g.cy(cj) < y2 + EPS_W;
            if ((inside && inEdge) || tl <= EPS_W) continue;
            Seg fs;
            fs.x1 = cxr; fs.y1 = cyr; fs.x2 = g.cx(ci); fs.y2 = g.cy(cj);
            fs.w = g.widthAt(ci, cj);
            srcFeeder[s] = B.newSeg(fs);
        }

        // --- dead ends --------------------------------------------------------------------
        B.markDeadEnds();
        // an exit attached to an end cell makes it a live end: undo for those edges
        for (size_t t = 0; t < B.edges.size(); ++t) {
            if (exitAtA[t] > 0) B.edges[t].deadEndA = false;
            if (exitAtB[t] > 0) B.edges[t].deadEndB = false;
        }
        B.pruneLeaves();
        for (int xk = 0; xk < n_exit; ++xk) {
            int cc = exitCell[xk]; bool aliveNode = false;
            for (size_t t = 0; t < B.edges.size() && !aliveNode; ++t)
                aliveNode = B.edges[t].alive && (g.idx(B.edges[t].cells.front().i, B.edges[t].cells.front().j) == cc || g.idx(B.edges[t].cells.back().i, B.edges[t].cells.back().j) == cc);
            if (!aliveNode) { DBG("pruned exit node\n"); return fail(EVPF_ERR_EXIT_UNREACHABLE, xk + 1, exit_xy[2 * xk], exit_xy[2 * xk + 1]); }
            if (!B.edges[(size_t)exitEdgeOf[xk]].alive) {   // re-own to an alive edge at the node
                for (size_t t = 0; t < B.edges.size(); ++t) {
                    if (!B.edges[t].alive) continue;
                    if (g.idx(B.edges[t].cells.front().i, B.edges[t].cells.front().j) == cc) { exitEdgeOf[xk] = (int)t; exitSide[xk] = 1; break; }
                    if (g.idx(B.edges[t].cells.back().i, B.edges[t].cells.back().j) == cc) { exitEdgeOf[xk] = (int)t; exitSide[xk] = 2; break; }
                }
            }
        }

        // --- edges -> segments (straight pieces, DOOR constrictions) --------------------
        // Pieces are planned as cell ranges first.  DOOR runs are cut out of the edge
        // before the straightness split (a doorway is recognised wherever it lies),
        // short straight ranges are merged into their straightest non-DOOR neighbour,
        // and only then segments are created -- so every segment belongs to a chain
        // and no orphan with next=(0,0) can survive (the former post-hoc merge left
        // erased pieces in the segment list and corrupted extended end points).
        struct Range { int a, b; bool door; };
        std::vector<std::vector<int>> edgePieces(B.edges.size());
        for (size_t t = 0; t < B.edges.size(); ++t) {
            if (!B.edges[t].alive) continue;
            const EdgeC& e = B.edges[t];
            const int nc = (int)e.cells.size();
            auto cellx = [&](int q) { return g.cx(e.cells[q].i); };
            auto celly = [&](int q) { return g.cy(e.cells[q].j); };
            auto chordDev = [&](int a, int q, int b) {   // distance of cell q from the chord a..b
                double vx = cellx(b) - cellx(a), vy = celly(b) - celly(a), vv = vx * vx + vy * vy;
                double px = cellx(q) - cellx(a), py = celly(q) - celly(a);
                if (vv <= EPS_W) return std::sqrt(px * px + py * py);
                double u = (px * vx + py * vy) / vv;
                double ddx = px - u * vx, ddy = py - u * vy;
                return std::sqrt(ddx * ddx + ddy * ddy);
            };
            auto maxDev = [&](int a, int b) { double m = 0; for (int q = a; q <= b; ++q) m = std::max(m, chordDev(a, q, b)); return m; };
            // split points by straightness within [lo, hi]: a piece stays while every
            // cell centre lies within tol of the chord (a staircase diagonal is one piece)
            auto splitStraight = [&](int lo, int hi) {
                std::vector<int> pts{lo};
                double tol2 = 0.75 * std::min(g.dx, g.dy); tol2 *= tol2;
                int a = lo;
                while (a < hi) {
                    int b = a + 1;
                    while (b + 1 <= hi) {
                        bool ok = true;
                        for (int q = a; q <= b + 1; ++q) {
                            double ax = cellx(a), ay = celly(a), bx = cellx(b + 1), by = celly(b + 1);
                            double vx = bx - ax, vy = by - ay, vv = vx * vx + vy * vy;
                            double px = cellx(q), py = celly(q);
                            double u = (vv <= EPS_W) ? 0.0 : ((px - ax) * vx + (py - ay) * vy) / vv;
                            double ddx = px - (ax + u * vx), ddy = py - (ay + u * vy);
                            if (ddx * ddx + ddy * ddy > tol2 || u < -1e-9 || u > 1 + 1e-9) { ok = false; break; }
                        }
                        if (!ok) break;
                        ++b;
                    }
                    pts.push_back(b);
                    a = b;
                }
                if (pts.back() != hi) pts.push_back(hi);
                return pts;
            };
            std::vector<unsigned char> isDoor((size_t)nc, 0);
            for (int c = 0; c < nc; ++c)
                if (g.widthAt(e.cells[c].i, e.cells[c].j) <= B.doorW + EPS_W) isDoor[(size_t)c] = 1;
            std::vector<std::pair<int, int>> doorRuns;   // [a, b] inclusive
            for (int c = 0; c < nc;) {
                if (!isDoor[(size_t)c]) { ++c; continue; }
                int a = c;
                while (c < nc && isDoor[(size_t)c]) ++c;
                int b = c - 1;
                double runlen = (b - a) * (e.cells[a].j == e.cells[b].j ? g.dx : g.dy);
                if (runlen > B.doorL + EPS_W) continue;
                // a doorway is a constriction: a cell next to the run must be wider than
                // the run.  A short piece inside a uniformly narrow corridor (every cell
                // of a 2 m corridor is below doorW) is not a doorway.
                double wr = 1e18;
                for (int q = a; q <= b; ++q) wr = std::min(wr, g.widthAt(e.cells[q].i, e.cells[q].j));
                bool widerBefore = a > 0 && g.widthAt(e.cells[a - 1].i, e.cells[a - 1].j) > wr + EPS_W;
                bool widerAfter = b < nc - 1 && g.widthAt(e.cells[b + 1].i, e.cells[b + 1].j) > wr + EPS_W;
                if (widerBefore || widerAfter) doorRuns.push_back({a, b});
            }
            // ranges: straight regions between the door runs, doors shared with both neighbours
            std::vector<Range> rs;
            int cur = 0;
            auto pushStraight = [&](int lo, int hi) {
                if (hi <= lo) return;                     // zero-length straight range: nothing to carry
                std::vector<int> pts = splitStraight(lo, hi);
                for (size_t r = 1; r < pts.size(); ++r) rs.push_back({pts[r - 1], pts[r], false});
            };
            for (auto& dr : doorRuns) {
                if (dr.first < cur) continue;             // overlapping run (cannot happen, kept for safety)
                pushStraight(cur, dr.first);
                rs.push_back({dr.first, dr.second, true});
                cur = dr.second;
            }
            pushStraight(cur, nc - 1);
            if (rs.empty()) rs.push_back({0, nc - 1, false});
            // merge short straight ranges into the straightest straight neighbour
            // (tie -> the next one); a short range between two doors stays as is
            for (bool changed = true; changed;) {
                changed = false;
                for (size_t k = 0; k < rs.size(); ++k) {
                    if (rs[k].door) continue;
                    double lk = std::hypot(cellx(rs[k].b) - cellx(rs[k].a), celly(rs[k].b) - celly(rs[k].a));
                    if (lk >= B.minLen - EPS_W) continue;
                    int prev = (k > 0 && !rs[k - 1].door) ? (int)k - 1 : -1;
                    int next = (k + 1 < rs.size() && !rs[k + 1].door) ? (int)k + 1 : -1;
                    if (prev < 0 && next < 0) continue;
                    int choice;
                    if (prev >= 0 && next >= 0) {
                        double dp = maxDev(rs[(size_t)prev].a, rs[k].b), dn = maxDev(rs[k].a, rs[(size_t)next].b);
                        choice = (dn < dp - 1e-12) ? next : prev;
                    } else choice = (prev >= 0) ? prev : next;
                    if (choice == prev) rs[(size_t)prev].b = rs[k].b; else rs[(size_t)next].a = rs[k].a;
                    rs.erase(rs.begin() + (long)k);
                    changed = true;
                    break;
                }
            }
            for (auto& r : rs) {
                Seg sgm;
                if (r.door) {
                    sgm.x1 = sgm.x2 = 0.5 * (cellx(r.a) + cellx(r.b));
                    sgm.y1 = sgm.y2 = 0.5 * (celly(r.a) + celly(r.b));
                    sgm.kind = EVPF_KIND_DOOR;
                } else {
                    sgm.x1 = cellx(r.a); sgm.y1 = celly(r.a);
                    sgm.x2 = cellx(r.b); sgm.y2 = celly(r.b);
                }
                double w = 1e18;
                for (int q = r.a; q <= r.b; ++q) w = std::min(w, g.widthAt(e.cells[q].i, e.cells[q].j));
                sgm.w = w;
                edgePieces[t].push_back(B.newSeg(sgm));
            }
            DBG("edge %d pieces:", (int)t);
            for (int id : edgePieces[t]) { const Seg& sg = B.segs[(size_t)id - 1]; DBG(" %d[%.2f,%.2f-%.2f,%.2f%s]", id, sg.x1, sg.y1, sg.x2, sg.y2, sg.kind == EVPF_KIND_DOOR ? " D" : ""); }
            DBG("\n");
        }

        // --- src_entry pieces ------------------------------------------------------------
        std::vector<int> srcPiece(n_src, 0), srcFeederDone(n_src, 0);   // done: feeder target already set
        for (int s = 0; s < n_src; ++s) {
            if (srcFeeder[s] > 0) { srcPiece[s] = srcFeeder[s]; continue; }
            int cc = srcEntryCell[s], ci = cc % nx, cj = cc / nx;
            DBG("src %d: entry cell=%d (%.2f,%.2f) feeder=%d\n", s, cc, g.cx(ci), g.cy(cj), srcFeeder[s]);
            double px = g.cx(ci), py = g.cy(cj);
            for (size_t t = 0; t < B.edges.size() && !srcPiece[s]; ++t) {
                if (!B.edges[t].alive) continue;
                for (int id : edgePieces[t]) {
                    const Seg& sgm = B.segs[(size_t)id - 1];
                    double vx = sgm.x2 - sgm.x1, vy = sgm.y2 - sgm.y1, wx = px - sgm.x1, wy = py - sgm.y1;
                    double vv = vx * vx + vy * vy;
                    double u = (vv <= EPS_W) ? 0.0 : (vx * wx + vy * wy) / vv;
                    if (u < -1e-6 || u > 1 + 1e-6) continue;
                    double ddx = px - (sgm.x1 + u * vx), ddy = py - (sgm.y1 + u * vy);
                    if (ddx * ddx + ddy * ddy <= 1e-6) { srcPiece[s] = id; break; }
                }
            }
            if (!srcPiece[s]) {   // the entry cell carries no piece: feeder to the nearest piece
                double x1 = src_rect[4 * s], x2 = src_rect[4 * s + 1], y1 = src_rect[4 * s + 2], y2 = src_rect[4 * s + 3];
                double cxr = 0.5 * (x1 + x2), cyr = 0.5 * (y1 + y2), best = 1e18;
                int pid = 0; double bx = 0, by = 0;
                for (size_t t = 0; t < B.edges.size(); ++t) {
                    if (!B.edges[t].alive) continue;
                    for (int id : edgePieces[t]) {
                        const Seg& sgm = B.segs[(size_t)id - 1];
                        double vx = sgm.x2 - sgm.x1, vy = sgm.y2 - sgm.y1, wx = cxr - sgm.x1, wy = cyr - sgm.y1;
                        double vv = vx * vx + vy * vy;
                        double u = (vv <= EPS_W) ? 0.0 : std::max(0.0, std::min(1.0, (vx * wx + vy * wy) / vv));
                        double qx = sgm.x1 + u * vx, qy = sgm.y1 + u * vy;
                        double dd = (qx - cxr) * (qx - cxr) + (qy - cyr) * (qy - cyr);
                        if (dd >= best - 1e-12 || !B.lineWalkable(cxr, cyr, qx, qy)) continue;
                        best = dd; pid = id; bx = qx; by = qy;
                    }
                }
                if (!pid) continue;
                Seg fs;
                fs.x1 = cxr; fs.y1 = cyr; fs.x2 = bx; fs.y2 = by;
                int ci2 = std::min(nx - 1, std::max(0, (int)std::floor((bx - g.x0) / g.dx)));
                int cj2 = std::min(ny - 1, std::max(0, (int)std::floor((by - g.y0) / g.dy)));
                fs.w = g.widthAt(ci2, cj2);
                int fid = B.newSeg(fs);
                B.segs[(size_t)fid - 1].next1 = pid;
                srcFeeder[s] = fid; srcFeederDone[s] = 1; srcPiece[s] = fid;
                DBG("src %d: feeder to piece %d\n", s, pid);
            }
        }

        // --- NEXT wiring along chains and terminals ---------------------------------------
        for (size_t t = 0; t < B.edges.size(); ++t) {
            if (!B.edges[t].alive) continue;
            std::vector<int>& ps = edgePieces[t];
            // chain pieces are bidirectional: next1 = toward B, next2 = toward A;
            // the end slots (first.next2 / last.next1) are filled by terminals (exit,
            // feeder, junction gate or a direct link at a 2-way node); a dead end
            // keeps only the forward direction
            for (size_t k = 0; k + 1 < ps.size(); ++k) B.segs[(size_t)ps[k] - 1].next1 = ps[k + 1];
            for (size_t k = 1; k < ps.size(); ++k) B.segs[(size_t)ps[k] - 1].next2 = ps[k - 1];
            if (ps.empty()) continue;
            Seg& last = B.segs[(size_t)ps.back() - 1];
            if (B.edges[t].cycle && ps.size() >= 2) { last.next1 = ps[0]; B.segs[(size_t)ps[0] - 1].next2 = ps.back(); }
        }
        // exits join the graph in the junction step (their attach cell is an edge end)
        // source feeders feed into the chain end at their attach cell (any incident piece)
        for (int s = 0; s < n_src; ++s) {
            if (srcFeeder[s] <= 0 || srcFeederDone[s]) continue;
            int cc = srcEntryCell[s];
            int target = 0;
            for (size_t t = 0; t < B.edges.size() && !target; ++t) {
                if (!B.edges[t].alive) continue;
                if (g.idx(B.edges[t].cells.front().i, B.edges[t].cells.front().j) == cc && !edgePieces[t].empty()) target = edgePieces[t].front();
                else if (g.idx(B.edges[t].cells.back().i, B.edges[t].cells.back().j) == cc && !edgePieces[t].empty()) target = edgePieces[t].back();
            }
            if (!target) {   // mid-chain attach: the piece whose line contains the attach cell centre
                double px = g.cx(cc % nx), py = g.cy(cc / nx);
                for (size_t t = 0; t < B.edges.size() && !target; ++t) {
                    if (!B.edges[t].alive) continue;
                    for (int id : edgePieces[t]) {
                        const Seg& sgm = B.segs[(size_t)id - 1];
                        double vx = sgm.x2 - sgm.x1, vy = sgm.y2 - sgm.y1, wx = px - sgm.x1, wy = py - sgm.y1;
                        double vv = vx * vx + vy * vy;
                        double u = (vv <= EPS_W) ? 0.0 : (vx * wx + vy * wy) / vv;
                        if (u < -1e-6 || u > 1 + 1e-6) continue;
                        double ddx = px - (sgm.x1 + u * vx), ddy = py - (sgm.y1 + u * vy);
                        if (ddx * ddx + ddy * ddy <= 1e-6) { target = id; break; }
                    }
                }
            }
            if (!target) {   // the attach cell lies in an edge without pieces: nearest piece
                double x1 = src_rect[4 * s], x2 = src_rect[4 * s + 1], y1 = src_rect[4 * s + 2], y2 = src_rect[4 * s + 3];
                double cxr = 0.5 * (x1 + x2), cyr = 0.5 * (y1 + y2), best = 1e18;
                for (size_t t = 0; t < B.edges.size(); ++t) {
                    if (!B.edges[t].alive) continue;
                    for (int id : edgePieces[t]) {
                        const Seg& sgm = B.segs[(size_t)id - 1];
                        double vx = sgm.x2 - sgm.x1, vy = sgm.y2 - sgm.y1, wx = cxr - sgm.x1, wy = cyr - sgm.y1;
                        double vv = vx * vx + vy * vy;
                        double u = (vv <= EPS_W) ? 0.0 : std::max(0.0, std::min(1.0, (vx * wx + vy * wy) / vv));
                        double qx = sgm.x1 + u * vx, qy = sgm.y1 + u * vy;
                        double dd = (qx - cxr) * (qx - cxr) + (qy - cyr) * (qy - cyr);
                        if (dd >= best - 1e-12 || !B.lineWalkable(cxr, cyr, qx, qy)) continue;
                        best = dd; target = id;
                    }
                }
                DBG("src feeder %d: fallback target %d\n", s, target);
            }
            if (!target)
                return fail(EVPF_ERR_SOURCE_NOT_COVERED, s + 1,
                            0.5 * (src_rect[4 * s] + src_rect[4 * s + 1]), 0.5 * (src_rect[4 * s + 2] + src_rect[4 * s + 3]));
            B.segs[(size_t)srcFeeder[s] - 1].next1 = target;
        }

        // --- junctions: gate ring (3+ ends, or any node carrying a direct exit) or direct link (2 ends)
        // Every end of every live edge (first/last piece) is registered at its cell; ends in
        // adjacent cells are unioned into one node.  Entries of a node: (piece, +1/+2) piece end
        // A/B, (piece, -side) end carrying a direct exit, (feeder, +1) exit feeder, (0, -exit)
        // exit without a piece.
        {
            std::vector<std::vector<std::pair<int, int>>> atNode((size_t)nx * ny);
            std::vector<int> endCell;   // all edge end cells
            for (size_t t = 0; t < B.edges.size(); ++t) {
                if (!B.edges[t].alive || edgePieces[t].empty()) continue;
                int ca = g.idx(B.edges[t].cells.front().i, B.edges[t].cells.front().j);
                int cb = g.idx(B.edges[t].cells.back().i, B.edges[t].cells.back().j);
                atNode[(size_t)ca].push_back({edgePieces[t].front(), 1});
                atNode[(size_t)cb].push_back({edgePieces[t].back(), 2});
                endCell.push_back(ca); endCell.push_back(cb);
            }
            // union edge ends that sit in adjacent cells (a node split by thinning, or a
            // staircase ear between two adjacent node cells)
            std::vector<int> parent((size_t)nx * ny, -1);
            for (int c : endCell) parent[(size_t)c] = c;
            auto find = [&](int x) { while (parent[(size_t)x] != x) x = parent[(size_t)x] = parent[(size_t)parent[(size_t)x]]; return x; };
            const int DI[4] = {1, -1, 0, 0}, DJ[4] = {0, 0, 1, -1};
            for (int c : endCell) {
                int i = c % nx, j = c / nx;
                for (int t = 0; t < 4; ++t) {
                    int ii = i + DI[t], jj = j + DJ[t];
                    if (ii < 0 || ii >= nx || jj < 0 || jj >= ny) continue;
                    int cc = g.idx(ii, jj);
                    if (parent[(size_t)cc] < 0) continue;
                    int ra = find(c), rb = find(cc);
                    if (ra != rb) parent[(size_t)std::max(ra, rb)] = std::min(ra, rb);
                }
            }
            std::vector<int> directExitOf(B.segs.size() + 1, 0);   // piece id -> exit (direct, no feeder)
            for (int xk = 0; xk < n_exit; ++xk) {
                int own = exitEdgeOf[xk];
                if (own < 0 || !B.edges[(size_t)own].alive || edgePieces[(size_t)own].empty()) continue;
                if (parent[(size_t)exitCell[xk]] < 0) {   // mid-chain attach: nearest piece end with a free slot
                    double best = 1e18; int pid = 0;
                    double px = g.cx(exitCell[xk] % nx), py = g.cy(exitCell[xk] / nx);
                    for (int id : edgePieces[(size_t)own]) {
                        const Seg& sg = B.segs[(size_t)id - 1];
                        double d1 = (sg.x1 - px) * (sg.x1 - px) + (sg.y1 - py) * (sg.y1 - py);
                        double d2 = (sg.x2 - px) * (sg.x2 - px) + (sg.y2 - py) * (sg.y2 - py);
                        if (std::min(d1, d2) < best) { best = std::min(d1, d2); pid = id; }
                    }
                    Seg& tg = B.segs[(size_t)pid - 1];
                    if (exitFeeder[xk] > 0) { if (tg.next2 == 0) tg.next2 = exitFeeder[xk]; else if (tg.next1 == 0) tg.next1 = exitFeeder[xk]; }
                    else { if (tg.next2 == 0) tg.next2 = -(xk + 1); else if (tg.next1 == 0) tg.next1 = -(xk + 1); }
                    continue;
                }
                int root = find(exitCell[xk]);
                if (exitFeeder[xk] > 0) atNode[(size_t)root].push_back({exitFeeder[xk], 1});
                else {
                    int pid = (exitSide[xk] == 1) ? edgePieces[(size_t)own].front() : edgePieces[(size_t)own].back();
                    directExitOf[(size_t)pid] = xk + 1;
                    atNode[(size_t)root].push_back({pid, -exitSide[xk]});
                }
            }
            for (int c = 0; c < nx * ny; ++c) {
                if (parent[(size_t)c] < 0 || find(c) == c) continue;
                auto& src = atNode[(size_t)c];
                auto& dst = atNode[(size_t)find(c)];
                dst.insert(dst.end(), src.begin(), src.end());
                src.clear();
            }
            // pieces a source depends on (entry piece, feeder target) are never dropped
            std::vector<unsigned char> pinned(B.segs.size() + 1, 0), gone(B.segs.size() + 1, 0), isFeeder(B.segs.size() + 1, 0);
            for (int s = 0; s < n_src; ++s) {
                if (srcPiece[s] > 0) pinned[(size_t)srcPiece[s]] = 1;
                if (srcFeeder[s] > 0) { int tg = B.segs[(size_t)srcFeeder[s] - 1].next1; if (tg > 0) pinned[(size_t)tg] = 1; }
            }
            for (int xk = 0; xk < n_exit; ++xk) if (exitFeeder[xk] > 0) isFeeder[(size_t)exitFeeder[xk]] = 1;
            for (int c = 0; c < nx * ny; ++c) {
                auto inc = atNode[(size_t)c];
                size_t k = inc.size();
                if (k < 2) continue;
                int ci = c % nx, cj = c / nx;
                double cxp = g.cx(ci), cyp = g.cy(cj);
                auto setEnd = [&](Seg& p, int side, int ref) { if (side == 1) p.next2 = ref; else p.next1 = ref; };
                // Both ends of one piece at the same node: a short ear of the staircase ridge
                // (or a stub between two adjacent node cells) carries no connectivity and is
                // dropped; a direct exit on it becomes an exit entry of the node.  A long
                // self-loop, or one a source depends on, stays in the ring.
                {
                    std::vector<std::pair<int, int>> kept; kept.reserve(k);
                    std::fill(gone.begin(), gone.end(), (unsigned char)0);
                    for (size_t q = 0; q < k; ++q) {
                        int id = inc[q].first;
                        if (id <= 0 || gone[(size_t)id]) continue;
                        int n = 0, exq = 0;
                        for (size_t m = q; m < k; ++m)
                            if (inc[m].first == id) { ++n; if (inc[m].second < 0) exq = -inc[m].second; }
                        if (n >= 2 && !pinned[(size_t)id] && B.segs[(size_t)id - 1].len() <= B.minLen + EPS_W) {
                            gone[(size_t)id] = 1;
                            B.segs[(size_t)id - 1].dead = true;
                            DBG("node (%d,%d): drop ear piece %d (%d ends)%s\n", ci, cj, id, n, exq ? " with exit" : "");
                            if (exq) kept.push_back({0, -directExitOf[(size_t)id]});
                            continue;
                        }
                        kept.push_back(inc[q]);
                    }
                    inc.swap(kept);
                    k = inc.size();
                }
                if (k < 2) continue;
                bool nodeExit = false;
                for (size_t q = 0; q < k; ++q) if (inc[q].second < 0) nodeExit = true;
                if (k == 2 && !nodeExit) {
                    int p1 = inc[0].first, p2 = inc[1].first;
                    if (p1 == p2) {   // a loop closed on itself with nothing else: no connectivity to wire
                        if (!pinned[(size_t)p1]) B.segs[(size_t)p1 - 1].dead = true;   // pinned: BFS reports the unreachable source
                        else DBG("node (%d,%d): isolated loop piece %d kept for its source\n", ci, cj, p1);
                        continue;
                    }
                    Seg& s1 = B.segs[(size_t)p1 - 1];
                    Seg& s2 = B.segs[(size_t)p2 - 1];
                    if ((inc[0].second == 1 ? s1.next2 : s1.next1) == 0) setEnd(s1, inc[0].second, p2);
                    if ((inc[1].second == 1 ? s2.next2 : s2.next1) == 0) setEnd(s2, inc[1].second, p1);
                    continue;
                }
                double gatel = std::min(0.5, std::min(g.dx, g.dy)), minw = 1e18;
                for (size_t q = 0; q < k; ++q) if (inc[q].first > 0) minw = std::min(minw, B.segs[(size_t)inc[q].first - 1].w);
                if (minw > 1e17) minw = 1.0;
                DBG("node (%d,%d) k=%d:", ci, cj, (int)k);
                for (size_t q = 0; q < k; ++q) DBG(" [p%d s%d]", inc[q].first, inc[q].second);
                DBG("\n");
                std::vector<int> gate(k, 0);
                for (size_t q = 0; q < k; ++q) {
                    // gate direction: away from the node, into the piece (towards the exit
                    // point for an exit entry without a piece)
                    double vx = 0, vy = 0;
                    if (inc[q].first > 0) {
                        const Seg& p = B.segs[(size_t)inc[q].first - 1];
                        bool fromA = (std::abs(inc[q].second) == 1);
                        vx = fromA ? (p.x2 - p.x1) : (p.x1 - p.x2);
                        vy = fromA ? (p.y2 - p.y1) : (p.y1 - p.y2);
                    } else {
                        int ex = -inc[q].second - 1;
                        vx = B.exit_xy[2 * ex] - cxp; vy = B.exit_xy[2 * ex + 1] - cyp;
                    }
                    double vl = std::sqrt(vx * vx + vy * vy);
                    if (vl <= EPS_W) { vx = 1; vy = 0; vl = 1; }
                    Seg gm;
                    gm.x1 = cxp; gm.y1 = cyp;
                    gm.x2 = cxp + vx / vl * gatel; gm.y2 = cyp + vy / vl * gatel;
                    gm.w = minw;
                    gate[q] = B.newSeg(gm);
                }
                for (size_t q = 0; q < k; ++q) {
                    size_t qn = (q + 1) % k;
                    int exn = (inc[qn].second < 0) ? ((inc[qn].first > 0) ? directExitOf[(size_t)inc[qn].first] : -inc[qn].second) : 0;
                    B.segs[(size_t)gate[q] - 1].next1 = gate[qn];
                    B.segs[(size_t)gate[q] - 1].next2 = (exn > 0) ? -exn : inc[qn].first;
                    if (inc[q].first > 0) setEnd(B.segs[(size_t)inc[q].first - 1], std::abs(inc[q].second), gate[q]);
                }
            }
        }

        for (auto& sg : B.segs) if (!sg.dead && sg.next1 == 0 && sg.next2 != 0) {   // dead end at the x2 side: reverse the piece
            std::swap(sg.next1, sg.next2); std::swap(sg.x1, sg.x2); std::swap(sg.y1, sg.y2);
        }
        for (auto& sg : B.segs) DBG("  S (%.2f,%.2f)-(%.2f,%.2f) w=%.2f k=%d next=(%d,%d)%s\n", sg.x1, sg.y1, sg.x2, sg.y2, sg.w, sg.kind, sg.next1, sg.next2, sg.dead ? " DEAD" : "");
        for (auto& e : B.edges) DBG("  E cells=%d alive=%d src=%d ex=%d dA=%d dB=%d (%d,%d)->(%d,%d)\n", (int)e.cells.size(), (int)e.alive, (int)e.hasSource, (int)e.hasExit, (int)e.deadEndA, (int)e.deadEndB, e.cells.front().i, e.cells.front().j, e.cells.back().i, e.cells.back().j);
        // --- orient every piece towards the nearer exit ---------------------------------
        // EVAC+ moves an agent along a segment from (x1,y1) to (x2,y2) and transfers it at
        // the end to a successor, so the x2 end of a piece must be the end closer to the
        // exit.  dist(p) = len(p) + min(dist(successors)) (Dijkstra from the exits over the
        // reversed links; an exit costs 0).  A piece whose x1-side successors are cheaper is
        // reversed (coordinates and NEXT slots).  Pieces that reach no exit keep their side.
        {
            const int total = (int)B.segs.size();
            std::vector<double> dist((size_t)total, 1e18);
            std::vector<std::vector<int>> preds((size_t)total);
            // heap of (tentative, piece); seeds are pieces that lead straight to an exit
            std::vector<std::pair<double, int>> heap;
            for (int t = 0; t < total; ++t) {
                const Seg& sg = B.segs[(size_t)t];
                if (sg.dead) continue;
                for (int r : {sg.next1, sg.next2}) {
                    if (r > 0 && !B.segs[(size_t)r - 1].dead) preds[(size_t)r - 1].push_back(t);
                    else if (r < 0) { dist[(size_t)t] = std::min(dist[(size_t)t], sg.len()); }
                }
                if (dist[(size_t)t] < 1e17) heap.push_back({dist[(size_t)t], t});
            }
            std::make_heap(heap.begin(), heap.end(), std::greater<std::pair<double, int>>());
            while (!heap.empty()) {
                std::pop_heap(heap.begin(), heap.end(), std::greater<std::pair<double, int>>());
                auto [d, t] = heap.back(); heap.pop_back();
                if (d > dist[(size_t)t] + 1e-9) continue;
                for (int q : preds[(size_t)t]) {
                    double nd = d + B.segs[(size_t)q].len();
                    if (nd < dist[(size_t)q] - 1e-9) { dist[(size_t)q] = nd; heap.push_back({nd, q}); std::push_heap(heap.begin(), heap.end(), std::greater<std::pair<double, int>>()); }
                }
            }
            auto down = [&](int r) { return (r < 0) ? 0.0 : ((r > 0 && !B.segs[(size_t)r - 1].dead) ? dist[(size_t)r - 1] : 1e18); };
            int nrev = 0;
            for (auto& sg : B.segs) {
                if (sg.dead || sg.len() <= EPS_W) continue;
                double dEnd2 = std::min(down(sg.next1), 1e17), dEnd1 = std::min(down(sg.next2), 1e17);
                if (dEnd1 < dEnd2 - 1e-9) {
                    std::swap(sg.x1, sg.x2); std::swap(sg.y1, sg.y2); std::swap(sg.next1, sg.next2);
                    ++nrev;
                }
            }
            DBG("orientation: %d pieces reversed towards the nearer exit\n", nrev);
            // R32b: a piece that reaches no exit is a dead spur of the skeleton (room corners,
            // closed rings); it is dropped, otherwise the route resolver reports it.  A piece a
            // source depends on stays, so the BFS below reports the unreachable source instead.
            int ndead = 0;
            for (int t = 0; t < total; ++t) {
                Seg& sg = B.segs[(size_t)t];
                if (sg.dead || dist[(size_t)t] < 1e17) continue;
                bool keep = false;
                for (int s = 0; s < n_src && !keep; ++s) {
                    if (srcPiece[s] == t + 1 || srcFeeder[s] == t + 1) keep = true;
                    if (srcFeeder[s] > 0 && B.segs[(size_t)srcFeeder[s] - 1].next1 == t + 1) keep = true;
                }
                if (!keep) { sg.dead = true; ++ndead; }
            }
            DBG("orientation: %d dead spur pieces dropped\n", ndead);
        }


        // --- validation: BFS from each source entry, every live segment has next1 -------
        {
            int total = (int)B.segs.size();
            std::vector<unsigned char> exitHit((size_t)n_exit, 0);
            for (int s = 0; s < n_src; ++s) {
                if (srcPiece[s] <= 0)
                    return fail(EVPF_ERR_SOURCE_NOT_COVERED, s + 1,
                                0.5 * (src_rect[4 * s] + src_rect[4 * s + 1]), 0.5 * (src_rect[4 * s + 2] + src_rect[4 * s + 3]));
                std::vector<unsigned char> seen((size_t)total, 0);
                std::vector<int> q;
                q.push_back(srcPiece[s] - 1);
                seen[(size_t)srcPiece[s] - 1] = 1;
                bool reached = false;
                for (size_t h = 0; h < q.size(); ++h) {
                    const Seg& sg = B.segs[(size_t)q[h]];
                    int refs[2] = {sg.next1, sg.next2};
                    for (int t = 0; t < 2; ++t) {
                        int r = refs[t];
                        if (r == 0) continue;
                        if (r < 0) { reached = true; exitHit[(size_t)(-r - 1)] = 1; continue; }
                        if (!seen[(size_t)r - 1]) { seen[(size_t)r - 1] = 1; q.push_back(r - 1); }
                    }
                }
                if (!reached) { DBG("src %d entry=%d visited:", s, srcPiece[s]); for (int t2 = 0; t2 < total; ++t2) if (seen[(size_t)t2]) DBG(" %d", t2 + 1); DBG("\n"); }
                if (!reached)
                    return fail(EVPF_ERR_SOURCE_UNREACHABLE, s + 1,
                                0.5 * (src_rect[4 * s] + src_rect[4 * s + 1]), 0.5 * (src_rect[4 * s + 2] + src_rect[4 * s + 3]));
            }
            for (int xk = 0; xk < n_exit; ++xk)
                if (!exitHit[(size_t)xk])
                    return fail(EVPF_ERR_EXIT_UNREACHABLE, xk + 1, exit_xy[2 * xk], exit_xy[2 * xk + 1]);
            for (auto& sg : B.segs)
                if (!sg.dead && (sg.next1 == 0 || sg.next1 == sg.next2 ||
                                 (sg.next1 > 0 && B.segs[(size_t)sg.next1 - 1].dead) || (sg.next2 > 0 && B.segs[(size_t)sg.next2 - 1].dead))) {
                    if (diag_code) *diag_code = EVPF_ERR_INTERNAL;
                    if (diag_xy) { diag_xy[0] = 0.5 * (sg.x1 + sg.x2); diag_xy[1] = 0.5 * (sg.y1 + sg.y2); }
                    return EVPF_ERR_INTERNAL;
                }
        }

        // --- deterministic ordering and output (dropped segments are not emitted) -------
        std::vector<int> perm;
        perm.reserve(B.segs.size());
        for (size_t t = 0; t < B.segs.size(); ++t) if (!B.segs[t].dead) perm.push_back((int)t);
        std::sort(perm.begin(), perm.end(), [&](int a, int b) {
            const Seg& sa = B.segs[(size_t)a];
            const Seg& sb = B.segs[(size_t)b];
            double ya = (sa.y1 + sa.y2) * 0.5, yb = (sb.y1 + sb.y2) * 0.5;
            if (std::fabs(ya - yb) > 1e-12) return ya < yb;
            double xa = (sa.x1 + sa.x2) * 0.5, xb = (sb.x1 + sb.x2) * 0.5;
            if (std::fabs(xa - xb) > 1e-12) return xa < xb;
            return sa.order < sb.order;
        });
        if ((int)perm.size() > max_seg) {
            *n_seg = (int)perm.size();
            if (diag_code) *diag_code = EVPF_ERR_CAPACITY;
            return EVPF_ERR_CAPACITY;
        }
        std::vector<int> newId((size_t)B.segs.size(), 0);
        for (size_t t = 0; t < perm.size(); ++t) newId[(size_t)perm[t]] = (int)t + 1;
        auto remap = [&](int r) { return (r <= 0) ? r : newId[(size_t)r - 1]; };
        for (size_t t = 0; t < perm.size(); ++t) {
            const Seg& s = B.segs[(size_t)perm[t]];
            double* o = seg + 8 * t;
            o[0] = s.x1; o[1] = s.y1; o[2] = s.x2; o[3] = s.y2;
            o[4] = z_floor; o[5] = s.w; o[6] = (double)s.kind; o[7] = s.len();
            next1[t] = remap(s.next1);
            next2[t] = remap(s.next2);
        }
        for (int s = 0; s < n_src; ++s) src_entry[s] = (srcPiece[s] > 0) ? newId[(size_t)srcPiece[s] - 1] : 0;
        *n_seg = (int)perm.size();
        return EVPF_OK;
    } catch (const std::exception& e) {
        DBG("builder exception: %s\n", e.what());
        return EVPF_ERR_INTERNAL;
    } catch (...) {
        DBG("builder exception: unknown\n");
        return EVPF_ERR_INTERNAL;
    }
}

extern "C" void evpf_version(char* buf, int nbuf) {
    if (!buf || nbuf <= 0) return;
    const char* v = "evac_pathfinder 1.0 (R29z9a)";
    std::strncpy(buf, v, (size_t)nbuf - 1);
    buf[(size_t)nbuf - 1] = '\0';
}

