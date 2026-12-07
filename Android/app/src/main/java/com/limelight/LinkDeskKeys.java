package com.limelight;

import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

/** Share Windows keys between local controls and independently removable input devices. */
final class LinkDeskKeys {
    interface Sink { void send(short vk, boolean down, byte modifiers, byte flags); }
    static final long VIRTUAL = Long.MIN_VALUE;
    static final long CHORD = Long.MIN_VALUE + 1;
    private static final class Held {
        final Set<Long> owners = new HashSet<>();
        final byte flags;
        Held(byte flags) { this.flags = flags; }
    }
    private final Map<Short, Held> keys = new HashMap<>();
    private final Sink sink;
    LinkDeskKeys(Sink sink) { this.sink = sink; }

    void change(long owner, short vk, boolean down, byte modifiers, byte flags) {
        if (vk == 0) return;
        Held held = keys.get(vk);
        if (down) {
            if (held != null) {
                held.owners.add(owner);
                return;
            }
            held = new Held(flags);
            held.owners.add(owner);
            keys.put(vk, held);
        } else {
            if (held == null || !held.owners.remove(owner) || !held.owners.isEmpty()) return;
            keys.remove(vk);
        }
        int mask = modifiers;
        for (short code : keys.keySet()) {
            switch (code & 255) {
                case 0xA0: case 0xA1: mask |= 1; break;
                case 0xA2: case 0xA3: mask |= 2; break;
                case 0xA4: case 0xA5: mask |= 4; break;
                case 0x5B: case 0x5C: mask |= 8; break;
            }
        }
        sink.send(vk, down, (byte)mask, held.flags);
    }
    void release(long owner) {
        for (short vk : new HashSet<>(keys.keySet())) change(owner, vk, false, (byte)0, (byte)0);
    }
    void clear() {
        for (short vk : new HashSet<>(keys.keySet())) {
            Held held = keys.get(vk);
            for (long owner : new HashSet<>(held.owners)) change(owner, vk, false, (byte)0, (byte)0);
        }
    }
}
