#pragma once

#include <stdbool.h>
#include <stdint.h>

// The high bit above the VK byte distinguishes the extended keypad Enter.
typedef struct {
    uint8_t owners[512];
} LDKeyState;

typedef enum {
    LDKeyPhysical = 1,
    LDKeyVirtual = 2,
    LDKeyChord = 4,
} LDKeyOwner;

// Returns true only when the host must see a transition.
static inline bool LDKeyChange(LDKeyState *state, unsigned key, LDKeyOwner owner, bool down) {
    if (key >= sizeof(state->owners)) return false;
    uint8_t before = state->owners[key];
    uint8_t after = down ? (uint8_t)(before | owner) : (uint8_t)(before & ~owner);
    state->owners[key] = after;
    return (before == 0) != (after == 0);
}
