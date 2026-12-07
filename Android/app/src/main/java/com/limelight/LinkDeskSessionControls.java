package com.limelight;

import android.app.Activity;
import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.hardware.input.InputManager;
import android.os.Build;
import android.text.InputType;
import android.view.Gravity;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewTreeObserver;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;

import static android.view.KeyEvent.*;
import static android.view.ViewGroup.LayoutParams.MATCH_PARENT;
import static android.view.ViewGroup.LayoutParams.WRAP_CONTENT;

/** Local controls laid directly above the video. Only the visible control surfaces consume touch. */
public final class LinkDeskSessionControls implements InputManager.InputDeviceListener {
    public interface Listener {
        boolean isTrackpad();
        void beforePanelChange();
        void setTrackpad(boolean enabled);
        void showQuality(LinearLayout body);
        void showNetwork(LinearLayout body);
        boolean isAudioMuted();
        void setAudioMuted(boolean muted);
        boolean hasPictureInPicture();
        void openPictureInPicture();
        void disconnect();
        void sendChord(int... androidKeyCodes);
        void key(int androidKeyCode, boolean down);
        void sendText(String committedText);
    }

    private enum Page { NONE, OPERATIONS, PERIPHERALS, QUALITY, NETWORK, GUIDE, IME, SHORTCUTS, PC }
    private static final int SURFACE = 0xf329292f, GROUP = 0xff53535b, KEY = 0xff38383f, ACTIVE = 0xff356cea;
    private final Activity activity;
    private final FrameLayout parent;
    private final Listener listener;
    private final InputManager inputs;
    private final InputMethodManager ime;
    private final LinearLayout rail;
    private final ScrollView railSurface;
    private TextView operationsButton;
    private final Rect hitRect = new Rect();
    private final int[] location = new int[2];
    private final LinkedHashSet<Integer> modifiers = new LinkedHashSet<>();
    private final LinkedHashSet<Integer> pressed = new LinkedHashSet<>();
    private final LinkedHashMap<Integer, Button> modifierButtons = new LinkedHashMap<>();
    private final ViewTreeObserver.OnGlobalLayoutListener layoutListener = this::position;
    private LinearLayout panel;
    private LinearLayout body;
    private ScrollView scrolling;
    private LinkDeskImeEditor editor;
    private Page page = Page.NONE;
    private boolean visible = true, collapsed, listening, symbolPage;
    private boolean autoHide;
    private final Runnable hideRail = () -> {
        if (visible && !collapsed && page == Page.NONE && autoHide) {
            collapsed = true;
            buildRail();
        }
    };

    public LinkDeskSessionControls(Activity activity, FrameLayout parent, Listener listener) {
        this.activity = activity;
        this.parent = parent;
        this.listener = listener;
        autoHide = android.preference.PreferenceManager.getDefaultSharedPreferences(activity)
                .getBoolean("linkdesk_auto_hide_rail", false);
        inputs = (InputManager) activity.getSystemService(Context.INPUT_SERVICE);
        ime = (InputMethodManager) activity.getSystemService(Context.INPUT_METHOD_SERVICE);
        rail = column();
        railSurface = new ScrollView(activity);
        railSurface.setFillViewport(true);
        railSurface.setVerticalScrollBarEnabled(false);
        railSurface.setClickable(true);
        railSurface.setBackgroundColor(Color.BLACK);
        railSurface.addView(rail);
        parent.addView(railSurface, new FrameLayout.LayoutParams(dp(68), MATCH_PARENT, Gravity.RIGHT));
        buildRail();
        parent.getViewTreeObserver().addOnGlobalLayoutListener(layoutListener);
    }

    public boolean covers(float rawX, float rawY) {
        return contains(railSurface, rawX, rawY) || contains(panel, rawX, rawY);
    }

    private boolean contains(View view, float x, float y) {
        if (view == null || !view.isShown() || !view.getGlobalVisibleRect(hitRect)) return false;
        // getGlobalVisibleRect is in root-view coordinates, raw touch is on the screen.
        view.getRootView().getLocationOnScreen(location);
        return hitRect.contains((int) (x - location[0]), (int) (y - location[1]));
    }

    public boolean isImeActive() { return page == Page.IME && editor != null; }

    public void openKeyboard() { open(Page.IME); }

    public boolean dismissPanel() {
        if (page == Page.NONE) return false;
        clearPanel();
        updateRail();
        position();
        View video = parent.findViewById(R.id.surfaceView);
        if (video != null) video.requestFocus();
        return true;
    }

    public void setVisible(boolean show) {
        visible = show;
        if (!show) dismissPanel();
        updateRail();
    }

    public void destroy() {
        visible = false;
        railSurface.removeCallbacks(hideRail);
        clearPanel();
        if (parent.getViewTreeObserver().isAlive()) {
            parent.getViewTreeObserver().removeOnGlobalLayoutListener(layoutListener);
        }
        parent.removeView(railSurface);
    }

    private int dp(float n) { return Math.round(n * activity.getResources().getDisplayMetrics().density); }

    private GradientDrawable shape(int color, int radius) {
        GradientDrawable background = new GradientDrawable();
        background.setColor(color);
        background.setCornerRadius(dp(radius));
        return background;
    }

    private LinearLayout column() {
        LinearLayout layout = new LinearLayout(activity);
        layout.setOrientation(LinearLayout.VERTICAL);
        return layout;
    }

    private void decorate(LinearLayout surface) {
        surface.setBackground(shape(SURFACE, 12));
        surface.setPadding(dp(4), dp(4), dp(4), dp(4));
        surface.setClickable(true);
        surface.setElevation(dp(4));
    }

    private Button button(String label, Runnable action) {
        Button b = new Button(activity);
        b.setText(label);
        b.setAllCaps(false);
        b.setSingleLine();
        b.setTextColor(Color.WHITE);
        b.setTextSize(13);
        b.setIncludeFontPadding(false);
        b.setPadding(dp(2), 0, dp(2), 0);
        b.setMinWidth(0);
        b.setMinimumWidth(0);
        b.setMinHeight(0);
        b.setMinimumHeight(0);
        style(b, false);
        b.setOnClickListener(v -> action.run());
        return b;
    }

    private void style(Button b, boolean selected) {
        b.setSelected(selected);
        b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x55ffffff), shape(selected ? ACTIVE : KEY, 7), null));
        b.setTypeface(Typeface.DEFAULT, selected ? Typeface.BOLD : Typeface.NORMAL);
    }

    private LinearLayout.LayoutParams cell(int width, int height, float weight) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(width, dp(height), weight);
        p.setMargins(dp(2), dp(2), dp(2), dp(2));
        return p;
    }

    private TextView railButton(String name, int icon, Runnable action) {
        // A single accessible item contains both the icon and its visible label.
        LinearLayout item = column();
        item.setGravity(Gravity.CENTER);
        item.setPadding(dp(3), 0, dp(3), 0);
        item.setContentDescription(name);
        item.setFocusable(true);
        item.setBackground(new RippleDrawable(ColorStateList.valueOf(0x55ffffff), shape(Color.BLACK, 0), null));
        item.setOnClickListener(v -> action.run());
        if (icon != 0) {
            ImageView image = new ImageView(activity);
            image.setImageResource(icon);
            image.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            item.addView(image, new LinearLayout.LayoutParams(dp(23), dp(23)));
        }
        TextView label = text(name, 12);
        label.setGravity(Gravity.CENTER);
        label.setPadding(0, dp(2), 0, 0);
        label.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        item.addView(label);
        rail.addView(item, new LinearLayout.LayoutParams(MATCH_PARENT, dp(collapsed ? 48 : 64), collapsed ? 0 : 1));
        return label;
    }

    private void buildRail() {
        rail.removeAllViews();
        operationsButton = null;
        if (collapsed) {
            railButton("展开", 0, () -> { collapsed = false; buildRail(); });
        } else {
            operationsButton = railButton("操作", R.drawable.linkdesk_operations, () -> {
                if (page == Page.OPERATIONS) dismissPanel();
                else open(Page.OPERATIONS);
            });
            railButton("键盘", R.drawable.linkdesk_keyboard, () -> open(Page.IME));
            railButton("显示桌面", R.drawable.linkdesk_desktop, () -> listener.sendChord(KEYCODE_META_LEFT, KEYCODE_D));
            railButton("展示所有窗口", R.drawable.linkdesk_windows, () -> listener.sendChord(KEYCODE_META_LEFT, KEYCODE_TAB));
        }
        updateRail();
        position();
    }

    private void updateRail() {
        railSurface.removeCallbacks(hideRail);
        if (visible && autoHide && !collapsed && page == Page.NONE) railSurface.postDelayed(hideRail, 5000);
        railSurface.setVisibility(visible && !keyboard() ? View.VISIBLE : View.GONE);
        if (operationsButton != null) {
            boolean selected = page != Page.NONE && !keyboard();
            operationsButton.setTextColor(selected ? 0xff91b6ff : Color.WHITE);
            ((View) operationsButton.getParent()).setSelected(selected);
        }
    }

    private boolean keyboard() {
        return page == Page.IME || page == Page.PC || page == Page.SHORTCUTS;
    }

    private void open(Page next) {
        if (next == page || !visible) return;
        clearPanel();
        listener.beforePanelChange();
        page = next;
        updateRail();
        panel = column();
        if (keyboard()) decorate(panel);
        else {
            panel.setBackgroundColor(SURFACE);
            panel.setClickable(true);
            panel.setPadding(dp(12), 0, dp(12), dp(4));
        }
        int gravity = keyboard() ? Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL : Gravity.RIGHT | Gravity.TOP;
        parent.addView(panel, new FrameLayout.LayoutParams(WRAP_CONTENT, keyboard() ? WRAP_CONTENT : MATCH_PARENT, gravity));
        LinearLayout header = new LinearLayout(activity);
        if (keyboard()) {
            panel.addView(header);
            tab(header, "中文输入法", Page.IME);
            tab(header, "快捷键", Page.SHORTCUTS);
            tab(header, "电脑键盘", Page.PC);
            header.addView(button("关闭", this::dismissPanel), cell(dp(48), 38, 0));
        } else if (next != Page.OPERATIONS) {
            panel.addView(header);
            Button back = button("‹", () -> open(Page.OPERATIONS));
            back.setContentDescription("返回操作");
            back.setTextSize(28);
            back.setBackground(new RippleDrawable(ColorStateList.valueOf(0x55ffffff), shape(Color.TRANSPARENT, 8), null));
            header.addView(back, new LinearLayout.LayoutParams(dp(48), dp(48)));
            TextView title = text(next == Page.QUALITY ? "显示" : next == Page.GUIDE ? "操控指南" :
                    next == Page.NETWORK ? "网络状态" : "外设", 17);
            title.setGravity(Gravity.CENTER);
            header.addView(title, new LinearLayout.LayoutParams(0, dp(48), 1));
            header.addView(new View(activity), new LinearLayout.LayoutParams(dp(48), 1));
        }
        scrolling = new ScrollView(activity);
        body = column();
        if (!keyboard()) body.setPadding(dp(2), dp(next == Page.OPERATIONS ? 12 : 2), dp(2), dp(6));
        scrolling.addView(body);
        panel.addView(scrolling, keyboard() ? new LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
                : new LinearLayout.LayoutParams(MATCH_PARENT, 0, 1));
        switch (next) {
            case OPERATIONS: buildOperations(); break;
            case PERIPHERALS:
                inputs.registerInputDeviceListener(this, null);
                listening = true;
                renderDevices();
                break;
            case QUALITY: listener.showQuality(body); break;
            case NETWORK: listener.showNetwork(body); break;
            case GUIDE: buildGuide(); break;
            case IME: buildIme(); break;
            case SHORTCUTS: buildShortcuts(); break;
            case PC: buildPc(); break;
        }
        position();
    }

    private void clearPanel() {
        page = Page.NONE;
        releaseKeys();
        if (editor != null) {
            editor.deactivate();
            ime.hideSoftInputFromWindow(editor.getWindowToken(), 0);
            editor = null;
        }
        if (listening) {
            inputs.unregisterInputDeviceListener(this);
            listening = false;
        }
        if (panel != null) parent.removeView(panel);
        panel = null;
        body = null;
        scrolling = null;
    }

    private void position() {
        if (parent.getWidth() == 0 || parent.getHeight() == 0) return;
        int left = 0, right = 0, top = 0, bottom = 0;
        if (Build.VERSION.SDK_INT >= 28) {
            WindowInsets insets = parent.getRootWindowInsets();
            if (insets != null && insets.getDisplayCutout() != null) {
                left += insets.getDisplayCutout().getSafeInsetLeft();
                right += insets.getDisplayCutout().getSafeInsetRight();
                top += insets.getDisplayCutout().getSafeInsetTop();
                bottom += insets.getDisplayCutout().getSafeInsetBottom();
            }
        }
        int usableWidth = Math.max(1, parent.getWidth() - left - right);
        int railWidth = collapsed ? dp(48) : Math.max(dp(64), Math.round(usableWidth * 0.09f));
        FrameLayout.LayoutParams railParams = (FrameLayout.LayoutParams) railSurface.getLayoutParams();
        int railHeight = collapsed ? dp(48) : MATCH_PARENT;
        if (railParams.rightMargin != right || railParams.topMargin != top || railParams.bottomMargin != bottom ||
                railParams.width != railWidth || railParams.height != railHeight) {
            railParams.rightMargin = right;
            railParams.topMargin = top;
            railParams.bottomMargin = bottom;
            railParams.width = railWidth;
            railParams.height = railHeight;
            railParams.gravity = Gravity.RIGHT | (collapsed ? Gravity.CENTER_VERTICAL : Gravity.TOP);
            railSurface.setLayoutParams(railParams);
        }
        if (panel == null) return;
        FrameLayout.LayoutParams p = (FrameLayout.LayoutParams) panel.getLayoutParams();
        if (!keyboard()) {
            int width = Math.min(Math.max(1, usableWidth - railWidth), Math.max(dp(256), Math.round(usableWidth * 0.35f)));
            int drawerRight = right + railWidth;
            if (p.width != width || p.rightMargin != drawerRight || p.topMargin != top || p.bottomMargin != bottom) {
                p.width = width;
                p.rightMargin = drawerRight;
                p.topMargin = top;
                p.bottomMargin = bottom;
                panel.setLayoutParams(p);
            }
            return;
        }
        left += dp(5);
        right += dp(5);
        bottom += dp(5);
        int visibleHeight = parent.getHeight();
        if (isImeActive()) {
            Rect visibleFrame = new Rect();
            parent.getWindowVisibleDisplayFrame(visibleFrame);
            parent.getLocationOnScreen(location);
            int covered = location[1] + parent.getHeight() - visibleFrame.bottom;
            if (Build.VERSION.SDK_INT >= 30) {
                WindowInsets insets = parent.getRootWindowInsets();
                if (insets != null && insets.isVisible(WindowInsets.Type.ime())) {
                    View root = parent.getRootView();
                    root.getLocationOnScreen(location);
                    int imeTop = location[1] + root.getHeight() - insets.getInsets(WindowInsets.Type.ime()).bottom;
                    parent.getLocationOnScreen(location);
                    covered = Math.max(covered, location[1] + parent.getHeight() - imeTop);
                }
            }
            covered = Math.max(0, Math.min(covered, parent.getHeight()));
            bottom += covered;
            visibleHeight -= covered;
        }
        int width = Math.min(dp(780), Math.max(1, parent.getWidth() - left - right));
        if (p.width != width || p.leftMargin != left || p.rightMargin != right || p.bottomMargin != bottom) {
            p.width = width;
            p.leftMargin = left;
            p.rightMargin = right;
            p.bottomMargin = bottom;
            panel.setLayoutParams(p);
        }
        if (body != null && scrolling != null) {
            int maxBody = Math.max(dp(28), visibleHeight - dp(66));
            body.measure(View.MeasureSpec.makeMeasureSpec(Math.max(1, width - dp(8)), View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED));
            int bodyHeight = Math.min(maxBody, body.getMeasuredHeight());
            if (scrolling.getLayoutParams().height != bodyHeight) {
                LinearLayout.LayoutParams sp = (LinearLayout.LayoutParams) scrolling.getLayoutParams();
                sp.height = bodyHeight;
                scrolling.setLayoutParams(sp);
            }
        }
    }

    private void tab(LinearLayout row, String name, Page target) {
        Button b = button(name, () -> open(target));
        style(b, page == target);
        row.addView(b, cell(0, 38, 1));
    }

    private TextView text(String value, int size) {
        TextView t = new TextView(activity);
        t.setTextColor(Color.WHITE);
        t.setTextSize(size);
        t.setText(value);
        t.setGravity(Gravity.CENTER_VERTICAL);
        t.setPadding(dp(8), dp(5), dp(8), dp(5));
        return t;
    }

    private LinearLayout row() {
        LinearLayout line = new LinearLayout(activity);
        body.addView(line);
        return line;
    }

    private void action(LinearLayout row, String name, Runnable callback) {
        row.addView(button(name, callback), cell(0, 39, 1));
    }

    private void buildOperations() {
        body.removeAllViews();
        LinearLayout touch = group();
        LinearLayout modes = new LinearLayout(activity);
        touch.addView(modes);
        mode(modes, "屏幕触控", false);
        mode(modes, "鼠标指针", true);
        boolean trackpad = listener.isTrackpad();
        TextView modeName = text(trackpad ? "触控板模式" : "平板触控模式", 16);
        modeName.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        touch.addView(modeName);
        TextView hint = text(trackpad ? "滑动控制鼠标指针的位置。" : "轻点左键，原地长按右键。滑动只移动指针。", 14);
        hint.setTextColor(0xffdddddf);
        touch.addView(hint);
        LinearLayout settings = group();
        menuItem(settings, "显示", R.drawable.linkdesk_desktop, true, () -> open(Page.QUALITY));
        divider(settings);
        menuItem(settings, "外设", R.drawable.linkdesk_devices, true, () -> open(Page.PERIPHERALS));
        divider(settings);
        Switch audio = new Switch(activity);
        audio.setText("本机播放声音");
        audio.setTextColor(Color.WHITE);
        audio.setTextSize(16);
        audio.setMinHeight(dp(48));
        audio.setPadding(dp(8), 0, dp(8), 0);
        audio.setChecked(!listener.isAudioMuted());
        audio.setOnCheckedChangeListener((button, checked) -> listener.setAudioMuted(!checked));
        settings.addView(audio);
        LinearLayout session = group();
        menuItem(session, "网络状态", 0, true, () -> open(Page.NETWORK));
        divider(session);
        Switch hide = new Switch(activity);
        hide.setText("5 秒后收起右栏");
        hide.setTextColor(Color.WHITE);
        hide.setPadding(dp(8), 0, dp(8), 0);
        hide.setMinHeight(dp(48));
        hide.setChecked(autoHide);
        hide.setOnCheckedChangeListener((v, checked) -> {
            autoHide = checked;
            android.preference.PreferenceManager.getDefaultSharedPreferences(activity).edit()
                    .putBoolean("linkdesk_auto_hide_rail", checked).apply();
            updateRail();
        });
        session.addView(hide);
        divider(session);
        if (listener.hasPictureInPicture()) {
            menuItem(session, "小窗播放", 0, false, () -> { dismissPanel(); listener.openPictureInPicture(); });
            divider(session);
        }
        menuItem(session, "操控指南", 0, true, () -> open(Page.GUIDE));
        divider(session);
        menuItem(session, "收起右栏", 0, false, () -> { collapsed = true; dismissPanel(); buildRail(); });
        divider(session);
        menuItem(session, "退出会话", 0, false, () -> { dismissPanel(); listener.disconnect(); });
    }

    private void buildGuide() {
        guideSection("屏幕触控", "轻点桌面可单击左键，原地长按可单击右键。按住并滑动会移动指针。");
        guideSection("鼠标指针", "在「操作」中切换到「鼠标指针」，即可把屏幕当作触控板，相对移动指针。");
        guideSection("键盘", "轻点右栏「键盘」打开中文输入法。也可以切到「快捷键」或「电脑键盘」。在电脑键盘上先选 Ctrl 等修饰键，再按字母键。轻点「关闭」回到串流。");
        guideSection("桌面与窗口", "右栏「显示桌面」发送 Win+D，「展示所有窗口」发送 Win+Tab。按系统返回键可收起面板。");
    }

    private void guideSection(String title, String description) {
        LinearLayout card = group();
        TextView heading = text(title, 16);
        heading.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        card.addView(heading);
        card.addView(text(description, 14));
    }

    private LinearLayout group() {
        LinearLayout group = column();
        group.setBackground(shape(GROUP, 12));
        group.setPadding(dp(4), dp(4), dp(4), dp(4));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT);
        p.bottomMargin = dp(12);
        body.addView(group, p);
        return group;
    }

    private void divider(LinearLayout group) {
        View line = new View(activity);
        line.setBackgroundColor(0x24ffffff);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(MATCH_PARENT, dp(1));
        p.setMargins(dp(8), 0, dp(8), 0);
        group.addView(line, p);
    }

    private void menuItem(LinearLayout group, String name, int icon, boolean navigates, Runnable action) {
        LinearLayout row = new LinearLayout(activity);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setMinimumHeight(dp(48));
        row.setContentDescription(name);
        row.setFocusable(true);
        row.setBackground(new RippleDrawable(ColorStateList.valueOf(0x55ffffff), shape(GROUP, 8), null));
        row.setOnClickListener(v -> action.run());
        group.addView(row);
        TextView title = text(name, 16);
        if (icon != 0) {
            Drawable drawable = activity.getDrawable(icon);
            drawable.setBounds(0, 0, dp(22), dp(22));
            title.setCompoundDrawables(drawable, null, null, null);
            title.setCompoundDrawablePadding(dp(10));
        }
        title.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        row.addView(title, new LinearLayout.LayoutParams(0, WRAP_CONTENT, 1));
        if (navigates) {
            TextView arrow = text("›", 22);
            arrow.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            row.addView(arrow);
        }
    }

    private void mode(LinearLayout modes, String title, boolean trackpad) {
        Button b = button(title, () -> { listener.setTrackpad(trackpad); buildOperations(); });
        style(b, listener.isTrackpad() == trackpad);
        modes.addView(b, cell(0, 48, 1));
    }

    private void renderDevices() {
        if (page != Page.PERIPHERALS) return;
        body.removeAllViews();
        List<String> gamepads = new ArrayList<>(), keyboards = new ArrayList<>(), mice = new ArrayList<>();
        for (int id : inputs.getInputDeviceIds()) {
            InputDevice device = inputs.getInputDevice(id);
            if (device == null || device.isVirtual()) continue;
            String name = device.getName();
            if (device.getKeyboardType() == InputDevice.KEYBOARD_TYPE_ALPHABETIC) keyboards.add(name);
            if (device.supportsSource(InputDevice.SOURCE_TOUCHPAD)) mice.add(name + "（触控板）");
            else if (device.supportsSource(InputDevice.SOURCE_MOUSE) || device.supportsSource(InputDevice.SOURCE_MOUSE_RELATIVE)) mice.add(name);
            if (device.supportsSource(InputDevice.SOURCE_GAMEPAD) || device.supportsSource(InputDevice.SOURCE_JOYSTICK)) gamepads.add(name);
        }
        LinearLayout devices = group();
        deviceList(devices, "手柄", gamepads);
        divider(devices);
        deviceList(devices, "键盘", keyboards);
        divider(devices);
        deviceList(devices, "鼠标与触控板", mice);
    }

    private void deviceList(LinearLayout group, String title, List<String> names) {
        LinearLayout header = new LinearLayout(activity);
        header.setGravity(Gravity.CENTER_VERTICAL);
        header.setMinimumHeight(dp(48));
        group.addView(header);
        header.addView(text(title, 16), new LinearLayout.LayoutParams(0, WRAP_CONTENT, 1));
        header.addView(text(names.isEmpty() ? "无" : Integer.toString(names.size()), 14));
        for (String name : names) group.addView(text(name, 14));
    }

    @Override public void onInputDeviceAdded(int deviceId) { renderDevices(); }
    @Override public void onInputDeviceRemoved(int deviceId) { renderDevices(); }
    @Override public void onInputDeviceChanged(int deviceId) { renderDevices(); }

    private void buildIme() {
        LinkDeskImeEditor input = new LinkDeskImeEditor(activity, listener);
        editor = input;
        input.setTextColor(Color.WHITE);
        input.setHintTextColor(0xffbdcbd7);
        input.setTextSize(15);
        input.setSingleLine(true);
        input.setInputType(InputType.TYPE_CLASS_TEXT);
        input.setImeOptions(EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_FLAG_NO_FULLSCREEN | EditorInfo.IME_ACTION_NONE);
        input.setHint("使用系统输入法，确认候选后发送");
        body.addView(input, new LinearLayout.LayoutParams(MATCH_PARENT, dp(42)));
        input.requestFocus();
        input.post(() -> {
            if (editor == input) ime.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT);
        });
    }

    private void shortcut(LinearLayout row, String label, int... combo) {
        action(row, label, () -> listener.sendChord(combo));
    }

    private void buildShortcuts() {
        LinearLayout a = row();
        shortcut(a, "复制 Ctrl+C", KEYCODE_CTRL_LEFT, KEYCODE_C);
        shortcut(a, "粘贴 Ctrl+V", KEYCODE_CTRL_LEFT, KEYCODE_V);
        shortcut(a, "剪切 Ctrl+X", KEYCODE_CTRL_LEFT, KEYCODE_X);
        LinearLayout b = row();
        shortcut(b, "全选 Ctrl+A", KEYCODE_CTRL_LEFT, KEYCODE_A);
        shortcut(b, "撤销 Ctrl+Z", KEYCODE_CTRL_LEFT, KEYCODE_Z);
        shortcut(b, "切换窗口 Alt+Tab", KEYCODE_ALT_LEFT, KEYCODE_TAB);
        LinearLayout c = row();
        shortcut(c, "显示桌面 Win+D", KEYCODE_META_LEFT, KEYCODE_D);
        shortcut(c, "任务视图 Win+Tab", KEYCODE_META_LEFT, KEYCODE_TAB);
        shortcut(c, "文件管理 Win+E", KEYCODE_META_LEFT, KEYCODE_E);
    }

    private void buildPc() {
        body.removeAllViews();
        LinearLayout mods = row();
        modifier(mods, "Ctrl", KEYCODE_CTRL_LEFT);
        modifier(mods, "Alt", KEYCODE_ALT_LEFT);
        modifier(mods, "Shift", KEYCODE_SHIFT_LEFT);
        modifier(mods, "Win", KEYCODE_META_LEFT);
        action(mods, symbolPage ? "字母数字 ›" : "功能符号 ›", () -> {
            releaseKeys();
            symbolPage = !symbolPage;
            buildPc();
        });
        if (!symbolPage) {
            characters("1234567890");
            characters("QWERTYUIOP");
            characters("ASDFGHJKL");
            characters("ZXCVBNM");
            LinearLayout r = row();
            key(r, "Esc", KEYCODE_ESCAPE); key(r, "Tab", KEYCODE_TAB);
            key(r, "空格", KEYCODE_SPACE); key(r, "退格", KEYCODE_DEL); key(r, "回车", KEYCODE_ENTER);
        } else {
            LinearLayout functions = row();
            for (int i = 0; i < 12; i++) key(functions, "F" + (i + 1), KEYCODE_F1 + i);
            LinearLayout punct = row();
            String[] labels = {"`", "-", "=", "[", "]", "\\", ";", "'", ",", ".", "/"};
            int[] codes = {KEYCODE_GRAVE, KEYCODE_MINUS, KEYCODE_EQUALS, KEYCODE_LEFT_BRACKET, KEYCODE_RIGHT_BRACKET,
                    KEYCODE_BACKSLASH, KEYCODE_SEMICOLON, KEYCODE_APOSTROPHE, KEYCODE_COMMA, KEYCODE_PERIOD, KEYCODE_SLASH};
            for (int i = 0; i < codes.length; i++) key(punct, labels[i], codes[i]);
            LinearLayout nav = row();
            key(nav, "Insert", KEYCODE_INSERT); key(nav, "Delete", KEYCODE_FORWARD_DEL);
            key(nav, "Home", KEYCODE_MOVE_HOME); key(nav, "End", KEYCODE_MOVE_END);
            key(nav, "PgUp", KEYCODE_PAGE_UP); key(nav, "PgDn", KEYCODE_PAGE_DOWN);
            LinearLayout arrows = row();
            key(arrows, "←", KEYCODE_DPAD_LEFT); key(arrows, "↑", KEYCODE_DPAD_UP);
            key(arrows, "↓", KEYCODE_DPAD_DOWN); key(arrows, "→", KEYCODE_DPAD_RIGHT);
            key(arrows, "Caps Lock", KEYCODE_CAPS_LOCK); key(arrows, "PrtSc", KEYCODE_SYSRQ);
        }
    }

    private void characters(String keys) {
        LinearLayout r = row();
        for (char c : keys.toCharArray()) {
            int code = c >= 'A' ? KEYCODE_A + c - 'A' : KEYCODE_0 + c - '0';
            key(r, Character.toString(c), code);
        }
    }

    private void modifier(LinearLayout row, String label, int code) {
        Button b = button(label, () -> {
            if (!pressed.isEmpty()) return;
            if (!modifiers.remove(code)) modifiers.add(code);
            style(modifierButtons.get(code), modifiers.contains(code));
        });
        modifierButtons.put(code, b);
        row.addView(b, cell(0, 36, 1));
    }

    private void key(LinearLayout row, String label, int code) {
        Button b = button(label, () -> { keyDown(code); keyUp(code); });
        b.setOnTouchListener(new View.OnTouchListener() {
            int pointer = -1;
            @Override public boolean onTouch(View v, MotionEvent event) {
                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    pointer = event.getPointerId(0);
                    keyDown(code);
                    v.setPressed(true);
                } else if (action == MotionEvent.ACTION_CANCEL || action == MotionEvent.ACTION_UP ||
                        (action == MotionEvent.ACTION_POINTER_UP && pointer == event.getPointerId(event.getActionIndex()))) {
                    keyUp(code);
                    pointer = -1;
                    v.setPressed(false);
                }
                return true;
            }
        });
        row.addView(b, cell(0, 36, 1));
    }

    private void keyDown(int code) {
        if (pressed.contains(code)) return;
        if (pressed.isEmpty()) for (int mod : modifiers) listener.key(mod, true);
        pressed.add(code);
        listener.key(code, true);
    }

    private void keyUp(int code) {
        if (!pressed.remove(code)) return;
        listener.key(code, false);
        if (pressed.isEmpty()) {
            List<Integer> held = new ArrayList<>(modifiers);
            for (int i = held.size() - 1; i >= 0; i--) listener.key(held.get(i), false);
            modifiers.clear();
            for (Button b : modifierButtons.values()) style(b, false);
        }
    }

    private void releaseKeys() {
        for (int key : new ArrayList<>(pressed)) keyUp(key);
        modifiers.clear();
        modifierButtons.clear();
    }
}
