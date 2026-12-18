#include "app.h"
#include <unistd.h>

void reset(App *a) {
    panel_cancel_hold(a);
    voice_cancel(a);
    dm_key(&a->kb, "重输");
    a->offset = 0;
}

void focus_changed(App *a) {
    reset(a);
    if (a->editor.sensitive) panel_hide(a);
    else if (a->automatic && a->editor.node && !a->settings) panel_show(a);
    else panel_refresh(a);
}

static void draft_edit(App *a, int action, const char *value) {
    GtkEditable *field = GTK_EDITABLE(a->draft);
    int left, right;
    if (!gtk_editable_get_selection_bounds(field, &left, &right))
        left = right = gtk_editable_get_position(field);
    if (action == DM_LEFT || action == DM_RIGHT) {
        int n = gtk_entry_get_text_length(GTK_ENTRY(field));
        int pos = action == DM_LEFT ? left - 1 : right + 1;
        gtk_editable_set_position(field, CLAMP(pos, 0, n));
        return;
    }
    if (action == DM_ENTER) {
        draft_copy(a);
        return;
    }
    if (action == DM_DELETE && left == right && left > 0) left--;
    if (left != right) gtk_editable_delete_text(field, left, right);
    if (action == DM_TEXT) gtk_editable_insert_text(field, value, -1, &left);
    gtk_editable_set_position(field, left);
}

void apply(App *a, int action) {
    a->offset = 0;
    const char *message = NULL;
    if (action != DM_NONE) {
        const char *value = a->kb.output;
        if (a->settings || !a->editor.node) {
            draft_edit(a, action, value);
        } else if (!editor_write(a, action, value)) {
            if (action == DM_TEXT && !a->editor.sensitive) {
                draft_edit(a, action, value);
                message = "已暂存 · 点「复制」后到目标应用粘贴";
            } else {
                message = "当前应用不支持这个操作";
            }
        }
    }
    panel_refresh(a);
    if (message) status(a, message);
}

void tap(App *a, const char *label) {
    if (a->editor.sensitive) return;
    voice_cancel(a);
    if (!strcmp(label, "空格") && a->kb.count) pick(a, a->offset);
    else apply(a, dm_key(&a->kb, label));
}

void pick(App *a, int i) {
    if (!a->editor.sensitive && i >= a->offset && i < a->offset + a->page_size && i < a->kb.count)
        apply(a, dm_pick(&a->kb, i));
}

void page(App *a, int step) {
    int offset = a->offset + step * a->page_size;
    if (offset >= 0 && offset < a->kb.count) {
        a->offset = offset;
        panel_refresh(a);
    }
}

// Only the local scratchpad receives these events. No keyboard grabs.
gboolean physical(GtkWidget *widget, GdkEventKey *event, App *a) {
    (void)widget;
    guint key = event->keyval;
    if (event->state & (GDK_CONTROL_MASK | GDK_MOD1_MASK | GDK_SUPER_MASK | GDK_SHIFT_MASK))
        return FALSE;
    if (a->kb.raw[0]) {
        if (key == GDK_KEY_Page_Up || key == GDK_KEY_Page_Down) {
            page(a, key == GDK_KEY_Page_Up ? -1 : 1);
            return TRUE;
        }
        if (a->kb.mode == DM_PINYIN && key >= '1' && key < '1' + (guint)a->page_size) {
            pick(a, a->offset + key - '1');
            return TRUE;
        }
        switch (key) {
        case GDK_KEY_space: tap(a, "空格"); return TRUE;
        case GDK_KEY_Return: case GDK_KEY_KP_Enter: tap(a, "回车"); return TRUE;
        case GDK_KEY_Escape: tap(a, "重输"); return TRUE;
        case GDK_KEY_BackSpace: tap(a, "⌫"); return TRUE;
        }
    }
    if ((a->kb.mode == DM_PINYIN && key >= 'a' && key <= 'z') ||
        (a->kb.mode == DM_T9 && key >= '2' && key <= '9')) {
        tap(a, (char[]){ (char)key, 0 });
        return TRUE;
    }
    return FALSE;
}

static void activate(GtkApplication *app, App *a) {
    if (!a->panel.window) {
        a->application = app;
        dm_reset(&a->kb, DM_PINYIN);
        a->page_size = 5;
        settings_load(a);
        a->draft = g_object_ref_sink(gtk_entry_new());
        g_signal_connect(a->draft, "key-press-event", G_CALLBACK(physical), a);
        panel_init(a);
        editor_init(a);
    }
    panel_show(a);
}

int main(int argc, char **argv) {
    App a = {0};
    g_autofree char *binary = g_file_read_link("/proc/self/exe", NULL);
    if (!binary) return 1;
    g_autofree char *dir = g_path_get_dirname(binary);
    g_autofree char *path = g_build_filename(dir, "dict.bin", NULL);
    a.dict = g_mapped_file_new(path, FALSE, NULL);
    if (!a.dict) {
        g_printerr("点墨词库加载失败 %s\n", path);
        return 1;
    }
    a.kb.dict = (const uint8_t *)g_mapped_file_get_contents(a.dict);
    a.kb.size = g_mapped_file_get_length(a.dict);
    g_autoptr(GtkApplication) app = gtk_application_new("io.yzfly.Dianmo.Keyboard", 0);
    g_signal_connect(app, "activate", G_CALLBACK(activate), &a);
    int result = g_application_run(G_APPLICATION(app), argc, argv);
    voice_cancel(&a);
    editor_destroy(&a);
    g_clear_object(&a.draft);
    g_mapped_file_unref(a.dict);
    return result;
}
