package com.limelight.utils;

/** Time bounds only, never host identity or authority. Never serialize this UI notice. */
public final class QrPendingNotice {
    public static final String EXPIRY = "com.limelight.qr.expiry";
    public static final String DEADLINE = "com.limelight.qr.elapsedDeadline";
    private static final long MAX_MS = 120_000;
    private final long expirySeconds;
    public final long elapsedDeadlineMs;

    private QrPendingNotice(long expirySeconds, long deadline) {
        this.expirySeconds = expirySeconds;
        this.elapsedDeadlineMs = deadline;
    }

    private static long wallRemaining(long expirySeconds, long wallMs) {
        if (expirySeconds < 0 || expirySeconds > 9_999_999_999L || wallMs < 0) return 0;
        long delta = expirySeconds * 1000 - wallMs;
        return delta > 0 && delta <= MAX_MS ? delta : 0;
    }

    public static QrPendingNotice fromScan(long expirySeconds, long wallMs, long elapsedMs) {
        long remaining = wallRemaining(expirySeconds, wallMs);
        if (remaining == 0 || elapsedMs < 0 || elapsedMs > Long.MAX_VALUE - remaining) return null;
        return new QrPendingNotice(expirySeconds, elapsedMs + remaining);
    }

    public static QrPendingNotice fromResult(long expirySeconds, long deadline, long wallMs, long elapsedMs) {
        QrPendingNotice result = new QrPendingNotice(expirySeconds, deadline);
        return result.remainingSeconds(wallMs, elapsedMs) == 0 ? null : result;
    }

    public long remainingSeconds(long wallMs, long elapsedMs) {
        if (elapsedMs < 0 || elapsedDeadlineMs <= elapsedMs) return 0;
        long elapsedRemaining = elapsedDeadlineMs - elapsedMs;
        if (elapsedRemaining > MAX_MS) return 0;
        return (Math.min(wallRemaining(expirySeconds, wallMs), elapsedRemaining) + 999) / 1000;
    }
}
