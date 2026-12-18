#include "app.h"
#include <dlfcn.h>
#include <gtk-layer-shell.h>
#include <math.h>
#include <unistd.h>

// Layer shell is optional. X11 does not need to load the Wayland helper.
static struct {
    __typeof__(gtk_layer_init_for_window) *init;
    __typeof__(gtk_layer_set_layer) *layer;
    __typeof__(gtk_layer_set_anchor) *anchor;
    __typeof__(gtk_layer_set_keyboard_mode) *keyboard;
    __typeof__(gtk_layer_set_margin) *margin;
} shell;

static gboolean load_layer(void) {
    void *lib = dlopen("libgtk-layer-shell.so.0", RTLD_LOCAL | RTLD_NOW);
    if (!lib) return FALSE;
    __typeof__(gtk_layer_is_supported) *supported = dlsym(lib, "gtk_layer_is_supported");
    shell.init = dlsym(lib, "gtk_layer_init_for_window");
    shell.layer = dlsym(lib, "gtk_layer_set_layer");
    shell.anchor = dlsym(lib, "gtk_layer_set_anchor");
    shell.keyboard = dlsym(lib, "gtk_layer_set_keyboard_mode");
    shell.margin = dlsym(lib, "gtk_layer_set_margin");
    return supported && shell.init && shell.layer && shell.anchor && shell.keyboard &&
           shell.margin && supported();
}

static const char css[] =
"#dianmo {background:#e9eff4;color:#254253;}"
"#dianmo button {background:#fff;color:#183244;border:none;border-radius:8px;"
" box-shadow:0 2px #cad5df;font:19px 'Noto Sans CJK SC',sans-serif;text-shadow:none;"
" min-width:0;min-height:0;padding:0;transition:none;}"
"#dianmo button.tool {background:#dae4ed;font-size:15px;}"
"#dianmo button.tab {background:transparent;box-shadow:none;font-size:17px;}"
"#dianmo button.code {color:#126962;background:#d1eae6;font-size:16px;}"
"#dianmo button.primary {background:#146b68;color:white;}"
"#dianmo button:active {background:#9acbc8;color:#123b44;}"
"#dianmo button:disabled {color:#94a7b5;}";

static GtkWidget *row(int spacing) {
    return gtk_box_new(GTK_ORIENTATION_HORIZONTAL, spacing);
}

static void add(GtkWidget *parent, GtkWidget *widget, gboolean expand) {
    gtk_box_pack_start(GTK_BOX(parent), widget, expand, TRUE, 0);
}

static GtkWidget *button(GtkWidget *box, const char *title, const char *style, int width,
                         GCallback callback, App *a) {
    GtkWidget *b = gtk_button_new_with_label(title);
    gtk_widget_set_can_focus(b, FALSE);
    gtk_label_set_ellipsize(GTK_LABEL(gtk_bin_get_child(GTK_BIN(b))), PANGO_ELLIPSIZE_END);
    if (style) gtk_style_context_add_class(gtk_widget_get_style_context(b), style);
    if (width) gtk_widget_set_size_request(b, width, -1);
    if (box) add(box, b, !width);
    if (callback) g_signal_connect_swapped(b, "clicked", callback, a);
    return b;
}

static const char *title(GtkWidget *b) {
    return gtk_label_get_text(GTK_LABEL(gtk_bin_get_child(GTK_BIN(b))));
}

static void set_title(GtkWidget *b, const char *label) {
    // gtk_button_set_label recreates the child and loses its ellipsis policy.
    GtkLabel *child = GTK_LABEL(gtk_bin_get_child(GTK_BIN(b)));
    if (strcmp(gtk_label_get_text(child), label)) gtk_label_set_text(child, label);
}

static void key_click(GtkWidget *b, App *a) { tap(a, title(b)); }
static void clear(App *a) {
    gtk_entry_set_text(GTK_ENTRY(a->draft), "");
    reset(a);
    panel_refresh(a);
}

static void candidate(GtkWidget *b, App *a) {
    for (int i = 0; i < a->page_size; i++) {
        if (a->panel.choices[i] == b) {
            pick(a, a->offset + i);
            return;
        }
    }
}

static void clear_code(App *a) { tap(a, "重输"); }
static void original(App *a) { tap(a, "回车"); }
static void previous(App *a) { page(a, -1); }
static void next(App *a) { page(a, 1); }

void panel_cancel_hold(App *a) {
    Panel *p = &a->panel;
    if (p->repeat) {
        g_source_remove(p->repeat);
        p->repeat = 0;
    }
    if (p->held) gtk_widget_unset_state_flags(p->held, GTK_STATE_FLAG_ACTIVE);
    p->held = NULL;
}

static gboolean repeat(gpointer data) {
    App *a = data;
    Panel *p = &a->panel;
    p->repeat = 0;
    p->moved = TRUE;
    tap(a, "⌫");
    if (p->held) p->repeat = g_timeout_add(75, repeat, a);
    return G_SOURCE_REMOVE;
}

static gboolean gesture(GtkWidget *b, GdkEvent *ev, App *a) {
    Panel *p = &a->panel;
    gboolean erase = !strcmp(title(b), "⌫");
    if (!erase && strcmp(title(b), "空格")) return FALSE;
    double x, y, root_x, root_y;
    if (ev->type == GDK_GRAB_BROKEN || ev->type == GDK_TOUCH_CANCEL) {
        if (p->held == b) panel_cancel_hold(a);
        return FALSE;
    }
    if (!gdk_event_get_coords(ev, &x, &y) || !gdk_event_get_root_coords(ev, &root_x, &root_y))
        return FALSE;
    switch (ev->type) {
    case GDK_BUTTON_PRESS:
        if (ev->button.button != 1) return FALSE;
        G_GNUC_FALLTHROUGH;
    case GDK_TOUCH_BEGIN:
        panel_cancel_hold(a);
        p->held = b;
        p->start_x = root_x;
        p->moved = FALSE;
        gtk_widget_set_state_flags(b, GTK_STATE_FLAG_ACTIVE, FALSE);
        if (erase) p->repeat = g_timeout_add(420, repeat, a);
        return TRUE;
    case GDK_TOUCH_UPDATE:
    case GDK_MOTION_NOTIFY:
        if (b != p->held) return FALSE;
        if (!erase && !a->kb.raw[0] && fabs(root_x - p->start_x) >= 20) {
            p->moved = TRUE;
            tap(a, root_x > p->start_x ? "→" : "←");
            p->start_x = root_x;
        }
        return TRUE;
    case GDK_BUTTON_RELEASE:
    case GDK_TOUCH_END:
        if (p->held != b) return FALSE;
        panel_cancel_hold(a);
        if (!p->moved && x >= 0 && y >= 0 && x < gtk_widget_get_allocated_width(b) &&
            y < gtk_widget_get_allocated_height(b)) tap(a, title(b));
        return TRUE;
    default: return FALSE;
    }
}

static void layout(App *a) {
    Panel *p = &a->panel;
    if (p->layout == a->kb.mode) return;
    panel_cancel_hold(a);
    p->layout = a->kb.mode;
    for (int i = 0; i < 4; ++i) {
        g_auto(GStrv) labels = g_strsplit(dm_row(&a->kb, i), " ", 10);
        int count = g_strv_length(labels);
        for (int j = 0; j < 10; ++j) {
            GtkWidget *b = p->keys[i][j];
            if (j >= count) {
                if (b) gtk_widget_hide(b);
                continue;
            }
            const char *label = labels[j];
            if (!b) {
                b = p->keys[i][j] = button(p->rows[i], label, NULL, 0, NULL, a);
                gtk_widget_add_events(b, GDK_POINTER_MOTION_MASK | GDK_TOUCH_MASK);
                g_signal_connect(b, "event", G_CALLBACK(gesture), a);
                g_signal_connect(b, "clicked", G_CALLBACK(key_click), a);
            } else set_title(b, label);
            GtkStyleContext *style = gtk_widget_get_style_context(b);
            gtk_style_context_remove_class(style, "tool");
            gtk_style_context_remove_class(style, "primary");
            if (!strcmp(label, "回车")) gtk_style_context_add_class(style, "primary");
            else if (strlen(label) > 1 && strstr("⌫ 123 英 中 九键 全拼 重输 返回 符号 ⇧ ⇩", label))
                gtk_style_context_add_class(style, "tool");
            gtk_widget_show_all(b);
        }
    }
}

static GdkRectangle workarea(void) {
    GdkDisplay *d = gdk_display_get_default();
    GdkMonitor *m = gdk_display_get_primary_monitor(d);
    if (!m) m = gdk_display_get_monitor(d, 0);
    GdkRectangle rect = {0, 0, 1024, 768};
    if (m) gdk_monitor_get_workarea(m, &rect);
    return rect;
}

static void position(App *a) {
    Panel *p = &a->panel;
    if (p->backend == LAYER) {
        shell.anchor(GTK_WINDOW(p->window), GTK_LAYER_SHELL_EDGE_TOP, p->at_top);
        shell.anchor(GTK_WINDOW(p->window), GTK_LAYER_SHELL_EDGE_BOTTOM, !p->at_top);
    } else if (p->backend == X11) {
        GdkRectangle r = workarea();
        int x = r.x + (r.width - p->width) / 2;
        int y = p->at_top ? r.y : r.y + r.height - p->height;
        if (a->floating) y += p->at_top ? 22 : -22;
        gtk_window_move(GTK_WINDOW(p->window), x, y);
    }
}

static void swap_edge(App *a) {
    a->panel.at_top = !a->panel.at_top;
    set_title(a->panel.edge, a->panel.at_top ? "移到底部" : "移到顶部");
    position(a);
}

static gboolean drag(GtkWidget *widget, GdkEvent *ev, App *a) {
    (void)widget;
    Panel *p = &a->panel;
    if (!a->floating || p->backend != X11) return FALSE;
    if (ev->type == GDK_BUTTON_PRESS && ev->button.button == 1) {
        gtk_window_get_position(GTK_WINDOW(p->window), &p->drag_x, &p->drag_y);
        p->drag_x -= (int)ev->button.x_root;
        p->drag_y -= (int)ev->button.y_root;
        p->dragging = TRUE;
        return TRUE;
    }
    if (ev->type == GDK_BUTTON_RELEASE || ev->type == GDK_GRAB_BROKEN) p->dragging = FALSE;
    if (p->dragging && ev->type == GDK_MOTION_NOTIFY && (ev->motion.state & GDK_BUTTON1_MASK)) {
        GdkRectangle r = workarea();
        gtk_window_move(GTK_WINDOW(p->window),
                        CLAMP(p->drag_x + (int)ev->motion.x_root, r.x, r.x + r.width - p->width),
                        CLAMP(p->drag_y + (int)ev->motion.y_root, r.y, r.y + r.height - p->height));
        return TRUE;
    }
    return FALSE;
}

void panel_resize(App *a) {
    Panel *p = &a->panel;
    GdkRectangle r = workarea();
    int w = MIN(r.width, 1024);
    int h = CLAMP((int)(r.height * .41), 204, 358);
    p->width = a->floating ? MIN(760, MAX(MIN(w, 400), (int)(w * .77))) : w;
    p->height = 44 + (a->floating ? MIN(h, 300) : h);
    a->page_size = p->width < 600 || a->floating ? 3 : 5;
    a->offset = 0;
    gtk_widget_set_size_request(p->window, p->width, p->height);
    gtk_window_resize(GTK_WINDOW(p->window), p->width, p->height);
    gtk_widget_set_size_request(p->code, MIN(130, p->width / 5), -1);
    gtk_widget_set_size_request(p->prev, MIN(50, p->width / 10), -1);
    gtk_widget_set_size_request(p->next, MIN(50, p->width / 10), -1);
    position(a);
    panel_refresh(a);
}

void status(App *a, const char *message) {
    Panel *p = &a->panel;
    const char *scratch = gtk_entry_get_text(GTK_ENTRY(a->draft));
    if (a->editor.sensitive) message = "隐私输入框 · 已暂停";
    if (!message) {
        if (a->settings) message = *scratch ? scratch : "写字板";
        else if (a->editor.node)
            message = a->floating && p->backend == X11 ? "点墨  ·  直接输入  ·  拖动这里移动" : "点墨  ·  直接输入";
        else if (*scratch) message = scratch;
        else if (!a->editor.listener || p->backend == NORMAL) message = "写字板模式 · 输入后点「复制」";
        else message = "点一下要输入的位置，或在这里暂存";
    }
    if (strcmp(gtk_label_get_text(GTK_LABEL(p->status)), message))
        gtk_label_set_text(GTK_LABEL(p->status), message);
    gtk_widget_set_visible(p->copy, *scratch && !a->editor.sensitive);
    gtk_widget_set_visible(p->clear, *scratch != 0);
}

void panel_refresh(App *a) {
    Panel *p = &a->panel;
    if (p->collapsed) return;
    layout(a);
    Keyboard *k = &a->kb;
    if (k->raw[0]) {
        set_title(p->code, k->raw);
        for (int i = 0; i < 5; ++i) {
            int index = i + a->offset;
            gboolean show = i < a->page_size && index < k->count;
            if (show) set_title(p->choices[i], k->choices[index]);
            gtk_widget_set_visible(p->choices[i], show);
        }
        gtk_widget_set_sensitive(p->prev, a->offset > 0);
        gtk_widget_set_sensitive(p->next, a->offset + a->page_size < k->count);
        gtk_stack_set_visible_child(GTK_STACK(p->stack), p->candidates);
    } else {
        gtk_widget_set_visible(p->mic, a->enabled && a->editor.node && !a->settings);
        set_title(p->mic, voice_label(a));
        gtk_stack_set_visible_child(GTK_STACK(p->stack), p->tools);
    }
    status(a, NULL);
}

void panel_hide(App *a) {
    reset(a);
    Panel *p = &a->panel;
    if (p->backend == NORMAL) {
        panel_refresh(a);
        gtk_window_iconify(GTK_WINDOW(p->window));
        return;
    }
    p->collapsed = TRUE;
    gtk_widget_hide(p->window);
    if (p->backend == X11) {
        GdkRectangle r = workarea();
        gtk_window_move(GTK_WINDOW(p->bubble), r.x + r.width - 98, r.y + r.height - 76);
    }
    gtk_widget_show_all(p->bubble);
}

void panel_show(App *a) {
    Panel *p = &a->panel;
    gtk_widget_hide(p->bubble);
    p->collapsed = FALSE;
    panel_refresh(a);
    gtk_widget_show(p->window);
    if (p->backend == NORMAL) gtk_window_present(GTK_WINDOW(p->window));
}

static gboolean close_window(GtkWidget *widget, GdkEvent *event, App *a) {
    (void)event;
    if (widget == a->panel.bubble || a->panel.backend == NORMAL)
        g_application_quit(G_APPLICATION(a->application));
    else panel_hide(a);
    return TRUE;
}

static GtkWidget *window(App *a, gboolean bubble) {
    GtkWindow *win = GTK_WINDOW(gtk_application_window_new(a->application));
    gtk_window_set_title(win, bubble ? "点墨" : "点墨触屏键盘");
    gboolean overlay = a->panel.backend != NORMAL;
    gtk_window_set_decorated(win, !overlay);
    gtk_window_set_accept_focus(win, !overlay);
    gtk_window_set_focus_on_map(win, FALSE);
    gtk_window_set_skip_taskbar_hint(win, overlay);
    gtk_window_set_skip_pager_hint(win, overlay);
    if (a->panel.backend == X11) {
        gtk_window_set_type_hint(win, GDK_WINDOW_TYPE_HINT_DOCK);
        gtk_window_set_keep_above(win, TRUE);
    } else if (a->panel.backend == LAYER) {
        shell.init(win);
        shell.layer(win, GTK_LAYER_SHELL_LAYER_TOP);
        shell.anchor(win, GTK_LAYER_SHELL_EDGE_BOTTOM, TRUE);
        shell.keyboard(win, GTK_LAYER_SHELL_KEYBOARD_MODE_NONE);
        if (bubble) {
            shell.anchor(win, GTK_LAYER_SHELL_EDGE_RIGHT, TRUE);
            shell.margin(win, GTK_LAYER_SHELL_EDGE_RIGHT, 16);
            shell.margin(win, GTK_LAYER_SHELL_EDGE_BOTTOM, 16);
        }
    }
    g_signal_connect(win, "delete-event", G_CALLBACK(close_window), a);
    return GTK_WIDGET(win);
}

void panel_init(App *a) {
    Panel *p = &a->panel;
    p->layout = -1;
    GdkDisplay *display = gdk_display_get_default();
    if (strstr(G_OBJECT_TYPE_NAME(display), "X11")) p->backend = X11;
    else if (load_layer()) p->backend = LAYER;
    else if (g_getenv("DISPLAY") && !g_getenv("DIANMO_RETRY")) {
        // Re-exec with XWayland if GTK cannot create a non-activating layer.
        g_setenv("DIANMO_RETRY", "1", TRUE);
        g_setenv("GDK_BACKEND", "x11", TRUE);
        execl("/proc/self/exe", "dianmo", (char *)NULL);
    }
    g_object_set(gtk_settings_get_default(), "gtk-enable-animations", FALSE, NULL);
    GtkCssProvider *provider = gtk_css_provider_new();
    gtk_css_provider_load_from_data(provider, css, -1, NULL);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(),
        GTK_STYLE_PROVIDER(provider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(provider);
    p->bubble = window(a, TRUE);
    GtkWidget *open = button(NULL, "点墨", NULL, 78, G_CALLBACK(panel_show), a);
    gtk_widget_set_size_request(open, 78, 54);
    gtk_container_add(GTK_CONTAINER(p->bubble), open);
    p->window = window(a, FALSE);
    g_signal_connect(p->window, "key-press-event", G_CALLBACK(physical), a);
    gtk_widget_set_name(p->window, "dianmo");
    GtkWidget *outer = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_container_add(GTK_CONTAINER(p->window), outer);
    GtkWidget *bar = row(6);
    gtk_container_set_border_width(GTK_CONTAINER(bar), 5);
    gtk_widget_set_size_request(bar, -1, 44);
    add(outer, bar, FALSE);
    p->status = gtk_label_new(NULL);
    gtk_label_set_xalign(GTK_LABEL(p->status), 0);
    gtk_label_set_ellipsize(GTK_LABEL(p->status), PANGO_ELLIPSIZE_START);
    gtk_widget_set_margin_start(p->status, 7);
    p->drag = gtk_event_box_new();
    gtk_event_box_set_visible_window(GTK_EVENT_BOX(p->drag), FALSE);
    gtk_widget_add_events(p->drag, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_BUTTON1_MOTION_MASK);
    g_signal_connect(p->drag, "event", G_CALLBACK(drag), a);
    gtk_container_add(GTK_CONTAINER(p->drag), p->status);
    add(bar, p->drag, TRUE);
    p->copy = button(bar, "复制", "tool", 60, G_CALLBACK(draft_copy), a);
    p->clear = button(bar, "清空", "tool", 60, G_CALLBACK(clear), a);
    button(bar, "设置", "tool", 60, G_CALLBACK(preferences), a);

    GtkWidget *grid = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_box_set_homogeneous(GTK_BOX(grid), TRUE);
    gtk_container_set_border_width(GTK_CONTAINER(grid), 7);
    add(outer, grid, TRUE);
    p->stack = gtk_stack_new();
    add(grid, p->stack, TRUE);
    p->tools = row(4);
    p->candidates = row(4);
    gtk_container_add(GTK_CONTAINER(p->stack), p->tools);
    gtk_container_add(GTK_CONTAINER(p->stack), p->candidates);
    if (p->backend != NORMAL)
        p->edge = button(p->tools, "移到顶部", "code", 0, G_CALLBACK(swap_edge), a);
    const char *tools[] = {"符号", "←", "→"};
    for (int i = 0; i < 3; ++i) {
        GtkWidget *b = button(p->tools, tools[i], "tab", 0, NULL, a);
        g_signal_connect(b, "clicked", G_CALLBACK(key_click), a);
    }
    p->mic = button(p->tools, "听写", "primary", 0, G_CALLBACK(voice_press), a);
    button(p->tools, "收起", "tool", 0, G_CALLBACK(panel_hide), a);
    p->code = button(p->candidates, "", "code", 130, G_CALLBACK(original), a);
    for (int i = 0; i < 5; ++i) {
        p->choices[i] = button(p->candidates, "", i ? "tab" : "primary", 0, NULL, a);
        g_signal_connect(p->choices[i], "clicked", G_CALLBACK(candidate), a);
    }
    p->prev = button(p->candidates, "‹", "tool", 50, G_CALLBACK(previous), a);
    p->next = button(p->candidates, "›", "tool", 50, G_CALLBACK(next), a);
    button(p->candidates, "清空", "tool", 56, G_CALLBACK(clear_code), a);
    for (int i = 0; i < 4; ++i) {
        p->rows[i] = row(5);
        gtk_box_set_homogeneous(GTK_BOX(p->rows[i]), TRUE);
        add(grid, p->rows[i], TRUE);
    }
    gtk_widget_show_all(outer);
    g_signal_connect_swapped(gdk_screen_get_default(), "size-changed", G_CALLBACK(panel_resize), a);
    panel_resize(a);
}
