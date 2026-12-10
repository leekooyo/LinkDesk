#include "linkdesk_qr_contract.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    static const uint8_t good[] = "linkdesk-pair:1:0123456789abcdef0123456789abcdef:"
        "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789:1800000120";
    static const uint8_t bad[] = "https://example.invalid";
    int64_t wall = INT64_C(1800000000000), uptime = 42;
    struct ldqr_notice notice;
    assert(ldqr_make_notice(good, sizeof good - 1, wall, uptime, &notice) == LDQR_VALID);
    assert(notice.expires_at == 1800000120 && notice.uptime_deadline_ms == uptime + 120000);
    assert(ldqr_notice_remaining(&notice, wall, uptime) == 120);
    assert(ldqr_notice_remaining(&notice, wall + 119999, uptime + 119999) == 1);
    assert(ldqr_notice_remaining(&notice, wall + 120000, uptime + 22) == 0);
    assert(ldqr_notice_remaining(&notice, wall + 1000, uptime + 120000) == 0);
    assert(ldqr_notice_remaining(&notice, wall + 1100, uptime + 119000) == 1);
    assert(ldqr_notice_remaining(&notice, wall - 1, uptime) == 0);
    assert(ldqr_notice_remaining(&notice, -1, uptime) == 0);
    assert(ldqr_notice_remaining(&notice, wall, -1) == 0);
    assert(ldqr_notice_remaining(NULL, wall, uptime) == 0);
    assert(ldqr_make_notice(good, sizeof good - 1, wall + 120000, uptime, &notice) == LDQR_EXPIRED);
    assert(!notice.expires_at && !notice.uptime_deadline_ms);
    assert(ldqr_make_notice(good, sizeof good - 1, wall - 1000, uptime, &notice) == LDQR_TOO_FAR_IN_FUTURE);
    assert(ldqr_make_notice(good, sizeof good - 1, -1, uptime, &notice) == LDQR_INVALID_CLOCK);
    assert(ldqr_make_notice(good, sizeof good - 1, wall, -1, &notice) == LDQR_INVALID_CLOCK);
    assert(ldqr_make_notice(good, sizeof good - 1, wall, INT64_MAX, &notice) == LDQR_INVALID_CLOCK);
    assert(ldqr_make_notice(bad, sizeof bad - 1, wall, uptime, &notice) == LDQR_MALFORMED);
    assert(!notice.expires_at && !notice.uptime_deadline_ms);
    assert(ldqr_make_notice(good, sizeof good, wall, uptime, &notice) == LDQR_MALFORMED);
    assert(ldqr_make_notice(good, sizeof good - 1, wall, uptime, NULL) == LDQR_VALID);
    assert(!notice.expires_at && !notice.uptime_deadline_ms);
    notice.expires_at = INT64_MAX;
    notice.uptime_deadline_ms = 120042;
    assert(ldqr_notice_remaining(&notice, wall, uptime) == 0);
    notice.expires_at = 1800000120;
    notice.uptime_deadline_ms = 120043;
    assert(ldqr_notice_remaining(&notice, wall, uptime) == 0);
    puts("PASS product iOS QR notice: 24 local constraints and clock/fail-closed checks");
    return 0;
}
