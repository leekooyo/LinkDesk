package com.limelight;

import java.util.Arrays;

public final class LinkDeskQualityTest {
    private static void check(boolean ok, String reason) {
        if (!ok) throw new AssertionError(reason);
    }

    public static void main(String[] args) {
        LinkDeskQuality.Values original = new LinkDeskQuality.Values(1680, 1050, 75, 8327);
        LinkDeskQuality.Options options = new LinkDeskQuality.Options(original);
        options.add(1280, 720, 30);
        options.add(1280, 720, 60);
        options.add(1920, 1080, 30);
        LinkDeskQuality draft = new LinkDeskQuality(original, options, (w, h, f) -> w == 1920 ? 12000 : f * 100);
        check(!draft.changed() && draft.target().bitrateKbps == 8327, "opening preserves exact values");
        check(draft.target().mode == LinkDeskQuality.Mode.CUSTOM, "legacy rates have no preset provenance");
        check(!draft.selectSize(3840, 2160) && !draft.selectFps(120), "unsupported choices");
        check(draft.selectSize(1280, 720) && draft.target().fps == 60, "pick nearest available fps");
        check(draft.target().bitrateKbps == 8327, "untouched custom value keeps precision");
        draft.selectMode(LinkDeskQuality.Mode.AUTO);
        check(draft.target().bitrateKbps == 6000, "auto uses existing recommendation");
        draft.selectFps(30);
        check(draft.target().bitrateKbps == 3000, "auto follows fps");
        draft.selectSize(1920, 1080);
        check(draft.target().bitrateKbps == 12000, "auto follows resolution");
        int[] presets = {8000, 14000, 30000};
        int i = 0;
        for (LinkDeskQuality.Mode m : Arrays.asList(LinkDeskQuality.Mode.HD, LinkDeskQuality.Mode.ULTRA, LinkDeskQuality.Mode.ORIGINAL)) {
            draft.selectMode(m);
            check(draft.target().bitrateKbps == presets[i++], "fixed preset rate");
        }
        check(LinkDeskQuality.mbPerMinute(8000).equals("60"), "traffic uses decimal MB");
        check(LinkDeskQuality.mbps(8327).equals("8.327"), "exact Mbps formatting");
        for (String invalid : new String[]{"", ".","0", "-1", "150.5", "8.001", "8e0", "1,5", "2147483647", "NaN"}) {
            check(!draft.custom(invalid) && draft.target().bitrateKbps == 30000, "reject " + invalid);
        }
        for (String valid : new String[]{"0.5", "8", "8.500", "150"}) {
            check(draft.custom(valid), "accept " + valid);
        }
        draft.selectSize(1680, 1050);
        draft.selectMode(LinkDeskQuality.Mode.CUSTOM);
        check(original.bitrateKbps == 8327 && original.width == 1680, "cancel never mutates source");
        LinkDeskQuality.Values hd = new LinkDeskQuality.Values(1280, 720, 60, 8000);
        LinkDeskQuality equal = new LinkDeskQuality(hd, new LinkDeskQuality.Options(hd), (w,h,f) -> 8000);
        equal.selectMode(LinkDeskQuality.Mode.HD);
        check(!equal.changed(), "same parameters do not trigger reconnection");
        equal.custom("8.5");
        equal.custom("8");
        check(!equal.changed(), "return to original disables submit");
        check(!equal.selectFps(30) && !equal.selectSize(1920, 1080), "unknown capabilities retain only current combination");
        System.out.println("Quality model passed: exact legacy values, capabilities, auto, presets, bounds, estimate, cancel and no-op");
    }
}
