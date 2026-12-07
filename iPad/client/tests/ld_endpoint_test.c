#include "../Limelight/Network/LDEndpoint.h"
#include <stdio.h>

int main(void) {
    static const struct {
        const char *input, *host;
        uint16_t port;
        bool tail;
    } cases[] = {
        {"192.168.1.10", "192.168.1.10", 47989, false},
        {"PC.local.:1", "pc.local", 1, false},
        {"PC-ABC:65535", "pc-abc", 65535, false},
        {"desk", "desk", 47989, false},
        {"100.63.255.255", "100.63.255.255", 47989, false},
        {"100.64.0.0", "100.64.0.0", 47989, true},
        {"100.127.255.255", "100.127.255.255", 47989, true},
        {"100.128.0.0", "100.128.0.0", 47989, false},
        {"PC.Home.TS.NET.:48000", "pc.home.ts.net", 48000, true},
        {"pc.ts.net.evil", "pc.ts.net.evil", 47989, false},
        {"[fd7a:115c:a1e0::1]:48000", "fd7a:115c:a1e0::1", 48000, true},
        {"fd7a:115c:a1e1::1", "fd7a:115c:a1e1::1", 47989, false},
        {"[fe80::1%en0]:47989", "fe80::1%en0", 47989, false},
        {"fe80::beef%4", "fe80::beef%4", 47989, false},
        {"::1", "::1", 47989, false},
        {"pc:0", NULL, 0, false}, {"pc:65536", NULL, 0, false},
        {"pc:9999999999", NULL, 0, false}, {"pc:", NULL, 0, false},
        {"pc:+80", NULL, 0, false}, {"pc:80/x", NULL, 0, false},
        {"https://pc", NULL, 0, false}, {"a@pc", NULL, 0, false},
        {"[::1", NULL, 0, false}, {"[::1]x", NULL, 0, false},
        {"[::1]:", NULL, 0, false}, {"[127.0.0.1]", NULL, 0, false},
        {"[fe80::1%]", NULL, 0, false}, {"[fe80::1%en/0]", NULL, 0, false},
        {"a..b", NULL, 0, false}, {"a-.b", NULL, 0, false},
        {"-pc", NULL, 0, false}, {"999.2.3.4", NULL, 0, false},
        {"1234567890123456789012345678901234567890123456789012345678901234.com", NULL, 0, false},
        {"", NULL, 0, false}, {NULL, NULL, 0, false}
    };
    const size_t count = sizeof(cases) / sizeof(cases[0]);
    for (size_t i = 0; i < count; i++) {
        LDEndpoint addr;
        bool ok = LDParseEndpoint(cases[i].input, &addr);
        if (ok != (cases[i].host != NULL) ||
            (ok && (strcmp(addr.host, cases[i].host) || addr.port != cases[i].port ||
                    addr.tailscale != cases[i].tail))) {
            fprintf(stderr, "Failed case %zu: %s\n", i, cases[i].input ? cases[i].input : "(null)");
            return 1;
        }
    }
    printf("Passed %zu endpoint cases\n", count);
    return 0;
}
