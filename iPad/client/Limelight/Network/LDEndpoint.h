// LinkDesk iPad. GPL-3.0-or-later.
#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <arpa/inet.h>
#endif

typedef struct {
    char host[256];  // Includes the interface name for scoped IPv6 addresses.
    uint16_t port;
    bool tailscale;
} LDEndpoint;

static inline bool LDAlphaNumeric(char ch) {
    return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9');
}

// Accept a bare address or host:port. IPv6 requires brackets only with a port.
static inline bool LDParseEndpoint(const char *input, LDEndpoint *result) {
    if (!result || !input || !*input) return false;
    const char *host = input, *end = input + strlen(input), *port = NULL;
    const char *colon = strchr(input, ':');
    bool ipv6 = colon && strchr(colon + 1, ':');
    if (*host == '[') {
        end = strchr(++host, ']');
        if (!end || !ipv6 || (end[1] && end[1] != ':')) return false;
        if (end[1]) port = end + 2;
    } else if (colon && !ipv6) {
        end = colon;
        port = colon + 1;
    }
    size_t n = (size_t)(end - host);
    if (!n || n >= sizeof(result->host)) return false;
    memcpy(result->host, host, n);
    result->host[n] = 0;
    result->tailscale = false;
    result->port = 47989;
    if (port) {
        unsigned value = 0;
        for (; *port; ++port) {
            if (*port < '0' || *port > '9') return false;
            value = value * 10 + (unsigned)(*port - '0');
            if (value > 65535) return false;
        }
        if (!value) return false;
        result->port = (uint16_t)value;
    }
    unsigned char ip[16];
    if (ipv6) {
        char *zone = strchr(result->host, '%');
        if (zone) {
            if (!zone[1]) return false;
            for (const char *p = zone + 1; *p; ++p)
                if (!LDAlphaNumeric(*p) && *p != '_' && *p != '-' && *p != '.') return false;
            *zone = 0;
        }
        bool valid = inet_pton(AF_INET6, result->host, ip) == 1;
        if (zone) *zone = '%';
        if (!valid) return false;
        const unsigned char prefix[] = {0xfd,0x7a,0x11,0x5c,0xa1,0xe0};
        result->tailscale = memcmp(ip, prefix, sizeof(prefix)) == 0;
    } else if (inet_pton(AF_INET, result->host, ip) == 1) {
        result->tailscale = ip[0] == 100 && ip[1] >= 64 && ip[1] <= 127;
    } else {
        if (result->host[n-1] == '.') result->host[--n] = 0;
        if (!n || n > 253 || strspn(result->host, "0123456789.") == n) return false;
        size_t label = 0;
        for (size_t i = 0; i <= n; ++i) {
            char ch = result->host[i];
            if (!ch || ch == '.') {
                if (!label || label > 63 || result->host[i-1] == '-') return false;
                label = 0;
            } else {
                if (!LDAlphaNumeric(ch) && !(label && ch == '-')) return false;
                if (ch >= 'A' && ch <= 'Z') result->host[i] = ch - 'A' + 'a';
                ++label;
            }
        }
        result->tailscale = n > 7 && strcmp(result->host+n-7, ".ts.net") == 0;
    }
    return true;
}
