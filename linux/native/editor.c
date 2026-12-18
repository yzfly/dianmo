#include "app.h"
#include <unistd.h>

#define FOCUS_EVENT "object:state-changed:focused"

static gboolean state_ok(AtspiAccessible *node, gboolean *single, gboolean *early) {
    AtspiStateSet *states = atspi_accessible_get_state_set(node);
    if (!states) return FALSE;
    gboolean ok = atspi_state_set_contains(states, ATSPI_STATE_FOCUSED)
               && atspi_state_set_contains(states, ATSPI_STATE_EDITABLE)
               && atspi_state_set_contains(states, ATSPI_STATE_ENABLED)
               && atspi_state_set_contains(states, ATSPI_STATE_SHOWING)
               && !atspi_state_set_contains(states, ATSPI_STATE_READ_ONLY)
               && !atspi_state_set_contains(states, ATSPI_STATE_DEFUNCT);
    if (early) *early = !atspi_state_set_contains(states, ATSPI_STATE_FOCUSED)
                     && atspi_state_set_contains(states, ATSPI_STATE_EDITABLE)
                     && !atspi_state_set_contains(states, ATSPI_STATE_DEFUNCT);
    if (single) *single = atspi_state_set_contains(states, ATSPI_STATE_SINGLE_LINE);
    g_object_unref(states);
    return ok;
}

static void clear_target(Editor *e) {
    g_clear_object(&e->node);
    g_clear_object(&e->edit);
    g_clear_object(&e->text);
    e->generation++;
}

static gboolean retry_focus(gpointer data);

static void cancel_retry(Editor *e) {
    if (e->retry) g_source_remove(e->retry);
    e->retry = 0;
    g_clear_object(&e->pending);
}

static void resolve_focus(App *a, AtspiAccessible *node, gboolean allow_retry) {
    Editor *e = &a->editor;
    guint64 serial = e->generation;
    gboolean early = FALSE;
    AtspiEditableText *edit = NULL;
    AtspiText *text = NULL;
    gboolean sensitive = FALSE;
    if (node) {
        guint pid = atspi_accessible_get_process_id(node, NULL);
        if (pid && pid != (guint)getpid()) {
            // The focus notification can precede the cached state change.
            atspi_accessible_clear_cache_single(node);
            AtspiRole role = atspi_accessible_get_role(node, NULL);
            sensitive = role == ATSPI_ROLE_PASSWORD_TEXT;
            if (!sensitive && role != ATSPI_ROLE_INVALID && state_ok(node, NULL, &early)) {
                edit = atspi_accessible_get_editable_text_iface(node);
                text = atspi_accessible_get_text_iface(node);
            }
        }
    }
    if (serial != e->generation) goto cleanup;
    // Some toolkits send focused=true before GetState reflects it. Retry
    // this one editable only, never a password field or an arbitrary window.
    if (early && allow_retry) {
        e->pending = g_object_ref(node);
        e->retry = g_timeout_add(32, retry_focus, a);
    }
    if (!text || !edit) node = NULL;
    if (node != e->node || sensitive != e->sensitive) {
        clear_target(e);
        e->sensitive = sensitive;
        if (node) {
            e->node = g_object_ref(node);
            e->edit = g_steal_pointer(&edit);
            e->text = g_steal_pointer(&text);
        }
        focus_changed(a);
    }
cleanup:
    g_clear_object(&text);
    g_clear_object(&edit);
}

static gboolean retry_focus(gpointer data) {
    App *a = data;
    Editor *e = &a->editor;
    e->retry = 0;
    AtspiAccessible *node = g_steal_pointer(&e->pending);
    resolve_focus(a, node, FALSE);
    g_object_unref(node);
    return G_SOURCE_REMOVE;
}

static void focus(AtspiEvent *event, void *data) {
    App *a = data;
    Editor *e = &a->editor;
    if (event->detail1 || event->source == e->pending) cancel_retry(e);
    if (event->detail1 || event->source == e->node) {
        e->generation++;
        resolve_focus(a, event->detail1 ? event->source : NULL, TRUE);
    }
    g_boxed_free(ATSPI_TYPE_EVENT, event);
}

void editor_init(App *a) {
    if (atspi_init() > 1) return;
    atspi_set_timeout(300, 1000);
    AtspiEventListener *listener = atspi_event_listener_new(focus, a, NULL);
    if (atspi_event_listener_register(listener, FOCUS_EVENT, NULL))
        a->editor.listener = listener;
    else
        g_object_unref(listener);
}

void editor_destroy(App *a) {
    Editor *e = &a->editor;
    cancel_retry(e);
    if (e->listener) {
        atspi_event_listener_deregister(e->listener, FOCUS_EVENT, NULL);
        g_clear_object(&e->listener);
    }
    clear_target(e);
}

static gboolean activate_entry(AtspiAccessible *node) {
    AtspiAction *action = atspi_accessible_get_action_iface(node);
    if (!action) return FALSE;
    gboolean ok = FALSE;
    int n = atspi_action_get_n_actions(action, NULL);
    for (int i = 0; i < n; ++i) {
        g_autofree char *name = atspi_action_get_action_name(action, i, NULL);
        if (g_strcmp0(name, "activate") == 0) {
            ok = atspi_action_do_action(action, i, NULL);
            break;
        }
    }
    g_object_unref(action);
    return ok;
}

// Cache interfaces only for this focus lifetime. Text is never retrieved.
// Keep a reference while the bus dispatches, and reject stale generations.
gboolean editor_write(App *a, int action, const char *value) {
    Editor *e = &a->editor;
    if (!e->node || e->sensitive || a->settings) return FALSE;
    guint64 generation = e->generation;
    g_autoptr(GObject) ref = g_object_ref(G_OBJECT(e->node));
    AtspiAccessible *node = ATSPI_ACCESSIBLE(ref);
    AtspiText *text = e->text;
    AtspiEditableText *edit = e->edit;
    gboolean single = FALSE;
    atspi_accessible_clear_cache_single(node);
    AtspiRole role = atspi_accessible_get_role(node, NULL);
    if (role == ATSPI_ROLE_INVALID || role == ATSPI_ROLE_PASSWORD_TEXT ||
        !state_ok(node, &single, NULL) || generation != e->generation) return FALSE;
    if (action == DM_ENTER) {
        if (single) return activate_entry(node);
        value = "\n";
    }
    g_autoptr(GError) error = NULL;
    int n = atspi_text_get_n_selections(text, &error);
    if (error || n < 0) return FALSE;
    int begin, end;
    if (n) {
        AtspiRange *range = atspi_text_get_selection(text, 0, &error);
        if (!range) return FALSE;
        begin = MIN(range->start_offset, range->end_offset);
        end = MAX(range->start_offset, range->end_offset);
        g_boxed_free(ATSPI_TYPE_RANGE, range);
    } else {
        begin = end = atspi_text_get_caret_offset(text, &error);
    }
    if (error || begin < 0 || generation != e->generation) return FALSE;
    if (action == DM_DELETE) {
        if (begin == end && begin) begin--;
        return begin == end || atspi_editable_text_delete_text(edit, begin, end, NULL);
    }
    if (action == DM_LEFT || action == DM_RIGHT) {
        int pos = action == DM_LEFT ? MAX(0, begin - (begin == end)) : end + (begin == end);
        if (action == DM_RIGHT) {
            int length = atspi_text_get_character_count(text, NULL);
            pos = MIN(pos, length);
        }
        return pos >= 0 && generation == e->generation && atspi_text_set_caret_offset(text, pos, NULL);
    }
    if (!value || !*value) return FALSE;
    int count = begin == end ? 0 : atspi_text_get_character_count(text, &error);
    if (error || generation != e->generation) return FALSE;
    // Insert first. Never destroy the selection if the app rejects insertion.
    if (!atspi_editable_text_insert_text(edit, end, value, strlen(value), NULL)) return FALSE;
    int chars = g_utf8_strlen(value, -1);
    if (begin != end && generation == e->generation &&
        atspi_text_get_character_count(text, NULL) == count + chars &&
        generation == e->generation)
        atspi_editable_text_delete_text(edit, begin, end, NULL);
    if (generation == e->generation) atspi_text_set_caret_offset(text, begin + chars, NULL);
    return TRUE;
}
