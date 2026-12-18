#pragma once

#include <gtk/gtk.h>
#include <atspi/atspi.h>
#include "keyboard.h"

typedef struct App App;

typedef struct {
    AtspiEventListener *listener;
    AtspiAccessible *node, *pending;
    guint retry;
    AtspiEditableText *edit;
    AtspiText *text;
    gboolean sensitive;
    guint64 generation;
} Editor;

typedef struct {
    GSubprocess *child;
    guint timer;
    guint64 target;
    enum { READY, RECORDING, STOPPING, DECODING, RETRY } phase;
} Voice;

typedef struct {
    GtkWidget *window, *bubble, *rows[4], *keys[4][10];
    GtkWidget *stack, *tools, *candidates, *choices[5], *code;
    GtkWidget *prev, *next, *mic, *edge, *status, *copy, *clear, *drag;
    GtkWidget *held;
    int layout, width, height, drag_x, drag_y;
    guint repeat;
    double start_x;
    gboolean moved, dragging, at_top, collapsed;
    enum { NORMAL, X11, LAYER } backend;
} Panel;

struct App {
    GtkApplication *application;
    Keyboard kb;
    GMappedFile *dict;
    Panel panel;
    Editor editor;
    Voice voice;
    GtkWidget *settings, *prefs, *draft;
    gboolean automatic, floating, enabled;
    int offset, page_size;
};

void editor_init(App *);
void editor_destroy(App *);
gboolean editor_write(App *, int, const char *);
void focus_changed(App *);

gboolean voice_installed(void);
void voice_press(App *);
void voice_cancel(App *);
const char *voice_label(const App *);

void panel_init(App *);
void panel_show(App *);
void panel_hide(App *);
void panel_resize(App *);
void panel_refresh(App *);
void panel_cancel_hold(App *);
void status(App *, const char *);
void preferences(App *);
void settings_load(App *);
void draft_copy(App *);
void apply(App *, int);
void reset(App *);
void tap(App *, const char *);
void pick(App *, int);
void page(App *, int);
gboolean physical(GtkWidget *, GdkEventKey *, App *);
