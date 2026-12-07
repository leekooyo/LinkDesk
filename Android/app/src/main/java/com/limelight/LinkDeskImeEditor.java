package com.limelight;

import android.annotation.TargetApi;
import android.content.Context;
import android.os.Build;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.KeyEvent;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputConnectionWrapper;
import android.view.inputmethod.TextAttribute;
import android.widget.EditText;

/** Hosts the Android IME's local composition. Send committed edits once and discard abandoned candidates. */
final class LinkDeskImeEditor extends EditText {
    private final LinkDeskSessionControls.Listener listener;
    private final Runnable flush = this::flushFinal;
    private boolean active = true;
    private CommitConnection current;

    LinkDeskImeEditor(Context context, LinkDeskSessionControls.Listener listener) {
        super(context);
        this.listener = listener;
        // Hardware input, accessibility insertions and clipboard paste can bypass the IME connection.
        addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {}
            @Override public void afterTextChanged(Editable value) {
                if (active && value.length() > 0) {
                    removeCallbacks(flush);
                    post(flush);
                }
            }
        });
        setOnEditorActionListener((v, id, event) -> {
            if (event != null || !active) return false;
            if (!hasComposition()) {
                flushFinal();
                listener.sendChord(KeyEvent.KEYCODE_ENTER);
            }
            return true;
        });
    }

    private boolean hasComposition() {
        return BaseInputConnection.getComposingSpanStart(getText()) >= 0;
    }

    private void flushFinal() {
        Editable value = getText();
        if (!active || value.length() == 0 || hasComposition()) return;
        String committed = value.toString();
        value.clear();
        listener.sendText(committed);
    }

    void deactivate() {
        flushFinal();
        active = false;
        current = null;
        removeCallbacks(flush);
        getText().clear();
    }

    @Override public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
        InputConnection target = super.onCreateInputConnection(outAttrs);
        if (target == null || !active) return null;
        current = Build.VERSION.SDK_INT >= 33 ? new ModernConnection(target) : new CommitConnection(target);
        return current;
    }

    private class CommitConnection extends InputConnectionWrapper {
        CommitConnection(InputConnection target) { super(target, false); }

        boolean live() { return active && current == this; }

        @Override public boolean commitText(CharSequence text, int newCursorPosition) {
            if (!live()) return true;
            boolean ok = super.commitText(text, newCursorPosition);
            if (ok) flushFinal();
            return ok;
        }

        @Override public boolean finishComposingText() {
            if (!live()) return true;
            boolean ok = super.finishComposingText();
            if (ok) flushFinal();
            return ok;
        }

        @Override public boolean setComposingText(CharSequence text, int cursor) {
            return !live() || super.setComposingText(text, cursor);
        }

        boolean deleteRemote(int before, int after) {
            if (!live()) return true;
            if (getText().length() != 0 || before != 1 || after != 0) return false;
            listener.sendChord(KeyEvent.KEYCODE_DEL);
            return true;
        }

        @Override public boolean deleteSurroundingText(int before, int after) {
            return deleteRemote(before, after) || super.deleteSurroundingText(before, after);
        }

        @TargetApi(24)
        @Override public boolean deleteSurroundingTextInCodePoints(int before, int after) {
            return deleteRemote(before, after) || super.deleteSurroundingTextInCodePoints(before, after);
        }
    }

    @TargetApi(33)
    private final class ModernConnection extends CommitConnection {
        ModernConnection(InputConnection target) { super(target); }

        @Override public boolean commitText(CharSequence text, int cursor, TextAttribute attribute) {
            if (!live()) return true;
            boolean ok = super.commitText(text, cursor, attribute);
            if (ok) flushFinal();
            return ok;
        }

        @Override public boolean setComposingText(CharSequence text, int cursor, TextAttribute attribute) {
            return !live() || super.setComposingText(text, cursor, attribute);
        }
    }

    @Override public boolean onKeyDown(int keyCode, KeyEvent event) {
        if (active && (keyCode == KeyEvent.KEYCODE_DEL || keyCode == KeyEvent.KEYCODE_ENTER) &&
                !hasComposition() && getText().length() == 0) {
            listener.sendChord(keyCode);
            return true;
        }
        return super.onKeyDown(keyCode, event);
    }

    @Override public boolean onKeyUp(int keyCode, KeyEvent event) {
        if (active && (keyCode == KeyEvent.KEYCODE_DEL || keyCode == KeyEvent.KEYCODE_ENTER)) return true;
        return super.onKeyUp(keyCode, event);
    }
}
