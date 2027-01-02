#ifndef PYGAME_CE_GEOMETRY_COMMON_H
#define PYGAME_CE_GEOMETRY_COMMON_H

#include "geometry.h"

int
_pg_circle_set_radius(PyObject *value, pgCircleBase *circle);

int
pgCircle_FromObject(PyObject *obj, pgCircleBase *out);

int
pgCircle_FromObjectFastcall(PyObject *const *args, Py_ssize_t nargs,
                            pgCircleBase *out);

int
pgLine_FromObject(PyObject *obj, pgLineBase *out);

int
pgLine_FromObjectFastcall(PyObject *const *args, Py_ssize_t nargs,
                          pgLineBase *out);

static inline int
double_compare(double a, double b);

/* === Collision Functions === */

static inline int
pgCollision_CirclePoint(pgCircleBase *circle, double Cx, double Cy)
{
    double dx = circle->x - Cx;
    double dy = circle->y - Cy;
    return dx * dx + dy * dy <= circle->r * circle->r;
}

static inline int
pgCollision_CircleCircle(pgCircleBase *A, pgCircleBase *B)
{
    double dx, dy;
    double sum_radii;

    dx = A->x - B->x;
    dy = A->y - B->y;
    sum_radii = A->r + B->r;

    return dx * dx + dy * dy <= sum_radii * sum_radii;
}

static inline int
pgCollision_RectCircle(double rx, double ry, double rw, double rh,
                       pgCircleBase *circle)
{
    const double cx = circle->x, cy = circle->y;
    const double r_bottom = ry + rh, r_right = rx + rw;

    const double test_x = (cx < rx) ? rx : ((cx > r_right) ? r_right : cx);
    const double test_y = (cy < ry) ? ry : ((cy > r_bottom) ? r_bottom : cy);

    return pgCollision_CirclePoint(circle, test_x, test_y);
}

/* Which side of the line through a and b the point c is on: 1 on the left, -1
 * on the right, 0 exactly on it. Exact unless products of the coordinate
 * differences overflow, or underflow below about 1e-290. */
static inline int
_pg_orientation(double ax, double ay, double bx, double by, double cx,
                double cy)
{
    const double left = (bx - ax) * (cy - ay);
    const double right = (by - ay) * (cx - ax);
    const double det = left - right;

    /* Rounding can't flip the sign of a result this far from zero */
    const double eps = 0x1p-53;
    if (fabs(det) > (3.0 + 16.0 * eps) * eps * (fabs(left) + fabs(right))) {
        return (det > 0) - (det < 0);
    }

    /* Too close to call: redo it with no rounding at all. Each difference
     * becomes its rounded value d plus what rounding took off it, e. */
    const double big[4] = {bx, cy, by, cx};
    const double small[4] = {ax, ay, ay, ax};
    double d[4], e[4];
    for (int i = 0; i < 4; i++) {
        d[i] = big[i] - small[i];
        const double bv = big[i] - d[i];
        e[i] = (big[i] - (d[i] + bv)) + (bv - small[i]);
    }

    /* With exact differences (always, for integer coordinates) it's exactly
     * left - right before rounding: compare the rounded products, or else
     * what rounding took off each one (fma) */
    if (e[0] == 0 && e[1] == 0 && e[2] == 0 && e[3] == 0) {
        if (left != right) {
            return (left > right) - (left < right);
        }
        const double err = fma(d[0], d[1], -left) - fma(d[2], d[3], -right);
        return (err > 0) - (err < 0);
    }

    /* Otherwise (d0 + e0)(d1 + e1) - (d2 + e2)(d3 + e3) is eight products,
     * each one its rounded value plus its rounding error (fma). Add those up,
     * keeping each sum's rounding error as a separate part. */
    const double xs[8] = {d[0], d[0], e[0], e[0], -d[2], -d[2], -e[2], -e[2]};
    const double ys[8] = {d[1], e[1], d[1], e[1], d[3], e[3], d[3], e[3]};
    double parts[16];
    int n = 0;
    for (int i = 0; i < 8; i++) {
        const double product = xs[i] * ys[i];
        const double terms[2] = {fma(xs[i], ys[i], -product), product};
        for (int k = 0; k < 2; k++) {
            double sum = terms[k];
            int m = 0;
            for (int j = 0; j < n; j++) {
                const double s = sum + parts[j];
                const double bv = s - sum;
                const double err = (sum - (s - bv)) + (parts[j] - bv);
                if (err != 0) {
                    parts[m++] = err;
                }
                sum = s;
            }
            if (sum != 0) {
                parts[m++] = sum;
            }
            n = m;
        }
    }

    /* The parts grow in size and don't overlap, so the last one has the sign
     * of the total */
    return n ? (parts[n - 1] > 0) - (parts[n - 1] < 0) : 0;
}

static inline int
pgCollision_LineLine(pgLineBase *A, pgLineBase *B)
{
    /* Infinite or NaN coordinates would read as "on the line" below */
    if (!isfinite(A->ax + A->ay + A->bx + A->by + B->ax + B->ay + B->bx +
                  B->by)) {
        return 0;
    }

    /* Apart when one line's ends are both strictly on the same side of the
     * other line */
    const int a1 = _pg_orientation(A->ax, A->ay, A->bx, A->by, B->ax, B->ay);
    const int a2 = _pg_orientation(A->ax, A->ay, A->bx, A->by, B->bx, B->by);
    if (a1 * a2 > 0) {
        return 0;
    }
    const int b1 = _pg_orientation(B->ax, B->ay, B->bx, B->by, A->ax, A->ay);
    const int b2 = _pg_orientation(B->ax, B->ay, B->bx, B->by, A->bx, A->by);
    if (b1 * b2 > 0) {
        return 0;
    }
    if (a1 || a2 || b1 || b2) {
        return 1;
    }

    /* All four points are on one straight line (or a line has no length):
     * they touch where their bounding boxes overlap */
    return MIN(A->ax, A->bx) <= MAX(B->ax, B->bx) &&
           MIN(B->ax, B->bx) <= MAX(A->ax, A->bx) &&
           MIN(A->ay, A->by) <= MAX(B->ay, B->by) &&
           MIN(B->ay, B->by) <= MAX(A->ay, A->by);
}

static inline int
pgIntersection_CircleCircle(pgCircleBase *A, pgCircleBase *B,
                            double *intersections)
{
    double dx = B->x - A->x;
    double dy = B->y - A->y;
    double d2 = dx * dx + dy * dy;
    double r_sum = A->r + B->r;
    double r_diff = A->r - B->r;
    double r_sum2 = r_sum * r_sum;
    double r_diff2 = r_diff * r_diff;

    if (d2 > r_sum2 || d2 < r_diff2) {
        return 0;
    }

    if (double_compare(d2, 0) && double_compare(A->r, B->r)) {
        return 0;
    }

    double d = sqrt(d2);
    double a = (d2 + A->r * A->r - B->r * B->r) / (2 * d);
    double h = sqrt(A->r * A->r - a * a);

    double xm = A->x + a * (dx / d);
    double ym = A->y + a * (dy / d);

    double xs1 = xm + h * (dy / d);
    double ys1 = ym - h * (dx / d);
    double xs2 = xm - h * (dy / d);
    double ys2 = ym + h * (dx / d);

    if (double_compare(d2, r_sum2) || double_compare(d2, r_diff2)) {
        intersections[0] = xs1;
        intersections[1] = ys1;
        return 1;
    }

    intersections[0] = xs1;
    intersections[1] = ys1;
    intersections[2] = xs2;
    intersections[3] = ys2;
    return 2;
}

#endif  // PYGAME_CE_GEOMETRY_COMMON_H
