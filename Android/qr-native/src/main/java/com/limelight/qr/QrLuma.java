package com.limelight.qr;

import com.google.zxing.BinaryBitmap;
import com.google.zxing.PlanarYUVLuminanceSource;
import com.google.zxing.ReaderException;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;


/** Reads the first (luma) plane of a bounded preview. No intents, files, logging or I/O. */
public final class QrLuma {
    public static final int MAX_SIDE = 1280;
    public static final int MAX_PIXELS = 1280 * 720;

    public static boolean validDimensions(int w, int h) {
        return w > 0 && h > 0 && w <= MAX_SIDE && h <= MAX_SIDE && w * h <= MAX_PIXELS;
    }

    /** Returns null for no readable QR. Returns untrusted text: callers must validate it and never open or log it. */
    public static String read(byte[] frame, int w, int h) {
        if (frame == null || !validDimensions(w, h) || frame.length < w * h) return null;
        PlanarYUVLuminanceSource luma = new PlanarYUVLuminanceSource(frame, w, h, 0, 0, w, h, false);
        try {
            return new QRCodeReader().decode(
                    new BinaryBitmap(new HybridBinarizer(luma))).getText();
        } catch (ReaderException noReadableQr) {
            return null;
        }
    }
    private QrLuma() {}
}
