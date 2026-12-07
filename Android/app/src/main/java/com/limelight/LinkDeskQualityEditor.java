package com.limelight;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.limelight.preferences.PreferenceConfiguration;

import static android.view.ViewGroup.LayoutParams.MATCH_PARENT;
import static android.view.ViewGroup.LayoutParams.WRAP_CONTENT;

/** Appends a session-scoped draft to the scrolling display panel. Removing it discards the draft. */
public final class LinkDeskQualityEditor {
    public interface OnApply {
        void apply(LinkDeskQuality.Values target, boolean reconnect);
    }

    private static final int CARD = 0xff30353b, CHIP = 0xff424950, BLUE = 0xff176baf;
    private final Activity activity;
    private final LinearLayout page;
    private final LinkDeskQuality.Values current;
    private final LinkDeskQuality draft;
    private final String blockReason;
    private final OnApply callback;
    private boolean submitted;

    public static void attach(Activity activity, LinearLayout body, LinkDeskQuality.Values current,
                              String activeDecoderName, String activeMime, String reconnectBlockReason,
                              OnApply onApply) {
        LinkDeskQuality.Options options = LinkDeskQualityCapabilities.read(activity, current, activeDecoderName, activeMime);
        new LinkDeskQualityEditor(activity, body, current, options, reconnectBlockReason, onApply).render();
    }

    private LinkDeskQualityEditor(Activity activity, LinearLayout body, LinkDeskQuality.Values current,
                                  LinkDeskQuality.Options options, String blockReason, OnApply callback) {
        this.activity = activity;
        this.current = current;
        this.blockReason = blockReason;
        this.callback = callback;
        this.draft = new LinkDeskQuality(current, options, (w, h, f) ->
                PreferenceConfiguration.getDefaultBitrate(w + "x" + h, String.valueOf(f)));
        page = column();
        body.addView(page, MATCH_PARENT, WRAP_CONTENT);
    }

    private int dp(int value) {
        return Math.round(value * activity.getResources().getDisplayMetrics().density);
    }

    private LinearLayout column() {
        LinearLayout layout = new LinearLayout(activity);
        layout.setOrientation(LinearLayout.VERTICAL);
        return layout;
    }

    private GradientDrawable shape(int color) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(color);
        shape.setCornerRadius(dp(8));
        return shape;
    }

    private TextView label(LinearLayout parent, String value, boolean heading) {
        TextView text = new TextView(activity);
        text.setText(value);
        text.setTextSize(heading ? 15 : 13);
        text.setTextColor(heading ? Color.WHITE : 0xffd4d9de);
        if (heading) text.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        text.setPadding(dp(4), dp(3), dp(4), dp(3));
        parent.addView(text);
        return text;
    }

    private LinearLayout section(String title) {
        LinearLayout group = column();
        group.setPadding(dp(6), dp(5), dp(6), dp(5));
        group.setBackground(shape(CARD));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT);
        lp.topMargin = dp(6);
        page.addView(group, lp);
        label(group, title, true);
        return group;
    }

    private Button button(String title, boolean selected, Runnable click) {
        Button button = new Button(activity);
        button.setText(title);
        button.setTextColor(Color.WHITE);
        button.setTextSize(14);
        button.setAllCaps(false);
        button.setGravity(Gravity.CENTER);
        button.setMinWidth(0);
        button.setMinimumWidth(0);
        button.setMinHeight(dp(48));
        button.setMinimumHeight(dp(48));
        button.setPadding(dp(4), dp(3), dp(4), dp(3));
        button.setSelected(selected);
        button.setBackground(new RippleDrawable(ColorStateList.valueOf(0x44ffffff),
                shape(selected ? BLUE : CHIP), null));
        button.setOnClickListener(v -> click.run());
        return button;
    }

    /** Wrap the choices after two columns so long sizes remain readable on narrow panels. */
    private final class Choices {
        final LinearLayout group;
        LinearLayout row;
        int count;

        Choices(LinearLayout group) { this.group = group; }

        void add(String title, boolean selected, Runnable click) {
            if (count++ % 2 == 0) {
                row = new LinearLayout(activity);
                group.addView(row, MATCH_PARENT, WRAP_CONTENT);
            }
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, WRAP_CONTENT, 1);
            lp.setMargins(dp(2), dp(2), dp(2), dp(2));
            row.addView(button(title, selected, click), lp);
        }
    }

    private void render() {
        page.removeAllViews();
        LinkDeskQuality.Values target = draft.target();
        label(page, "当前请求  " + summary(current), false);
        LinearLayout frameGroup = section("请求帧率");
        Choices frames = new Choices(frameGroup);
        for (int fps : draft.size().rates) {
            frames.add(fps + " FPS", target.fps == fps, () -> {
                draft.selectFps(fps);
                render();
            });
        }
        LinearLayout quality = section("目标视频码率");
        Choices modes = new Choices(quality);
        addMode(modes, "自动", LinkDeskQuality.Mode.AUTO);
        addMode(modes, "高清 · 8 Mbps", LinkDeskQuality.Mode.HD);
        addMode(modes, "超清 · 14 Mbps", LinkDeskQuality.Mode.ULTRA);
        addMode(modes, "原画 · 30 Mbps", LinkDeskQuality.Mode.ORIGINAL);
        addMode(modes, "自定义", LinkDeskQuality.Mode.CUSTOM);
        if (target.mode == LinkDeskQuality.Mode.CUSTOM) {
            quality.addView(button("编辑码率 · " + LinkDeskQuality.mbps(target.bitrateKbps) + " Mbps",
                    false, this::editCustom), MATCH_PARENT, WRAP_CONTENT);
        }
        label(quality, "目标 " + LinkDeskQuality.mbps(target.bitrateKbps) + " Mbps，预计约 " +
                LinkDeskQuality.mbPerMinute(target.bitrateKbps) + " MB/分钟。音频和传输开销另计。", false);

        Choices resolutions = new Choices(section("串流分辨率"));
        for (LinkDeskQuality.Size size : draft.options.sizes()) {
            resolutions.add(size.width + " × " + size.height, size == draft.size(), () -> {
                draft.selectSize(size.width, size.height);
                render();
            });
        }

        boolean reconnect = blockReason == null || blockReason.isEmpty();
        LinearLayout actions = section("应用设置");
        label(actions, "所选目标  " + summary(target), false);
        label(actions, reconnect ? "重连时画面会短暂中断。" : blockReason, false);
        Button apply = button(reconnect ? "应用并重连" : "保存供下次连接", true, () -> confirm(reconnect));
        apply.setEnabled(draft.changed() && !submitted);
        apply.setAlpha(apply.isEnabled() ? 1f : 0.45f);
        actions.addView(apply, MATCH_PARENT, WRAP_CONTENT);
    }

    private void addMode(Choices choices, String title, LinkDeskQuality.Mode mode) {
        choices.add(title, draft.target().mode == mode, () -> {
            draft.selectMode(mode);
            render();
        });
    }

    private String summary(LinkDeskQuality.Values value) {
        return value.width + " × " + value.height + " · " + value.fps + " FPS · " +
                LinkDeskQuality.mbps(value.bitrateKbps) + " Mbps";
    }

    private void editCustom() {
        final EditText entry = new EditText(activity);
        entry.setSingleLine(true);
        entry.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL);
        entry.setText(LinkDeskQuality.mbps(draft.target().bitrateKbps));
        entry.selectAll();
        final AlertDialog dialog = new AlertDialog.Builder(activity)
                .setTitle("自定义目标码率")
                .setMessage("0.5 至 150 Mbps，每次递增 0.5 Mbps")
                .setView(entry).setNegativeButton("取消", null).setPositiveButton("确定", null).create();
        dialog.setOnShowListener(ignored -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            if (!page.isShown()) { dialog.dismiss(); return; }
            if (draft.custom(entry.getText().toString().trim())) {
                dialog.dismiss();
                render();
            } else {
                entry.setError("请输入 0.5 至 150 之间的数值，步长为 0.5");
            }
        }));
        entry.requestFocus();
        dialog.getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);
        dialog.show();
    }

    private void confirm(boolean reconnect) {
        if (!draft.changed() || submitted) return;
        final LinkDeskQuality.Values target = draft.target();
        String action = reconnect ? "应用并重连" : "保存供下次连接";
        String explanation = reconnect ? "将短暂中断画面，并尝试恢复当前应用。" :
                "当前画面继续使用原参数。下次连接将使用所选目标。";
        new AlertDialog.Builder(activity).setTitle(action)
                .setMessage(summary(target) + "\n" + explanation)
                .setNegativeButton("取消", null)
                .setPositiveButton(action, (dialog, which) -> {
                    if (!page.isShown() || submitted) return;
                    submitted = true;
                    render();
                    callback.apply(target, reconnect);
                }).show();
    }
}
