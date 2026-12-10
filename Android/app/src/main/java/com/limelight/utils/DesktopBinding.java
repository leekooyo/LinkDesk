package com.limelight.utils;

import com.limelight.nvstream.http.NvApp;
import java.util.List;

public final class DesktopBinding {
    private DesktopBinding() {}

    public static String of(NvApp app) {
        // IDs alone are insufficient when the host reuses a published ID.
        return app.getAppId() + ":" + app.getAppName();
    }

    public static NvApp resolve(String binding, List<NvApp> publishedApps) {
        NvApp match = null;
        for (NvApp app : publishedApps) {
            if (of(app).equals(binding)) {
                if (match != null) return null;
                match = app;
            }
        }
        return match;
    }
}
