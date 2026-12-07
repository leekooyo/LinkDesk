#include <assert.h>
#include <stdio.h>
#include "../Limelight/Input/LDTabletGesture.h"

static void check_clicks(void) {
    LDTabletGesture g = {0};
    assert(LDTabletBegin(&g, 30, 40, 10, 1, true) == LDTabletPosition);
    assert(LDTabletSample(&g, 38, 40, 10.649, true, true) ==
           (LDTabletPosition | LDTabletLeftClick));
    assert(LDTabletSample(&g, 38, 40, 10.7, true, true) == 0);

    LDTabletBegin(&g, 30, 40, 20, 1, true);
    assert(LDTabletSample(&g, 30, 40, 20.64, true, false) == LDTabletPosition);
    assert(LDTabletSample(&g, 30, 40, 20.650, true, false) ==
           (LDTabletPosition | LDTabletRightClick));
    assert(LDTabletSample(&g, 30, 40, 21, true, false) == LDTabletPosition);
    assert(LDTabletSample(&g, 60, 40, 22, true, true) == LDTabletPosition);

    // Touch up arrives after the deadline before the scheduled timer can run.
    LDTabletBegin(&g, 0, 0, 30, 1, true);
    assert(LDTabletSample(&g, 0, 0, 30.650, true, true) ==
           (LDTabletPosition | LDTabletRightClick));
    assert(LDTabletSample(&g, 0, 0, 31, true, false) == 0);
}

static void check_motion(void) {
    LDTabletGesture g = {0};
    LDTabletBegin(&g, 10, 10, 0, 1, true);
    // Diagonal movement can clear the radial tolerance.
    assert(LDTabletSample(&g, 16, 16, 0.4, true, false) == LDTabletPosition);
    assert(LDTabletSample(&g, 16, 16, 1, true, false) == LDTabletPosition);
    assert(LDTabletSample(&g, 10, 10, 2, true, true) == LDTabletPosition);
    // The first out-of-tolerance point can arrive in the up event.
    LDTabletBegin(&g, 10, 10, 3, 1, true);
    assert(LDTabletSample(&g, 18.01, 10, 3.2, true, true) == LDTabletPosition);
}

static void check_cancellation(void) {
    LDTabletGesture g = {0};
    assert(LDTabletBegin(&g, 0, 0, 0, 1, false) == 0);
    assert(LDTabletSample(&g, 10, 10, 0.2, true, true) == 0);
    LDTabletBegin(&g, 10, 10, 1, 1, true);
    assert(LDTabletSample(&g, 11, 10, 1.05, false, false) == 0);
    assert(LDTabletSample(&g, 10, 10, 1.1, true, true) == 0);
    LDTabletBegin(&g, 10, 10, 2, 1, true);
    assert(LDTabletBegin(&g, 12, 12, 2.2, 2, true) == 0);
    assert(LDTabletSample(&g, 10, 10, 2.8, true, false) == 0);
    assert(LDTabletSample(&g, 10, 10, 2.9, true, true) == 0);
    LDTabletBegin(&g, 10, 10, 3, 1, true);
    LDTabletCancel(&g);
    assert(LDTabletSample(&g, 10, 10, 3.8, true, true) == 0);
    assert(LDTabletBegin(&g, 10, 10, 4, 1, true) == LDTabletPosition);
}

static void check_video_coordinates(void) {
    short x, y;
    assert(LDTabletMapPoint(20, 50, 800, 450, 20, 50, &x, &y) && x == 0 && y == 0);
    assert(LDTabletMapPoint(20, 50, 800, 450, 819.99, 499.99, &x, &y));
    assert(x == LDTabletReferenceSize - 1 && y == LDTabletReferenceSize - 1);
    assert(LDTabletMapPoint(20, 50, 800, 450, 420, 275, &x, &y));
    assert(x == LDTabletReferenceSize / 2 && y == LDTabletReferenceSize / 2);
    assert(!LDTabletMapPoint(20, 50, 800, 450, 820, 100, &x, &y));
    assert(!LDTabletMapPoint(20, 50, 800, 450, 200, 500, &x, &y));
    assert(!LDTabletMapPoint(20, 50, 800, 450, 19.99, 200, &x, &y));
    assert(!LDTabletMapPoint(20, 50, 800, 450, 400, 49.99, &x, &y));
    assert(!LDTabletMapPoint(20, 50, 0, 0, 20, 50, &x, &y));
    assert(LDTabletMapPoint(0, 80, 480, 320, 240, 240, &x, &y));
    assert(x == LDTabletReferenceSize / 2 && y == LDTabletReferenceSize / 2);
}

int main(void) {
    check_clicks();
    check_motion();
    check_cancellation();
    check_video_coordinates();
    puts("Tablet gesture timing, motion, cancellation and coordinates passed.");
    return 0;
}
