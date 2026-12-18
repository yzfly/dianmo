#include "app.h"

static char *config_path(void) {
    return g_build_filename(g_get_user_config_dir(), "dianmo", "keyboard.json", NULL);
}

static char *startup_path(void) {
    return g_build_filename(g_get_user_config_dir(), "autostart", "dianmo.desktop", NULL);
}

static gboolean save(const char *path, const char *contents) {
    g_autofree char *parent = g_path_get_dirname(path);
    return g_mkdir_with_parents(parent, 0700) == 0 && g_file_set_contents(path, contents, -1, NULL);
}

static const char *truth(gboolean value) { return value ? "true" : "false"; }

void settings_load(App *a) {
    a->automatic = TRUE;
    g_autofree char *path = config_path();
    g_autofree char *contents = NULL;
    if (!g_file_get_contents(path, &contents, NULL, NULL)) return;
    // The previous app wrote a flat JSON map of booleans, also valid a{sb}.
    g_autoptr(GVariant) prefs = g_variant_parse(G_VARIANT_TYPE("a{sb}"), contents, NULL, NULL, NULL);
    if (!prefs) return;
    g_variant_lookup(prefs, "auto", "b", &a->automatic);
    g_variant_lookup(prefs, "floating", "b", &a->floating);
    g_variant_lookup(prefs, "dictation", "b", &a->enabled);
    if (a->enabled && !voice_installed()) a->enabled = FALSE;
}

static void option(GtkToggleButton *b, App *a) {
    gboolean *field = g_object_get_data(G_OBJECT(b), "field");
    *field = gtk_toggle_button_get_active(b);
    reset(a);
    g_autofree char *path = config_path();
    g_autofree char *contents = g_strdup_printf(
        "{\"auto\": %s, \"floating\": %s, \"dictation\": %s}",
        truth(a->automatic), truth(a->floating), truth(a->enabled));
    panel_resize(a);
    if (!save(path, contents)) status(a, "设置未能保存");
}

static void autostart(GtkToggleButton *b, App *a) {
    g_autofree char *path = startup_path();
    if (!gtk_toggle_button_get_active(b)) {
        if (remove(path) && errno != ENOENT) status(a, "无法关闭登录自启");
        return;
    }
    const char *binary = g_getenv("APPIMAGE");
    if (!binary) binary = "/usr/bin/dianmo";
    if (strpbrk(binary, "\r\n")) { status(a, "启动路径无效"); return; }
    g_autoptr(GString) command = g_string_new("\"");
    for (const char *p = binary; *p; ++p) {
        if (strchr("\"$`\\", *p)) g_string_append_c(command, '\\');
        if (*p == '%') g_string_append_c(command, '%');
        g_string_append_c(command, *p);
    }
    g_string_append_c(command, '"');
    g_autoptr(GKeyFile) file = g_key_file_new();
    g_key_file_set_string(file, "Desktop Entry", "Name", "点墨");
    g_key_file_set_string(file, "Desktop Entry", "Type", "Application");
    g_key_file_set_string(file, "Desktop Entry", "Exec", command->str);
    g_autofree char *contents = g_key_file_to_data(file, NULL, NULL);
    if (!save(path, contents)) status(a, "无法设置登录自启");
}

void draft_copy(App *a) {
    const char *value = gtk_entry_get_text(GTK_ENTRY(a->draft));
    if (*value && !a->editor.sensitive) {
        gtk_clipboard_set_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), value, -1);
        status(a, "已复制 · 请到目标应用粘贴");
    }
}

static void toggle(App *a, GtkWidget *box, const char *title, gboolean *field, gboolean available) {
    GtkWidget *b = gtk_check_button_new_with_label(title);
    gboolean active;
    if (field) active = *field;
    else {
        g_autofree char *path = startup_path();
        active = g_file_test(path, G_FILE_TEST_IS_REGULAR);
    }
    gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(b), active);
    gtk_widget_set_sensitive(b, available);
    g_object_set_data(G_OBJECT(b), "field", field);
    g_signal_connect(b, "toggled", field ? G_CALLBACK(option) : G_CALLBACK(autostart), a);
    gtk_container_add(GTK_CONTAINER(box), b);
}

static void close_settings(App *a) {
    gtk_widget_hide(a->prefs);
    a->settings = NULL;
    reset(a);
    panel_refresh(a);
}

static gboolean close_request(GtkWidget *w, GdkEvent *event, App *a) {
    (void)w;
    (void)event;
    close_settings(a);
    return TRUE;
}

static void quit(App *a) {
    voice_cancel(a);
    g_application_quit(G_APPLICATION(a->application));
}

static void draft_changed(GtkEditable *entry, App *a) {
    (void)entry;
    if (a->settings) status(a, NULL);
}

static GtkWidget *make_settings(App *a) {
    GtkWidget *window = gtk_application_window_new(a->application);
    gtk_window_set_title(GTK_WINDOW(window), "点墨设置");
    gtk_window_set_default_size(GTK_WINDOW(window), 384, 335);
    gtk_container_set_border_width(GTK_CONTAINER(window), 15);
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 9);
    gtk_container_add(GTK_CONTAINER(window), box);
    toggle(a, box, "点击输入框时自动展开", &a->automatic, a->editor.listener && a->panel.backend != NORMAL);
    toggle(a, box, "使用小尺寸悬浮键盘", &a->floating, TRUE);
    toggle(a, box, "登录桌面后启动点墨", NULL, TRUE);
    gboolean voice = voice_installed();
    toggle(a, box, voice ? "启用离线听写 · Qwen3-ASR-0.6B" : "离线听写 · 未安装可选包",
           &a->enabled, voice);
    gtk_container_add(GTK_CONTAINER(box), gtk_separator_new(GTK_ORIENTATION_HORIZONTAL));
    GtkWidget *label = gtk_label_new("写字板 · 输入后点「复制」");
    gtk_label_set_xalign(GTK_LABEL(label), 0);
    gtk_container_add(GTK_CONTAINER(box), label);
    gtk_entry_set_placeholder_text(GTK_ENTRY(a->draft), "在这里用实体键盘输入拼音");
    gtk_container_add(GTK_CONTAINER(box), a->draft);
    g_signal_connect(a->draft, "changed", G_CALLBACK(draft_changed), a);
    GtkWidget *buttons = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    gtk_box_set_homogeneous(GTK_BOX(buttons), TRUE);
    gtk_container_add(GTK_CONTAINER(box), buttons);
    const char *titles[] = {"复制", "退出点墨", "完成"};
    GCallback actions[] = {G_CALLBACK(draft_copy), G_CALLBACK(quit), G_CALLBACK(close_settings)};
    for (int i = 0; i < 3; ++i) {
        GtkWidget *b = gtk_button_new_with_label(titles[i]);
        g_signal_connect_swapped(b, "clicked", actions[i], a);
        gtk_container_add(GTK_CONTAINER(buttons), b);
    }
    g_signal_connect(window, "delete-event", G_CALLBACK(close_request), a);
    return window;
}

void preferences(App *a) {
    reset(a);
    if (!a->prefs) a->prefs = make_settings(a);
    a->settings = a->prefs;
    gtk_widget_show_all(a->settings);
    gtk_window_present(GTK_WINDOW(a->settings));
    gtk_widget_grab_focus(a->draft);
    panel_refresh(a);
}
