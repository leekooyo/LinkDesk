package com.limelight.binding.input.touch;

import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.View;

import com.limelight.nvstream.NvConnection;
import com.limelight.nvstream.input.MouseButtonPacket;

public final class LinkDeskTabletTouch {
    private final View video;
    private final Handler timer = new Handler(Looper.getMainLooper());
    private final TabletGesture gesture;
    private final Runnable longPress;
    private final int[] sourceOrigin = new int[2];
    private final int[] videoOrigin = new int[2];

    public LinkDeskTabletTouch(final NvConnection connection, final View video) {
        this.video = video;
        gesture = new TabletGesture(video.getResources().getDisplayMetrics().density, new TabletGesture.Output() {
            @Override
            public void position(float x, float y) {
                connection.sendMousePosition((short)x, (short)y, (short)video.getWidth(), (short)video.getHeight());
            }

            @Override
            public void click(boolean right) {
                byte button = right ? MouseButtonPacket.BUTTON_RIGHT : MouseButtonPacket.BUTTON_LEFT;
                connection.sendMouseButtonDown(button);
                connection.sendMouseButtonUp(button);
            }
        });
        longPress = () -> gesture.hold(SystemClock.uptimeMillis());
    }

    public void cancel() {
        timer.removeCallbacks(longPress);
        gesture.cancel();
    }

    public boolean onTouch(View source, MotionEvent event) {
        int action = event.getActionMasked();
        if (source == null || event.getPointerCount() != 1 || action == MotionEvent.ACTION_CANCEL ||
                (Build.VERSION.SDK_INT >= 33 && (event.getFlags() & MotionEvent.FLAG_CANCELED) != 0)) {
            cancel();
            return true;
        }

        // Events in the letterbox come from the background sibling of the video surface.
        int offsetX = 0, offsetY = 0;
        if (source != video) {
            source.getLocationInWindow(sourceOrigin);
            video.getLocationInWindow(videoOrigin);
            offsetX = sourceOrigin[0] - videoOrigin[0];
            offsetY = sourceOrigin[1] - videoOrigin[1];
        }
        int width = video.getWidth();
        int height = video.getHeight();
        float x = event.getX() + offsetX;
        float y = event.getY() + offsetY;
        int id = event.getPointerId(0);
        long time = event.getEventTime();
        switch (action) {
            case MotionEvent.ACTION_DOWN:
                cancel();
                if (gesture.down(id, x, y, width, height, time)) {
                    timer.postAtTime(longPress, time + TabletGesture.HOLD_MS);
                }
                break;
            case MotionEvent.ACTION_MOVE:
            case MotionEvent.ACTION_UP:
                // Include batched excursions even when the last sample is back at the start.
                for (int i = 0; i < event.getHistorySize(); i++) {
                    gesture.move(id, event.getHistoricalX(0, i) + offsetX,
                            event.getHistoricalY(0, i) + offsetY, width, height);
                }
                if (action == MotionEvent.ACTION_UP) {
                    timer.removeCallbacks(longPress);
                    gesture.up(id, x, y, width, height, time);
                } else {
                    gesture.move(id, x, y, width, height);
                }
                break;
            default:
                cancel();
        }
        return true;
    }
}
