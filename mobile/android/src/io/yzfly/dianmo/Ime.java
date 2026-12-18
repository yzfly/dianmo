package io.yzfly.dianmo;

import android.content.res.AssetManager;
import android.content.res.Configuration;
import android.graphics.drawable.GradientDrawable;
import android.inputmethodservice.InputMethodService;
import android.os.Handler;
import android.text.InputType;
import android.view.*;
import android.view.inputmethod.*;
import android.widget.*;
import java.nio.charset.StandardCharsets;
import java.util.HashSet;

public class Ime extends InputMethodService {
    static { System.loadLibrary("dianmo"); }
    private native long create(AssetManager assets);
    private native void destroy(long session);
    private native void reset(long session, int mode);
    private native int press(long session, String key, int candidate);
    private native int mode(long session);
    private native int count(long session);
    private native byte[] read(long session, int field);
    private long session;
    private final Voice voice = new Voice();
    private final Handler handler = new Handler(android.os.Looper.getMainLooper());
    private final HashSet<Integer> consumed = new HashSet<>();
    private LinearLayout board, bar;
    private HorizontalScrollView scroll;
    private int drawnMode = -1;
    private boolean privateField, numeric;
    private int rowHeight;
    private String value(int field) { return new String(read(session, field), StandardCharsets.UTF_8); }
    private int dp(float v) { return Math.round(v * getResources().getDisplayMetrics().density); }
    private boolean dark() {
        return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
    }
    @Override public void onCreate() {
        super.onCreate();
        session = create(getAssets());
        if (session == 0) throw new OutOfMemoryError();
    }
    @Override public boolean onEvaluateFullscreenMode() { return false; }
    @Override public boolean onEvaluateInputViewShown() { return true; }

    @Override public void onStartInput(EditorInfo info, boolean restarting) {
        super.onStartInput(info, restarting);
        clearSession();
        int type = info.inputType & InputType.TYPE_MASK_CLASS;
        int variant = info.inputType & InputType.TYPE_MASK_VARIATION;
        numeric = type == InputType.TYPE_CLASS_NUMBER || type == InputType.TYPE_CLASS_PHONE
                || type == InputType.TYPE_CLASS_DATETIME;
        privateField = type == InputType.TYPE_CLASS_TEXT &&
                (variant == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                 variant == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                 variant == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD)
                || type == InputType.TYPE_CLASS_NUMBER && variant == InputType.TYPE_NUMBER_VARIATION_PASSWORD;
        int normal = getSharedPreferences("prefs", 0).getInt("layout", 0);
        reset(session, numeric ? 4 : privateField ? 2 : normal);
        render();
    }
    private void clearSession() {
        handler.removeCallbacksAndMessages(null);
        voice.cancel();
        consumed.clear();
        reset(session, 0);
    }
    @Override public void onFinishInputView(boolean finishing) {
        handler.removeCallbacksAndMessages(null);
        voice.cancel();
        reset(session, mode(session));
        super.onFinishInputView(finishing);
    }
    @Override public void onStartInputView(EditorInfo info, boolean restarting) {
        super.onStartInputView(info, restarting);
        render();
    }
    @Override public void onFinishInput() { clearSession(); super.onFinishInput(); }
    @Override public void onDestroy() {
        clearSession();
        super.onDestroy();
        destroy(session);
        session = 0;
    }
    private LinearLayout row() {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER);
        return row;
    }
    @Override public View onCreateInputView() {
        board = new LinearLayout(this);
        board.setOrientation(LinearLayout.VERTICAL);
        board.setBackgroundColor(dark() ? 0xff20232a : 0xffe4e9f1);
        board.setPadding(dp(2), 0, dp(2), dp(4));
        int h = getResources().getConfiguration().screenHeightDp;
        rowHeight = dp(h < 440 ? 42 : h > 850 ? 59 : 52);
        scroll = new HorizontalScrollView(this);
        scroll.setHorizontalScrollBarEnabled(false);
        scroll.setFillViewport(true);
        bar = row();
        scroll.addView(bar);
        board.addView(scroll, -1, dp(h < 440 ? 40 : 48));
        drawnMode = -1;
        render();
        return board;
    }

    private TextView button(String text, boolean special) {
        TextView view = new TextView(this);
        view.setText(text);
        view.setSingleLine();
        view.setGravity(Gravity.CENTER);
        view.setClickable(true);
        view.setFocusable(true);
        view.setTextSize(text.length() == 1 ? 21 : 16);
        boolean accent = text.equals("回车");
        view.setTextColor(accent || dark() ? 0xffffffff : 0xff1b2a44);
        GradientDrawable shape = new GradientDrawable();
        shape.setCornerRadius(dp(7));
        shape.setColor(accent ? 0xff315eca : dark() ? special ? 0xff383e4c : 0xff51596a :
            special ? 0xffcbd5e4 : 0xffffffff);
        view.setBackground(new android.graphics.drawable.RippleDrawable(
            android.content.res.ColorStateList.valueOf(0x663177ff), shape, null));
        view.setOnClickListener(v -> key(text, -1));
        return view;
    }
    private void tool(String label) {
        TextView v = button(label, true);
        v.setBackgroundColor(0);
        v.setTextSize(15);
        bar.addView(v, new LinearLayout.LayoutParams(dp(62), -1, 1));
    }
    void render() {
        if (board == null || session == 0) return;
        int layout = mode(session);
        if (drawnMode != layout) {
            drawnMode = layout;
            board.removeViews(1, board.getChildCount() - 1);
            for (int i = 0; i < 4; i++) {
                LinearLayout line = row();
                String[] keys = value(-3-i).split(" ");
                if (i == 1 && keys.length == 9) line.setPadding(dp(14), 0, dp(14), 0);
                for (String text : keys) {
                    boolean space = text.equals("空格"), del = text.equals("⌫");
                    float w = space ? 3 : keys.length == 9 && (del || text.equals("九键") || text.startsWith("⇧")) ? 1.5f :
                        text.equals("回车") ? 1.6f : 1;
                    TextView b = button(text, del || (!space && text.length() > 1 && !Character.isDigit(text.charAt(0))));
                    if (space || del) b.setOnTouchListener(new Gesture(space));
                    LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -1, w);
                    p.setMargins(dp(2), dp(3), dp(2), dp(3));
                    line.addView(b, p);
                }
                board.addView(line, -1, rowHeight);
            }
        }
        bar.removeAllViews();
        scroll.scrollTo(0, 0);
        String raw = value(-2);
        if (raw.isEmpty()) {
            tool("换键盘");
            tool("符号");
            tool("←");
            tool("→");
            String label = privateField || numeric ? null : voice.label(this);
            if (label != null) {
                TextView b = button(label, true);
                b.setOnClickListener(v -> voice.toggle(this));
                bar.addView(b, dp(72), -1);
            }
            tool("收起");
        } else {
            TextView code = button(raw, false);
            code.setTextColor(dark() ? 0xffadcdff : 0xff2348aa);
            code.setOnClickListener(v -> key("回车", -1));
            code.setPadding(dp(12), 0, dp(12), 0);
            code.setBackgroundColor(0);
            bar.addView(code, -2, -1);
            for (int i = 0; i < count(session); i++) {
                final int index = i;
                TextView b = button(value(i), false);
                b.setTextSize(20);
                b.setPadding(dp(14), 0, dp(14), 0);
                b.setBackgroundColor(0);
                b.setOnClickListener(v -> key(null, index));
                bar.addView(b, -2, -1);
            }
        }
    }

    private class Gesture implements View.OnTouchListener, Runnable {
        final boolean space;
        boolean moved;
        float anchor;
        Gesture(boolean space) { this.space = space; }
        @Override public void run() {
            moved = true;
            key("⌫", -1);
            handler.postDelayed(this, 68);
        }
        @Override public boolean onTouch(View view, MotionEvent event) {
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    moved = false;
                    view.setPressed(true);
                    anchor = event.getRawX();
                    if (!space) handler.postDelayed(this, 390);
                    break;
                case MotionEvent.ACTION_MOVE:
                    float delta = event.getRawX() - anchor;
                    if (space && value(-2).isEmpty() && Math.abs(delta) >= dp(13)) {
                        moved = true;
                        key(delta < 0 ? "←" : "→", -1);
                        anchor = event.getRawX();
                    }
                    break;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    handler.removeCallbacks(this);
                    view.setPressed(false);
                    if (!moved && event.getActionMasked() == MotionEvent.ACTION_UP) view.performClick();
                    break;
            }
            return true;
        }
    }
    private void key(String label, int candidate) {
        InputConnection c = getCurrentInputConnection();
        if (c == null) return;
        if (privateField && ("中".equals(label) || "九键".equals(label) || "全拼".equals(label))) return;
        int before = mode(session);
        int action = press(session, label, candidate);
        if (privateField && mode(session) < 2) reset(session, 2);
        if (before != mode(session)) {
            handler.removeCallbacksAndMessages(null);
            if (!privateField && !numeric && mode(session) <= 2)
                getSharedPreferences("prefs", 0).edit().putInt("layout", mode(session)).apply();
        }
        switch (action) {
            case 1: c.commitText(value(-1), 1); break;
            case 2: sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL); break;
            case 3: if (!sendDefaultEditorAction(true)) sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER); break;
            case 4: sendDownUpKeyEvents(KeyEvent.KEYCODE_DPAD_LEFT); break;
            case 5: sendDownUpKeyEvents(KeyEvent.KEYCODE_DPAD_RIGHT); break;
            case 6: getSystemService(InputMethodManager.class).showInputMethodPicker(); break;
            case 7: requestHideSelf(0); break;
        }
        render();
    }
    @Override public boolean onKeyDown(int code, KeyEvent e) {
        if (privateField || numeric || !e.hasNoModifiers() || getCurrentInputConnection() == null)
            return super.onKeyDown(code, e);
        int ch = e.getUnicodeChar();
        boolean composing = !value(-2).isEmpty();
        if (mode(session) == 0 && ch >= 'a' && ch <= 'z') key(Character.toString((char)ch), -1);
        else if (composing && code == KeyEvent.KEYCODE_DEL) key("⌫", -1);
        else if (composing && code == KeyEvent.KEYCODE_SPACE) key("空格", -1);
        else if (composing && code == KeyEvent.KEYCODE_ENTER) key("回车", -1);
        else if (composing && code == KeyEvent.KEYCODE_ESCAPE) key("重输", -1);
        else if (composing && ch >= '1' && ch <= '9' && ch-'1' < count(session)) key(null, ch-'1');
        else return super.onKeyDown(code, e);
        consumed.add(code);
        return true;
    }
    @Override public boolean onKeyUp(int code, KeyEvent e) {
        return consumed.remove(code) || super.onKeyUp(code, e);
    }
}
