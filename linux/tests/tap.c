// Fixed clicks in the 1024x768 headless Sway fixture. The pointer stays
// attached for the whole sequence, even when no other device is present.
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "pointer.h"

static struct zwlr_virtual_pointer_manager_v1 *manager;

static void global(void *data, struct wl_registry *registry, uint32_t name,
                   const char *interface, uint32_t version) {
    (void)data;
    (void)version;
    if (!strcmp(interface, zwlr_virtual_pointer_manager_v1_interface.name))
        manager = wl_registry_bind(registry, name,
                  &zwlr_virtual_pointer_manager_v1_interface, 1);
}

static void removed(void *data, struct wl_registry *registry, uint32_t name) {
    (void)data;
    (void)registry;
    (void)name;
}

int main(void) {
    if (!getenv("WLR_BACKENDS") || strcmp(getenv("WLR_BACKENDS"), "headless")
        || !getenv("DIANMO_FIXTURE")) return 2;
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 1;
    struct wl_registry *registry = wl_display_get_registry(display);
    const struct wl_registry_listener listener = {global, removed};
    wl_registry_add_listener(registry, &listener, NULL);
    if (wl_display_roundtrip(display) < 0 || !manager) return 1;
    struct zwlr_virtual_pointer_v1 *pointer =
        zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, NULL);
    wl_display_roundtrip(display);
    usleep(200000);
    const int points[][2] = {
        {129, 51}, {731, 673}, {762, 552}, {624, 606},
        {60, 610}, {860, 552}, {210, 490}
    };
    for (size_t i = 0; i < sizeof(points) / sizeof(*points); ++i) {
        uint32_t time = 200 * i;
        zwlr_virtual_pointer_v1_motion_absolute(pointer, time, points[i][0],
                                               points[i][1], 1024, 768);
        zwlr_virtual_pointer_v1_frame(pointer);
        wl_display_roundtrip(display);
        usleep(80000);
        for (int down = 1; down >= 0; --down) {
            zwlr_virtual_pointer_v1_button(pointer, time + 140 - 60 * down, 272, down);
            zwlr_virtual_pointer_v1_frame(pointer);
            if (wl_display_roundtrip(display) < 0) return 1;
            usleep(60000);
        }
    }
    wl_display_disconnect(display);
    return 0;
}
