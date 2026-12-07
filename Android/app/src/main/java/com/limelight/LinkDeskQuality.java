package com.limelight;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.SortedSet;
import java.util.TreeSet;
import java.util.regex.Pattern;

/** A display-page draft. Only the caller of the editor can commit a snapshot. */
public final class LinkDeskQuality {
    public enum Mode { AUTO, HD, ULTRA, ORIGINAL, CUSTOM }

    public static final class Values {
        public final int width, height, fps, bitrateKbps;
        public final Mode mode;

        public Values(int width, int height, int fps, int bitrateKbps) {
            this(width, height, fps, bitrateKbps, Mode.CUSTOM);
        }

        public Values(int width, int height, int fps, int bitrateKbps, Mode mode) {
            this.width = width;
            this.height = height;
            this.fps = fps;
            this.bitrateKbps = bitrateKbps;
            this.mode = mode;
        }
    }

    interface AutoRate { int recommend(int width, int height, int fps); }

    static final class Size {
        final int width, height;
        final SortedSet<Integer> rates = new TreeSet<>();

        Size(int width, int height) {
            this.width = width;
            this.height = height;
        }
    }

    static final class Options {
        private final List<Size> sizes = new ArrayList<>();

        Options(Values current) { add(current.width, current.height, current.fps); }

        private Size find(int width, int height) {
            for (Size size : sizes) {
                if (size.width == width && size.height == height) return size;
            }
            return null;
        }

        void add(int width, int height, int fps) {
            Size size = find(width, height);
            if (size == null) {
                size = new Size(width, height);
                sizes.add(size);
            }
            size.rates.add(fps);
        }

        List<Size> sizes() { return Collections.unmodifiableList(sizes); }
    }

    private static final Pattern NUMBER = Pattern.compile("(?:[0-9]+(?:[.][0-9]+)?|[.][0-9]+)");
    private final Values original;
    private final AutoRate autoRate;
    final Options options;
    private Size size;
    private int fps, bitrateKbps, customKbps;
    private Mode mode;

    LinkDeskQuality(Values current, Options options, AutoRate autoRate) {
        this.original = current;
        this.options = options;
        this.autoRate = autoRate;
        size = options.find(current.width, current.height);
        fps = current.fps;
        bitrateKbps = customKbps = current.bitrateKbps;
        mode = current.mode;
    }

    Size size() { return size; }

    public Values target() { return new Values(size.width, size.height, fps, bitrateKbps, mode); }

    boolean changed() {
        return size.width != original.width || size.height != original.height ||
                fps != original.fps || bitrateKbps != original.bitrateKbps;
    }

    boolean selectSize(int width, int height) {
        Size next = options.find(width, height);
        if (next == null) return false;
        if (!next.rates.contains(fps)) {
            int best = next.rates.first();
            for (int rate : next.rates) {
                if (Math.abs(rate - fps) < Math.abs(best - fps)) best = rate;
            }
            fps = best;
        }
        size = next;
        selectMode(mode);
        return true;
    }

    boolean selectFps(int value) {
        if (!size.rates.contains(value)) return false;
        fps = value;
        selectMode(mode);
        return true;
    }

    void selectMode(Mode selection) {
        mode = selection;
        switch (mode) {
            case AUTO: bitrateKbps = autoRate.recommend(size.width, size.height, fps); break;
            case HD: bitrateKbps = 8000; break;
            case ULTRA: bitrateKbps = 14000; break;
            case ORIGINAL: bitrateKbps = 30000; break;
            case CUSTOM: bitrateKbps = customKbps; break;
        }
    }

    boolean custom(String mbps) {
        if (mbps.length() > 16 || !NUMBER.matcher(mbps).matches()) return false;
        BigDecimal kbps = new BigDecimal(mbps).movePointRight(3);
        if (kbps.compareTo(BigDecimal.valueOf(500)) < 0 ||
                kbps.compareTo(BigDecimal.valueOf(150000)) > 0 ||
                kbps.remainder(BigDecimal.valueOf(500)).signum() != 0) return false;
        customKbps = kbps.intValueExact();
        selectMode(Mode.CUSTOM);
        return true;
    }

    static String mbps(int kbps) {
        return BigDecimal.valueOf(kbps, 3).stripTrailingZeros().toPlainString();
    }

    static String mbPerMinute(int kbps) {
        return BigDecimal.valueOf(kbps).multiply(new BigDecimal("0.0075"))
                .setScale(2, RoundingMode.HALF_UP).stripTrailingZeros().toPlainString();
    }
}
