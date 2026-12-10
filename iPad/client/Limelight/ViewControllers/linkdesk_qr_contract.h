#ifndef LINKDESK_QR_CONTRACT_H
#define LINKDESK_QR_CONTRACT_H
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum ldqr_status { LDQR_VALID, LDQR_MALFORMED, LDQR_INVALID_CLOCK, LDQR_EXPIRED, LDQR_TOO_FAR_IN_FUTURE };
/* All fields are untrusted; successful parsing grants no authority. */
struct ldqr_invite {
    uint8_t id[16];
    uint8_t certificate_sha256[32];
    int64_t expires_at;
};

/* UTF-8 bytes with an explicit length, no trailing NUL. No allocation or I/O.
 * out may be NULL for validation only. Otherwise it must be writable and not
 * overlap bytes. Any failure clears it. Caller supplies UTC epoch seconds. */
enum ldqr_status ldqr_parse(const uint8_t *bytes, size_t length,
                            int64_t now, struct ldqr_invite *out);
/* A purely local UI receipt, not a host or authorization verdict. */
struct ldqr_notice {
    int64_t expires_at; /* UTC seconds */
    int64_t uptime_deadline_ms;
};
enum ldqr_status ldqr_make_notice(const uint8_t *bytes, size_t length, int64_t wall_ms,
                                   int64_t uptime_ms, struct ldqr_notice *out);
/* Positive seconds rounded up while both clocks allow it; 0 if expired or invalid. */
int64_t ldqr_notice_remaining(const struct ldqr_notice *notice, int64_t wall_ms, int64_t uptime_ms);
#ifdef __cplusplus
}
#endif
#endif
