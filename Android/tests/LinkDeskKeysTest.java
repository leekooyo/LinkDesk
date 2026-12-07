package com.limelight;

import java.util.ArrayList;
import java.util.List;

public final class LinkDeskKeysTest {
    public static void main(String[] args) {
        List<String> events = new ArrayList<>();
        LinkDeskKeys keys = new LinkDeskKeys((vk, down, mask, flags) ->
                events.add((vk & 255) + "/" + down + "/" + mask + "/" + flags));
        short ctrl = (short) 0x80A2, c = (short) 0x8043;
        keys.change(7, ctrl, true, (byte) 0, (byte) 1);
        keys.change(LinkDeskKeys.CHORD, ctrl, true, (byte) 0, (byte) 0);
        keys.change(LinkDeskKeys.CHORD, c, true, (byte) 0, (byte) 0);
        keys.change(LinkDeskKeys.CHORD, c, false, (byte) 0, (byte) 0);
        keys.release(LinkDeskKeys.CHORD);
        keys.release(7);
        if (!events.equals(List.of("162/true/2/1", "67/true/2/0", "67/false/2/0", "162/false/0/1"))) {
            throw new AssertionError(events);
        }
        events.clear();
        keys.change(LinkDeskKeys.VIRTUAL, c, true, (byte) 0, (byte) 0);
        keys.change(42, c, true, (byte) 0, (byte) 0);
        keys.clear();
        keys.clear();
        if (!events.equals(List.of("67/true/0/0", "67/false/0/0"))) throw new AssertionError(events);
        System.out.println("Shared modifiers, hot-unplug, and focus loss passed");
    }
}
