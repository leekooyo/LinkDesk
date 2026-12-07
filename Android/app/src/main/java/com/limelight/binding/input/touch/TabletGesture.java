package com.limelight.binding.input.touch;

/** Interprets one contact in video-local pixels. All methods run on the UI thread. */
final class TabletGesture {
    static final long HOLD_MS = 650;

    interface Output {
        void position(float x, float y);
        void click(boolean right);
    }

    private final Output output;
    private final float slopSquared;
    private int pointer = -1;
    private float startX, startY;
    private boolean canClick;
    private long deadline;

    TabletGesture(float density, Output output) {
        this.output = output;
        float slop = 8 * density;
        this.slopSquared = slop * slop;
    }

    boolean down(int id, float x, float y, int width, int height, long time) {
        cancel();
        if (!inside(x, y, width, height)) {
            return false;
        }
        pointer = id;
        startX = x;
        startY = y;
        canClick = true;
        deadline = time + HOLD_MS;
        output.position(x, y);
        return true;
    }

    private boolean inside(float x, float y, int width, int height) {
        return x >= 0 && x < width && y >= 0 && y < height;
    }

    void move(int id, float x, float y, int width, int height) {
        if (pointer != id || !inside(x, y, width, height)) {
            cancel();
            return;
        }
        float dx = x - startX;
        float dy = y - startY;
        if (dx * dx + dy * dy > slopSquared) {
            canClick = false;
        }
        output.position(x, y);
    }

    void hold(long now) {
        if (canClick && now >= deadline) {
            canClick = false;
            output.click(true);
        }
    }

    void up(int id, float x, float y, int width, int height, long time) {
        move(id, x, y, width, height);
        if (canClick) {
            output.click(time >= deadline);
        }
        cancel();
    }

    void cancel() {
        pointer = -1;
        canClick = false;
    }
}
