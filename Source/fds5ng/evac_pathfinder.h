/* evac_pathfinder.h -- automatic evacuation graph builder for FDS EXCESSIVE+ (EVAC+)
 *
 * C interface (ABI-stable, no STL, no exceptions, no allocation across the
 * boundary).  All memory is allocated by the caller (Fortran via ISO_C_BINDING).
 * The builder is deterministic: fixed traversal order, ties resolved by cell
 * index, no clock, no random numbers.
 *
 * Queue 1 (R29z9a): one walkable horizontal surface (one fire mesh, one storey).
 * Input: a 2-D passability raster (1 = walkable, 0 = blocked), source placement
 * rectangles (&EVHR) and exit points (&EVEX).  Output: EVSG-like segments
 * (axis-aligned polylines of the walkable skeleton, split at junctions and
 * constrictions) with widths and NEXT connectivity toward the exits.
 */
#ifndef EVAC_PATHFINDER_H
#define EVAC_PATHFINDER_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Path kind codes (identical to evac_plus.f90 EVP_KIND_INDEX) */
#define EVPF_KIND_HORIZONTAL 1
#define EVPF_KIND_DOOR       2
#define EVPF_KIND_STAIR_DOWN 3
#define EVPF_KIND_STAIR_UP   4
#define EVPF_KIND_RAMP_DOWN  5
#define EVPF_KIND_RAMP_UP    6

/* Return codes */
#define EVPF_OK                     0
#define EVPF_ERR_BAD_ARGS           1
#define EVPF_ERR_NO_WALKABLE        2  /* diag: n/a */
#define EVPF_ERR_SOURCE_UNREACHABLE 3  /* diag_index = source (1-based), diag_xy = its centre */
#define EVPF_ERR_EXIT_UNREACHABLE   4  /* diag_index = exit (1-based), diag_xy = exit point */
#define EVPF_ERR_SOURCE_NOT_COVERED 5  /* diag_index = source; no walkable route from rectangle to skeleton */
#define EVPF_ERR_CAPACITY           6  /* max_seg too small; *n_seg = required count */
#define EVPF_ERR_INTERNAL           7

/* Version string, e.g. "evac_pathfinder 1.0 (R29z9a)" */
void evpf_version(char* buf, int nbuf);

/* Build the graph.
 *
 * Grid: cells i=0..nx-1 (x), j=0..ny-1 (y); cell (i,j) spans
 * x0+i*dx .. x0+(i+1)*dx, y0+j*dy .. y0+(j+1)*dy.  pass[i + j*nx].
 * All coordinates are metres in the fire-mesh frame.
 *
 * src_rect: 4*n_src values (x1,x2,y1,y2) per source, x1<x2, y1<y2.
 * exit_xy:  2*n_exit values (x,y); an exit point normally lies on the boundary
 *           of the walkable area (wall opening).
 *
 * Parameters:
 *   door_max_width -- constrictions with measured width <= this (2.4 m) ...
 *   door_max_len   -- ... and length <= this (1.0 m) become zero-length DOOR segments
 *   min_seg_len    -- minimum length of a HORIZONTAL piece (1.0 m); shorter tails merge
 *   width_quantum  -- measured width rounded up to this (0.05 m)
 *   path_min_width -- normative minimum clear width of an evacuation path (0.7 m,
 *                     Order 1140); a constriction measured in
 *                     [path_min_width - width_tolerance, path_min_width) is a
 *                     doorway snapped by the fire mesh and is reported with
 *                     width = path_min_width
 *   width_tolerance-- snapping tolerance (0.25 m); anything narrower than
 *                     path_min_width - width_tolerance is not a path at all
 *
 * The evacuation grid (cells nx*ny of dx*dy) is supplied by the caller: by
 * default it copies the fire mesh, the user may set it separately.
 *   path_min_width -- normative minimum clear width of an evacuation path (0.7 m,
 *                     Order 1140); a constriction measured in
 *                     [path_min_width - width_tolerance, path_min_width) is a
 *                     doorway snapped by the fire mesh and is reported with
 *                     width = path_min_width
 *   width_tolerance-- snapping tolerance (0.25 m); anything narrower than
 *                     path_min_width - width_tolerance is not a path at all
 *
 * The evacuation grid (cells nx*ny of dx*dy) is supplied by the caller: by
 * default it copies the fire mesh, the user may set it separately.
 *
 * Output capacity: max_seg segments.  On EVPF_ERR_CAPACITY *n_seg holds the
 * required count so the caller can reallocate and call again.
 *
 * seg: 8*max_seg values per segment: x1,y1,x2,y2,z,width,kind,len.
 * next1,next2: 1-based index of the successor segment, 0 = none,
 *              -k = exit k (1-based).  next1 is always set for every segment
 *              (a segment that only leads back to its predecessor uses it).
 * src_entry: n_src values, 1-based index of the segment the source feeds into;
 *            the rectangle of source s intersects the geometry of that segment.
 *
 * Diagnostics: diag_code duplicates the return code, diag_index / diag_xy(2)
 * carry the offending entity and its coordinates.
 */
int evpf_build_graph(
    int nx, int ny, double x0, double y0, double dx, double dy, double z_floor,
    const unsigned char* pass,
    int n_src, const double* src_rect,
    int n_exit, const double* exit_xy,
    double door_max_width, double door_max_len, double min_seg_len, double width_quantum,
    double path_min_width, double width_tolerance,
    int max_seg, int* n_seg,
    double* seg, int* next1, int* next2, int* src_entry,
    int* diag_code, int* diag_index, double* diag_xy);

#ifdef __cplusplus
}
#endif

#endif /* EVAC_PATHFINDER_H */
