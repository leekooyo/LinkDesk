import com.limelight.nvstream.http.NvApp;
import com.limelight.utils.DesktopBinding;
import java.util.Arrays;
import java.util.Collections;

public final class DesktopBindingTest {
    private static void check(boolean condition) {
        if (!condition) throw new AssertionError();
    }

    public static void main(String[] args) {
        NvApp desktop = new NvApp("Desktop", 7, false);
        NvApp renamed = new NvApp("Game", 7, false);
        NvApp differentId = new NvApp("Desktop", 8, false);
        String saved = DesktopBinding.of(desktop);
        check(DesktopBinding.resolve("", Arrays.asList(desktop)) == null);
        check(DesktopBinding.resolve(saved, Arrays.asList(differentId, desktop)) == desktop);
        check(DesktopBinding.resolve(saved, Arrays.asList(renamed, differentId)) == null);
        check(DesktopBinding.resolve(saved, Collections.emptyList()) == null);
        check(DesktopBinding.resolve(saved, Arrays.asList(desktop, desktop)) == null);
        System.out.println("DesktopBindingTest passed");
    }
}
