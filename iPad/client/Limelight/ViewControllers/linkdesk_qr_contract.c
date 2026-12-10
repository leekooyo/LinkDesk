#include "linkdesk_qr_contract.h"
#include <string.h>

enum {
    ID_START = 16, PIN_SEPARATOR = ID_START + 32, PIN_START = PIN_SEPARATOR + 1,
    EXP_SEPARATOR = PIN_START + 64, EXP_START = EXP_SEPARATOR + 1,
    WIRE_LENGTH = EXP_START + 10, MAX_TTL_SECONDS = 120
};
static const uint8_t prefix[] = "linkdesk-pair:1:";
_Static_assert(sizeof prefix - 1 == ID_START && WIRE_LENGTH == 124, "wire layout");

static int nibble(uint8_t ch) {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
    return -1;
}
static int lower_hex(const uint8_t *s, uint8_t *dst, size_t n) {
    size_t i;
    for (i = 0; i < n; ++i) {
        int hi = nibble(s[2 * i]), lo = nibble(s[2 * i + 1]);
        if (hi < 0 || lo < 0) return 0;
        dst[i] = (uint8_t)((hi << 4) | lo);
    }
    return 1;
}

enum ldqr_status ldqr_parse(const uint8_t *bytes, size_t length,
                            int64_t now, struct ldqr_invite *out) {
    struct ldqr_invite candidate = {0};
    size_t i;
    if (out != NULL) memset(out, 0, sizeof *out);
    if (length != WIRE_LENGTH || bytes == NULL ||
        memcmp(bytes, prefix, sizeof prefix - 1) != 0 ||
        bytes[PIN_SEPARATOR] != ':' || bytes[EXP_SEPARATOR] != ':' ||
        !lower_hex(bytes + ID_START, candidate.id, sizeof candidate.id) ||
        !lower_hex(bytes + PIN_START, candidate.certificate_sha256, sizeof candidate.certificate_sha256))
        return LDQR_MALFORMED;
    for (i = EXP_START; i < WIRE_LENGTH; ++i) {
        uint8_t d = bytes[i];
        if (d < '0' || d > '9') return LDQR_MALFORMED;
        candidate.expires_at = candidate.expires_at * 10 + (d - '0');
    }
    if (now < 0) return LDQR_INVALID_CLOCK;
    if (candidate.expires_at <= now) return LDQR_EXPIRED;
    if (candidate.expires_at - now > MAX_TTL_SECONDS) return LDQR_TOO_FAR_IN_FUTURE;
    if (out != NULL) *out = candidate;
    return LDQR_VALID;
}

static int64_t ldqr_wall_remaining(int64_t expiry, int64_t wall_ms) {
    int64_t remaining;
    if (expiry <= 0 || expiry > INT64_C(9999999999) || wall_ms < 0) return 0;
    remaining = expiry * 1000 - wall_ms;
    return remaining > 0 && remaining <= MAX_TTL_SECONDS * 1000 ? remaining : 0;
}

enum ldqr_status ldqr_make_notice(const uint8_t *bytes, size_t length, int64_t wall_ms,
                                   int64_t uptime_ms, struct ldqr_notice *out) {
    struct ldqr_invite invite;
    int64_t remaining;
    enum ldqr_status verdict;
    if (out) memset(out, 0, sizeof *out);
    verdict = ldqr_parse(bytes, length, wall_ms < 0 ? -1 : wall_ms / 1000, &invite);
    if (verdict != LDQR_VALID) return verdict;
    remaining = ldqr_wall_remaining(invite.expires_at, wall_ms);
    if (remaining == 0) return LDQR_EXPIRED;
    if (uptime_ms < 0 || uptime_ms > INT64_MAX - remaining) return LDQR_INVALID_CLOCK;
    if (out) {
        out->expires_at = invite.expires_at;
        out->uptime_deadline_ms = uptime_ms + remaining;
    }
    return LDQR_VALID;
}

int64_t ldqr_notice_remaining(const struct ldqr_notice *notice, int64_t wall_ms, int64_t uptime_ms) {
    int64_t elapsed, wall;
    if (!notice || uptime_ms < 0 || notice->uptime_deadline_ms <= uptime_ms) return 0;
    elapsed = notice->uptime_deadline_ms - uptime_ms;
    if (elapsed > MAX_TTL_SECONDS * 1000) return 0;
    wall = ldqr_wall_remaining(notice->expires_at, wall_ms);
    return ((wall < elapsed ? wall : elapsed) + 999) / 1000;
}
