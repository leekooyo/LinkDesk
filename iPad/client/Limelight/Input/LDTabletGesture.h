// LinkDesk iPad additions. GPL-3.0-or-later.
#ifndef LD_TABLET_GESTURE_H
#define LD_TABLET_GESTURE_H

#include <stdbool.h>
#include <stddef.h>

enum { LDTabletReferenceSize = 32767 };
static const double LDTabletHoldTime = 0.650;
static const double LDTabletTolerance = 8.0;

typedef enum {
    LDTabletIdle, LDTabletPending, LDTabletMoving, LDTabletRightClicked
} LDTabletPhase;

typedef struct {
    LDTabletPhase phase;
    double originX, originY, deadline;
} LDTabletGesture;

enum {
    LDTabletPosition = 1, LDTabletLeftClick = 2, LDTabletRightClick = 4
};

static inline void LDTabletCancel(LDTabletGesture *g) {
    g->phase = LDTabletIdle;
}

// Called only for a new finger-down event. Remaining fingers never become a new gesture.
static inline unsigned LDTabletBegin(LDTabletGesture *g, double x, double y, double time,
                                     size_t fingerCount, bool inside) {
    if (fingerCount != 1 || !inside) {
        LDTabletCancel(g);
        return 0;
    }
    g->phase = LDTabletPending;
    g->originX = x;
    g->originY = y;
    g->deadline = time + LDTabletHoldTime;
    return LDTabletPosition;
}

static inline unsigned LDTabletSample(LDTabletGesture *g, double x, double y, double time,
                                      bool inside, bool ending) {
    if (g->phase == LDTabletIdle || !inside) {
        LDTabletCancel(g);
        return 0;
    }
    unsigned actions = LDTabletPosition;
    if (g->phase == LDTabletPending) {
        double dx = x - g->originX, dy = y - g->originY;
        if (dx * dx + dy * dy > LDTabletTolerance * LDTabletTolerance) {
            g->phase = LDTabletMoving;
        } else if (time >= g->deadline) {
            g->phase = LDTabletRightClicked;
            actions |= LDTabletRightClick;
        } else if (ending) {
            actions |= LDTabletLeftClick;
        }
    }
    if (ending) LDTabletCancel(g);
    return actions;
}

static inline short LDTabletMapAxis(double offset, double size) {
    // The outer half-point selects the corresponding edge of the remote desktop.
    if (offset < 0.5) return 0;
    if (offset >= size - 0.5) return LDTabletReferenceSize - 1;
    return (short)(offset / size * (LDTabletReferenceSize - 1) + 0.5);
}

static inline bool LDTabletMapPoint(double left, double top, double width, double height,
                                    double x, double y, short *hostX, short *hostY) {
    if (!(x >= left && x < left + width && y >= top && y < top + height)) return false;
    *hostX = LDTabletMapAxis(x - left, width);
    *hostY = LDTabletMapAxis(y - top, height);
    return true;
}

#endif
