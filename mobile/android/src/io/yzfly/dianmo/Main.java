package io.yzfly.dianmo;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.provider.Settings;
import android.view.inputmethod.InputMethodManager;
import android.widget.*;

public class Main extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        ScrollView scroll = new ScrollView(this);
        scroll.setFitsSystemWindows(true);
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        int pad = Math.round(getResources().getDisplayMetrics().density * 24);
        page.setPadding(pad, pad * 2, pad, pad);
        TextView title = new TextView(this);
        title.setText("点墨");
        title.setTextSize(32);
        title.setTextColor(0xff233756);
        page.addView(title);
        TextView tip = new TextView(this);
        tip.setText("全拼或九键输入中文，滑动空格移动光标，长按退格连续删除。\n");
        tip.setTextSize(16);
        page.addView(tip);
        Button enable = new Button(this);
        enable.setText("1   在系统设置中启用点墨");
        enable.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)));
        page.addView(enable);
        Button choose = new Button(this);
        choose.setText("2   选择点墨键盘");
        choose.setOnClickListener(v -> getSystemService(InputMethodManager.class).showInputMethodPicker());
        page.addView(choose);
        EditText sample = new EditText(this);
        sample.setHint("在这里试试 nihao");
        sample.setMinLines(2);
        sample.setSaveEnabled(false);
        page.addView(sample);
        Voice.settings(this, page);
        scroll.addView(page);
        setContentView(scroll);
    }
}
