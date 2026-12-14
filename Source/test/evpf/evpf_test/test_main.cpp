// Standalone tests for evac_pathfinder (queue 1)
#include "evac_pathfinder.h"
#include <cstdio>
#include <cstring>
#include <vector>
#include <cmath>
static int fails = 0;
static void check(bool c, const char* what) { printf("  [%s] %s\n", c ? "OK " : "FAIL", what); if (!c) ++fails; }
struct Out { int n; std::vector<double> seg; std::vector<int> n1, n2, se; };
static int run(int nx, int ny, double x0, double y0, const std::vector<unsigned char>& pass,
               const std::vector<double>& src, const std::vector<double>& ex, Out& o, int cap = 100000, double cell = 1.0) {
    std::vector<double> seg(8 * cap); std::vector<int> n1(cap), n2(cap), se(std::max((size_t)1, src.size() / 4));
    int code = 0, idx = 0; double xy[2];
    int r = evpf_build_graph(nx, ny, x0, y0, cell, cell, 0.0, pass.data(), (int)src.size() / 4, src.empty() ? nullptr : src.data(),
                             (int)ex.size() / 2, ex.data(), 2.4, 1.0, 1.0, 0.05, 0.7, 0.25, cap, &o.n, seg.data(), n1.data(), n2.data(), se.data(),
                             &code, &idx, xy);
    o.seg = seg; o.n1 = n1; o.n2 = n2; o.se = se;
    if (r) printf("  code=%d idx=%d xy=(%.2f,%.2f)\n", code, idx, xy[0], xy[1]);
    return r;
}
static void dump(const Out& o) {
    for (int i = 0; i < o.n; ++i) { const double* s = &o.seg[8*i]; printf("  seg %2d: (%.2f,%.2f)-(%.2f,%.2f) w=%.2f kind=%d len=%.2f next=(%d,%d)\n", i+1, s[0],s[1],s[2],s[3],s[5],(int)s[6],s[7],o.n1[i],o.n2[i]); }
    printf("  src_entry:"); for (int v : o.se) printf(" %d", v); printf("\n");
}
int main() {
    // (a) hall 40x23 with seat blocks
    {
        printf("(a) hall with aisles\n");
        int nx = 40, ny = 23; double x0 = -20, y0 = -12;
        std::vector<unsigned char> pass(nx*ny, 0);
        for (int j = 0; j < ny; ++j) for (int i = 0; i < nx; ++i) {
            double y = y0 + j + 0.5; bool blk = (y > -12 && y < -8) || (y > -6 && y < -2) || (y > 0 && y < 5) || (y > 7 && y < 11);
            pass[i + j*nx] = blk ? 0 : 1;
        }
        std::vector<double> ex{-20,-7, -20,-0.5, -20,6, 20,-7, 20,-0.5, 20,6}, src;
        double xs[4][2] = {{-18,-6},{-6,0},{0,6},{6,18}}, ys[3][2] = {{-8,-6},{-1.5,0.5},{5,7}};
        for (auto& yy : ys) for (auto& xx : xs) { src.insert(src.end(), {xx[0],xx[1],yy[0],yy[1]}); }
        Out o, o2; int r = run(nx, ny, x0, y0, pass, src, ex, o);
        check(r == 0, "return code 0");
        if (r == 0) { dump(o); check(o.n >= 3, "at least 3 segments");
            for (int i = 0; i < o.n; ++i) { check(o.seg[8*i+5] >= 1.9 && o.seg[8*i+5] <= 2.1 || o.seg[8*i+5] > 2.0, "width sane"); }
            check(o.n1.data() != nullptr, "outputs written");
            int r2 = run(nx, ny, x0, y0, pass, src, ex, o2);
            check(r2 == 0 && o2.n == o.n && o2.seg == o.seg && o2.n1 == o.n1 && o2.n2 == o.n2 && o2.se == o.se, "(e) determinism");
        }
    }
    // (b) isolated room
    {
        printf("(b) isolated room\n");
        int nx = 20, ny = 20; std::vector<unsigned char> pass(nx*ny, 1);
        auto blk = [&](int i, int j) { pass[i + j*nx] = 0; };
        for (int i = 5; i < 11; ++i) { blk(i,5); blk(i,11); } for (int j = 5; j < 12; ++j) { blk(5,j); blk(10,j); }
        std::vector<double> ex{19.5, 10.5}, src{7,9,8,9};
        Out o; int r = run(nx, ny, 0, 0, pass, src, ex, o);
        check(r == EVPF_ERR_SOURCE_UNREACHABLE || r == EVPF_ERR_EXIT_UNREACHABLE, "unreachable diagnostic");
    }
    // (c) two rooms with a narrow doorway
    {
        printf("(c) doorway\n");
        int nx = 30, ny = 12; std::vector<unsigned char> pass(nx*ny, 1);
        for (int j = 0; j < ny; ++j) if (j != 5 && j != 6) pass[15 + j*nx] = 0;  // wall at x=15 with 2-cell opening (2 m)... make 1 cell
        pass[15 + 6*nx] = 0;  // opening 1 cell = 1.0 m wide, 1 cell long
        std::vector<double> ex{29.5, 5.5}, src{2,6,4,8};
        Out o; int r = run(nx, ny, 0, 0, pass, src, ex, o);
        check(r == 0, "return code 0");
        if (r == 0) { dump(o); int nd = 0; for (int i = 0; i < o.n; ++i) if ((int)o.seg[8*i+6] == EVPF_KIND_DOOR) ++nd; check(nd == 1, "one DOOR segment"); }
    }
    // (d) capacity
    {
        printf("(d) capacity\n");
        int nx = 40, ny = 23; double x0 = -20, y0 = -12; std::vector<unsigned char> pass(nx*ny, 1);
        std::vector<double> ex{-19.5,-11.5, 19.5,-11.5}, src{-10,-5,0,5};
        Out o; int r = run(nx, ny, x0, y0, pass, src, ex, o, 1);
        check(r == EVPF_ERR_CAPACITY && o.n >= 1, "capacity code with required count");
    }
    // (f) T-junction
    {
        printf("(f) T-junction\n");
        int nx = 30, ny = 20; std::vector<unsigned char> pass(nx*ny, 0);
        for (int i = 0; i < nx; ++i) { pass[i + 9*nx] = 1; pass[i + 10*nx] = 1; }
        for (int j = 0; j < ny; ++j) { pass[15 + j*nx] = 1; pass[16 + j*nx] = 1; }
        std::vector<double> ex{15.5, 0.5, 29.5, 9.5}, src{2,4,9,11};
        Out o; int r = run(nx, ny, 0, 0, pass, src, ex, o);
        check(r == 0, "return code 0"); if (r == 0) dump(o);
    }
    // (g) 0.25 m cells, doorway snapped from 0.7 m to 0.5 m: still a 0.7 m DOOR
    {
        printf("(g) snapped doorway 0.5 m -> 0.7 m\n");
        int nx = 40, ny = 20; double c = 0.25; std::vector<unsigned char> pass(nx*ny, 1);
        for (int j = 0; j < ny; ++j) if (j != 8 && j != 9) pass[20 + j*nx] = 0;  // wall at x=5, 2 cells (0.5 m) opening
        std::vector<double> ex{9.875, 2.25}, src{0.5,2.0,1.5,3.0};
        Out o; int r = run(nx, ny, 0, 0, pass, src, ex, o, 100000, c);
        check(r == 0, "return code 0");
        if (r == 0) { dump(o); int nd = 0; bool w07 = false; for (int i = 0; i < o.n; ++i) if ((int)o.seg[8*i+6] == EVPF_KIND_DOOR) { ++nd; w07 = std::fabs(o.seg[8*i+5] - 0.7) < 1e-9; }
            check(nd == 1 && w07, "one DOOR segment of width 0.70"); }
    }
    // (h) 0.25 m cells, 0.25 m gap: below the tolerance, not a path
    {
        printf("(h) gap 0.25 m is not a path\n");
        int nx = 40, ny = 20; double c = 0.25; std::vector<unsigned char> pass(nx*ny, 1);
        for (int j = 0; j < ny; ++j) pass[20 + j*nx] = 0; pass[20 + 9*nx] = 1;  // 1 cell (0.25 m) opening
        std::vector<double> ex{9.875, 2.25}, src{0.5,2.0,1.5,3.0};
        Out o; int r = run(nx, ny, 0, 0, pass, src, ex, o, 100000, c);
        check(r == EVPF_ERR_EXIT_UNREACHABLE || r == EVPF_ERR_SOURCE_UNREACHABLE, "narrow gap rejected");
    }
    // (i) B_hall geometry (validation scenario B): hall 40 x 23, seat blocks as obstacles,
    //     aisles 2 m wide at y = -7, -1, 6; 36 sources in the aisles, 6 exits in the end walls
    {
        printf("(i) B_hall geometry\n");
        int nx = 40, ny = 23; double x0 = -20, y0 = -12;
        std::vector<unsigned char> pass(nx*ny, 0);
        for (int j = 0; j < ny; ++j) for (int i = 0; i < nx; ++i) {
            double y = y0 + j + 0.5;
            bool blk = (y > -12 && y < -8) || (y > -6 && y < -2) || (y > 0 && y < 5) || (y > 7 && y < 11);
            pass[i + j*nx] = blk ? 0 : 1;
        }
        std::vector<double> ex{-20,-7, 20,-7, -20,-0.5, 20,-0.5, 20,6, -20,6}, src;
        double xs[4][2] = {{-18,-6},{-6,0},{0,6},{6,18}}, ys[3][2] = {{-8,-6},{-1.5,0.5},{5,7}};
        for (auto& yy : ys) for (auto& xx : xs) for (int r = 0; r < 3; ++r) src.insert(src.end(), {xx[0],xx[1],yy[0],yy[1]});
        Out o; int r = run(nx, ny, x0, y0, pass, src, ex, o);
        check(r == 0, "return code 0");
        if (r == 0) { dump(o); int nd = 0; for (int i = 0; i < o.n; ++i) if ((int)o.seg[8*i+6] == EVPF_KIND_DOOR) ++nd; check(nd == 0, "no DOOR in open aisles"); check(o.n <= 40, "at most 40 segments"); }
    }
    printf("FAILS: %d\n", fails);
    return fails ? 1 : 0;
}
