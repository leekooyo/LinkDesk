#include <assert.h>
#include <stdio.h>
#include "../Limelight/Input/LDKeyState.h"

int main(void) {
    LDKeyState state = {0};
    const unsigned ctrl = 0xA2;
    assert(LDKeyChange(&state, ctrl, LDKeyPhysical, true));
    assert(!LDKeyChange(&state, ctrl, LDKeyVirtual, true));
    assert(!LDKeyChange(&state, ctrl, LDKeyPhysical, false));
    assert(!LDKeyChange(&state, ctrl, LDKeyChord, true));
    assert(LDKeyChange(&state, 'C', LDKeyChord, true));
    assert(LDKeyChange(&state, 'C', LDKeyChord, false));
    assert(!LDKeyChange(&state, ctrl, LDKeyChord, false));
    assert(LDKeyChange(&state, ctrl, LDKeyVirtual, false));
    assert(!LDKeyChange(&state, ctrl, LDKeyVirtual, false));
    assert(LDKeyChange(&state, ctrl, LDKeyVirtual, true));
    assert(!LDKeyChange(&state, ctrl, LDKeyPhysical, true));
    assert(!LDKeyChange(&state, ctrl, LDKeyVirtual, false));
    assert(!LDKeyChange(&state, ctrl, LDKeyPhysical, true));
    assert(LDKeyChange(&state, ctrl, LDKeyPhysical, false));
    assert(LDKeyChange(&state, 0x0D, LDKeyVirtual, true));
    assert(LDKeyChange(&state, 0x10D, LDKeyPhysical, true));
    assert(LDKeyChange(&state, 0x0D, LDKeyVirtual, false));
    assert(LDKeyChange(&state, 0x10D, LDKeyPhysical, false));
    assert(!LDKeyChange(&state, 512, LDKeyPhysical, true));
    puts("keyboard ownership, chord overlap, repeated up/down and extended Enter passed");
}
