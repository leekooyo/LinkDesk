package com.limelight.utils;

/**
 * An untrusted, structurally valid QR invitation, not proof of the host's identity or approval.
 * Parsing is deliberately detached from the Android UI, host database and network stack.
 * Do not use an invitation or its certificate fingerprint as a pairing credential.
 */
public final class LinkDeskQrInvitation {
    private static final String PREFIX = "linkdesk-pair:1:";
    private static final int ID_START = PREFIX.length();
    private static final int ID_END = ID_START + 32;
    private static final int PIN_START = ID_END + 1;
    private static final int PIN_END = PIN_START + 64;
    private static final int EXPIRY_START = PIN_END + 1;
    private static final int WIRE_LENGTH = EXPIRY_START + 10;
    private static final long MAX_TTL_SECONDS = 120;

    public enum Reason { MALFORMED, EXPIRED, TOO_FAR_IN_FUTURE, INVALID_CLOCK }

    public static final class InvalidInvitation extends Exception {
        public final Reason reason;

        private InvalidInvitation(Reason reason) {
            super(reason.name()); // Never copy the input, identifiers or pins into errors.
            this.reason = reason;
        }
    }

    public final String inviteId;
    public final String certificateSha256;
    public final long expiresAtSeconds;

    private LinkDeskQrInvitation(String inviteId, String certificateSha256, long expiresAtSeconds) {
        this.inviteId = inviteId;
        this.certificateSha256 = certificateSha256;
        this.expiresAtSeconds = expiresAtSeconds;
    }

    private static boolean isLowerHex(String text, int from, int to) {
        for (int i = from; i < to; ++i) {
            char ch = text.charAt(i);
            if (!(ch >= '0' && ch <= '9') && !(ch >= 'a' && ch <= 'f')) return false;
        }
        return true;
    }

    /** Accepts only exact canonical ASCII and a remaining lifetime in [1,120] seconds. */
    public static LinkDeskQrInvitation parse(String text, long nowEpochSeconds) throws InvalidInvitation {
        if (text == null || text.length() != WIRE_LENGTH || !text.startsWith(PREFIX)
                || text.charAt(ID_END) != ':' || text.charAt(PIN_END) != ':'
                || !isLowerHex(text, ID_START, ID_END) || !isLowerHex(text, PIN_START, PIN_END)) {
            throw new InvalidInvitation(Reason.MALFORMED);
        }
        long expiry = 0;
        for (int i = EXPIRY_START; i < WIRE_LENGTH; ++i) {
            char digit = text.charAt(i);
            if (digit < '0' || digit > '9') throw new InvalidInvitation(Reason.MALFORMED);
            expiry = expiry * 10 + (digit - '0');
        }
        if (nowEpochSeconds < 0) throw new InvalidInvitation(Reason.INVALID_CLOCK);
        if (expiry <= nowEpochSeconds) throw new InvalidInvitation(Reason.EXPIRED);
        if (expiry - nowEpochSeconds > MAX_TTL_SECONDS) throw new InvalidInvitation(Reason.TOO_FAR_IN_FUTURE);
        return new LinkDeskQrInvitation(text.substring(ID_START, ID_END),
                text.substring(PIN_START, PIN_END), expiry);
    }
}
