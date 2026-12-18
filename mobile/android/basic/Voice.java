package io.yzfly.dianmo;
import android.widget.LinearLayout;

// The standard build has no RECORD_AUDIO permission, model or inference runtime.
final class Voice {
    static void settings(Main host, LinearLayout page) {}
    String label(Ime host) { return null; }
    void toggle(Ime host) {}
    void cancel() {}
}
