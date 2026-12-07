package com.limelight.binding.input.touch;

import java.util.ArrayList;
import java.util.List;

/** Standalone JDK regression test, independent of the Android SDK. */
public final class TabletGestureTest implements TabletGesture.Output {
    private final TabletGesture gesture = new TabletGesture(2, this);
    private final List<String> events = new ArrayList<>();
    private int checks;

    public void position(float x, float y) {
        events.add("@" + (int)x + "," + (int)y);
    }

    public void click(boolean right) {
        events.add(right ? "right" : "left");
    }

    private void expect(String... expected) {
        if (!events.equals(List.of(expected))) {
            throw new AssertionError("Expected " + List.of(expected) + ", got " + events);
        }
        events.clear();
        checks++;
    }

    private void down() {
        gesture.down(3, 50, 50, 100, 100, 0);
        expect("@50,50");
    }

    private void run() {
        down();
        gesture.move(3, 66, 50, 100, 100); // Exactly 8 dp on a 2x display.
        gesture.hold(649);
        gesture.up(3, 52, 50, 100, 100, 649);
        gesture.hold(900);
        expect("@66,50", "@52,50", "left");

        down();
        gesture.move(3, 62, 62, 100, 100); // Diagonal exceeds the radial threshold.
        gesture.move(3, 50, 50, 100, 100);
        gesture.hold(650);
        gesture.up(3, 50, 50, 100, 100, 900);
        expect("@62,62", "@50,50", "@50,50");

        down();
        gesture.up(3, 67, 50, 100, 100, 150); // First substantial motion is on UP.
        expect("@67,50");

        down();
        gesture.hold(650);
        gesture.hold(750);
        gesture.up(3, 52, 50, 100, 100, 800);
        expect("right", "@52,50");

        down();
        gesture.up(3, 50, 50, 100, 100, 650); // UP queued ahead of the timer.
        gesture.hold(700);
        expect("@50,50", "right");

        down();
        gesture.cancel(); // Multi-touch, overlay, mode switch or stream pause.
        gesture.hold(650);
        gesture.up(3, 50, 50, 100, 100, 800);
        expect();

        gesture.down(3, 100, 50, 100, 100, 0); // Outside right edge.
        gesture.move(3, 99, 50, 100, 100);
        gesture.up(3, 99, 50, 100, 100, 120);
        expect();

        down();
        gesture.move(3, 50, -1, 100, 100);
        gesture.hold(650);
        gesture.up(3, 50, 50, 100, 100, 800);
        expect();

        down();
        gesture.move(4, 50, 50, 100, 100);
        gesture.up(3, 50, 50, 100, 100, 120);
        expect();
        System.out.println("Tablet gestures passed (" + checks + " event sequence checks)");
    }

    public static void main(String[] args) {
        new TabletGestureTest().run();
    }
}
