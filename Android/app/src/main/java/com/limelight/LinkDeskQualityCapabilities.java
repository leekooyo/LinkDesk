package com.limelight;

import android.app.Activity;
import android.graphics.Point;
import android.media.MediaCodecInfo;
import android.media.MediaCodecList;
import android.os.Build;
import android.view.Display;

import com.limelight.preferences.PreferenceConfiguration;

/** Intersect modes reported by this screen and the decoder used by the current stream. */
final class LinkDeskQualityCapabilities {
    private static final int[] RATES = {30, 60, 90, 120};
    private static final String[] CLIENT_SIZES = {
            PreferenceConfiguration.RES_360P, PreferenceConfiguration.RES_480P,
            PreferenceConfiguration.RES_720P, PreferenceConfiguration.RES_1080P,
            PreferenceConfiguration.RES_1440P, PreferenceConfiguration.RES_4K
    };

    static LinkDeskQuality.Options read(Activity activity, LinkDeskQuality.Values current,
                                        String decoderName, String mime) {
        LinkDeskQuality.Options options = new LinkDeskQuality.Options(current);
        if (decoderName == null || mime == null) return options;
        try {
            MediaCodecInfo.VideoCapabilities decoder = findDecoder(decoderName, mime);
            if (decoder == null) return options;
            Display display = activity.getWindowManager().getDefaultDisplay();
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                for (Display.Mode mode : display.getSupportedModes()) {
                    addDisplay(options, decoder, mode.getPhysicalWidth(), mode.getPhysicalHeight(),
                            mode.getRefreshRate(), current);
                }
            } else {
                Point size = new Point();
                display.getRealSize(size);
                addDisplay(options, decoder, size.x, size.y, display.getRefreshRate(), current);
            }
        } catch (RuntimeException unavailable) {
            // Some vendor codec/display services fail during a configuration change.
            // Keep the active combination and the options already confirmed.
        }
        return options;
    }

    private static MediaCodecInfo.VideoCapabilities findDecoder(String name, String mime) {
        MediaCodecInfo[] codecs = new MediaCodecList(MediaCodecList.ALL_CODECS).getCodecInfos();
        for (MediaCodecInfo codec : codecs) {
            if (!codec.isEncoder() && codec.getName().equals(name)) {
                return codec.getCapabilitiesForType(mime).getVideoCapabilities();
            }
        }
        return null;
    }

    private static void addDisplay(LinkDeskQuality.Options options, MediaCodecInfo.VideoCapabilities decoder,
                                   int physicalWidth, int physicalHeight, float hz, LinkDeskQuality.Values current) {
        int width = Math.max(physicalWidth, physicalHeight);
        int height = Math.min(physicalWidth, physicalHeight);
        for (String standard : CLIENT_SIZES) {
            String[] dimensions = standard.split("x");
            int w = Integer.parseInt(dimensions[0]), h = Integer.parseInt(dimensions[1]);
            if (w <= width && h <= height) addRates(options, decoder, w, h, hz);
        }
        addRates(options, decoder, width, height, hz);
        if (Math.max(current.width, current.height) <= width && Math.min(current.width, current.height) <= height) {
            addRates(options, decoder, current.width, current.height, hz);
        }
    }

    private static void addRates(LinkDeskQuality.Options options, MediaCodecInfo.VideoCapabilities decoder,
                                 int width, int height, float hz) {
        for (int fps : RATES) {
            if (Math.round(hz) >= fps && decoder.areSizeAndRateSupported(width, height, fps)) {
                options.add(width, height, fps);
            }
        }
    }
}
