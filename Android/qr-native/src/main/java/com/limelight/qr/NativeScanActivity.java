package com.limelight.qr;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.ImageFormat;
import android.graphics.SurfaceTexture;
import android.hardware.Camera;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;


import java.io.IOException;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

/** Original camera UI shared by LinkDesk clients. No pairing, persistence, networking or intent dispatch. */
@SuppressWarnings("deprecation")
public abstract class NativeScanActivity extends Activity implements TextureView.SurfaceTextureListener {
    protected String scanBrand() { return getString(R.string.scan_tag); }

    /** Only for a local, strict parser, never an intent resolver. */
    protected abstract void reviewDecodedText(String text);
    protected final void showReviewMessage(String message) { status.setText(message); }

    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService worker = new ThreadPoolExecutor(1, 1,
            0L, TimeUnit.MILLISECONDS, new ArrayBlockingQueue<>(1), new ThreadPoolExecutor.DiscardOldestPolicy());
    private TextureView preview;
    private FrameLayout frame;
    private TextView status;
    private Button action;
    private Camera camera;
    private boolean requested, resumed, permissionPending;
    private int generation, width, height;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        if (android.os.Build.VERSION.SDK_INT < 24) { finish(); return; }
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        page.setBackgroundColor(Color.rgb(16, 24, 32));
        page.setFitsSystemWindows(true);
        int pad = dp(20);
        page.setPadding(pad, pad, pad, pad);
        TextView tag = text(scanBrand(), 15);
        tag.setTextColor(Color.rgb(147, 211, 211));
        page.addView(tag);
        page.addView(text(getString(R.string.scan_title), 26));
        page.addView(text(getString(R.string.scan_description), 16));
        frame = new FrameLayout(this);
        frame.setBackgroundColor(Color.BLACK);
        preview = new TextureView(this);
        preview.setVisibility(android.view.View.INVISIBLE);
        preview.setSurfaceTextureListener(this);
        frame.addView(preview, new FrameLayout.LayoutParams(-1, -1, Gravity.CENTER));
        LinearLayout.LayoutParams area = new LinearLayout.LayoutParams(-1, 0, 1);
        area.topMargin = dp(12);
        page.addView(frame, area);
        status = text(getString(R.string.scan_idle), 16);
        status.setAccessibilityLiveRegion(TextView.ACCESSIBILITY_LIVE_REGION_POLITE);
        page.addView(status);
        action = new Button(this);
        action.setText(getString(R.string.scan_start));
        action.setOnClickListener(v -> {
            if (requested) { stop(getString(R.string.scan_stopped)); return; }
            if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
                permissionPending = true;
                requestPermissions(new String[]{Manifest.permission.CAMERA}, 41);
            } else begin();
        });
        page.addView(action);
        setContentView(page);
    }

    private TextView text(String s, float sp) {
        TextView v = new TextView(this);
        v.setTextColor(Color.WHITE);
        v.setTextSize(sp);
        v.setText(s);
        v.setPadding(0, dp(4), 0, dp(4));
        return v;
    }

    private int dp(int n) { return Math.round(n * getResources().getDisplayMetrics().density); }

    @Override public void onRequestPermissionsResult(int code, String[] perms, int[] grants) {
        super.onRequestPermissionsResult(code, perms, grants);
        if (code != 41 || !permissionPending) return;
        permissionPending = false;
        if (grants.length == 1 && grants[0] == PackageManager.PERMISSION_GRANTED) begin();
        else stop(getString(R.string.scan_permission));
    }

    private void begin() {
        if (requested) return;
        requested = true;
        preview.setVisibility(android.view.View.VISIBLE);
        action.setText(getString(R.string.scan_stop));
        status.setText(getString(R.string.scan_guide));
        int token = generation;
        main.postDelayed(() -> { if (requested && token == generation) stop(getString(R.string.scan_timeout)); }, 45000);
        openIfReady();
    }

    private void openIfReady() {
        if (!resumed || !requested || camera != null || !preview.isAvailable()) return;
        try {
            int id = -1;
            Camera.CameraInfo info = new Camera.CameraInfo();
            for (int i = 0; i < Camera.getNumberOfCameras(); i++) {
                Camera.getCameraInfo(i, info);
                if (info.facing == Camera.CameraInfo.CAMERA_FACING_BACK) { id = i; break; }
            }
            if (id < 0) { stop(getString(R.string.scan_no_camera)); return; }
            camera = Camera.open(id);
            Camera.Parameters params = camera.getParameters();
            Camera.Size chosen = null;
            for (Camera.Size s : params.getSupportedPreviewSizes()) {
                if (QrLuma.validDimensions(s.width, s.height)
                        && (chosen == null || s.width * s.height > chosen.width * chosen.height)) chosen = s;
            }
            if (chosen == null) { stop(getString(R.string.scan_size)); return; }
            width = chosen.width;
            height = chosen.height;
            params.setPreviewSize(width, height);
            params.setPreviewFormat(ImageFormat.NV21);
            List<String> modes = params.getSupportedFocusModes();
            if (modes != null && modes.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE))
                params.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE);
            camera.setParameters(params);
            int rotation = getWindowManager().getDefaultDisplay().getRotation();
            int screenDegrees = rotation == Surface.ROTATION_90 ? 90 : rotation == Surface.ROTATION_180 ? 180 :
                    rotation == Surface.ROTATION_270 ? 270 : 0;
            int degrees = (info.orientation - screenDegrees + 360) % 360;
            camera.setDisplayOrientation(degrees);
            int w = degrees % 180 == 0 ? width : height;
            int h = degrees % 180 == 0 ? height : width;
            float scale = Math.min(frame.getWidth() / (float) w, frame.getHeight() / (float) h);
            if (scale > 0) preview.setLayoutParams(new FrameLayout.LayoutParams(
                    Math.max(1, Math.round(w * scale)), Math.max(1, Math.round(h * scale)), Gravity.CENTER));
            camera.setErrorCallback((error, src) -> { if (src == camera) stop(getString(R.string.scan_unavailable)); });
            camera.setPreviewTexture(preview.getSurfaceTexture());
            camera.startPreview();
            nextFrame(generation);
        } catch (RuntimeException | IOException ex) { stop(getString(R.string.scan_open_error)); }
    }

    private void nextFrame(int token) {
        if (token != generation || camera == null) return;
        try {
            camera.setOneShotPreviewCallback((data, source) -> {
                if (source != camera || generation != token) return;
                int w = width, h = height;
                worker.execute(() -> {
                    String scanned = null;
                    boolean failed = false;
                    try { scanned = QrLuma.read(data, w, h); }
                    catch (RuntimeException ex) { failed = true; }
                    final String outcome = scanned;
                    final boolean decodeFailure = failed;
                    main.post(() -> {
                        if (generation != token || camera == null) return;
                        if (decodeFailure) stop(getString(R.string.scan_invalid_frame));
                        else if (outcome == null) main.postDelayed(() -> nextFrame(token), 180);
                        else {
                            stop(null); // Release camera before reporting anything to the owner.
                            reviewDecodedText(outcome);
                        }
                    });
                });
            });
        } catch (RuntimeException ex) { stop(getString(R.string.scan_interrupted)); }
    }

    private void stop(String message) {
        generation++;
        requested = false;
        main.removeCallbacksAndMessages(null);
        Camera old = camera;
        camera = null;
        if (old != null) {
            try { old.setOneShotPreviewCallback(null); } catch (RuntimeException ignored) {}
            try { old.stopPreview(); } catch (RuntimeException ignored) {}
            try { old.release(); } catch (RuntimeException ignored) {}
        }
        if (preview != null) preview.setVisibility(android.view.View.INVISIBLE);
        if (action != null) action.setText(getString(R.string.scan_start));
        if (message != null) status.setText(message);
    }

    @Override protected void onResume() { super.onResume(); resumed = true; openIfReady(); }
    @Override protected void onPause() {
        resumed = false;
        if (requested || camera != null) stop(getString(R.string.scan_resume));
        super.onPause();
    }
    @Override protected void onDestroy() { stop(null); worker.shutdownNow(); super.onDestroy(); }
    @Override public void onSurfaceTextureAvailable(SurfaceTexture texture, int w, int h) { openIfReady(); }
    @Override public boolean onSurfaceTextureDestroyed(SurfaceTexture surface) {
        if (requested || camera != null) stop(getString(R.string.scan_closed));
        return true;
    }
    @Override public void onSurfaceTextureSizeChanged(SurfaceTexture s, int w, int h) {}
    @Override public void onSurfaceTextureUpdated(SurfaceTexture s) {}
}
