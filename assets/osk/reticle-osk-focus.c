/*
 * Reticle Shell — Passive Wayland zwp_input_method_v2 focus watcher.
 * Emits line-buffered JSON focus events to stdout without grabbing the keyboard.
 */
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <wayland-client.h>

#include "input-method-unstable-v2-client-protocol.h"

static volatile sig_atomic_t g_running = 1;

static void handle_sig(int sig) {
    (void)sig;
    g_running = 0;
}

struct app_state {
    struct wl_display *display;
    struct wl_registry *registry;
    struct wl_seat *seat;
    struct zwp_input_method_manager_v2 *im_mgr;
    struct zwp_input_method_v2 *im;
    bool pending_active;
    bool current_active;
    bool have_done;
    bool saw_activate;
    bool unavailable;
};

static void im_activate(void *data, struct zwp_input_method_v2 *im) {
    (void)im;
    struct app_state *st = data;
    st->pending_active = true;
    st->saw_activate = true;
}

static void im_deactivate(void *data, struct zwp_input_method_v2 *im) {
    (void)im;
    struct app_state *st = data;
    st->pending_active = false;
}

static void im_surrounding_text(void *data, struct zwp_input_method_v2 *im,
                                const char *text, uint32_t cursor, uint32_t anchor) {
    (void)data; (void)im; (void)text; (void)cursor; (void)anchor;
}

static void im_text_change_cause(void *data, struct zwp_input_method_v2 *im, uint32_t cause) {
    (void)data; (void)im; (void)cause;
}

static void im_content_type(void *data, struct zwp_input_method_v2 *im,
                            uint32_t hint, uint32_t purpose) {
    (void)data; (void)im; (void)hint; (void)purpose;
}

static void im_done(void *data, struct zwp_input_method_v2 *im) {
    (void)im;
    struct app_state *st = data;
    if (!st->have_done || st->pending_active != st->current_active || (st->saw_activate && st->pending_active)) {
        st->have_done = true;
        st->current_active = st->pending_active;
        printf("{\"event\":\"focus\",\"active\":%s}\n", st->current_active ? "true" : "false");
        fflush(stdout);
    }
    st->saw_activate = false;
}

static void im_unavailable(void *data, struct zwp_input_method_v2 *im) {
    (void)im;
    struct app_state *st = data;
    st->unavailable = true;
    printf("{\"event\":\"unavailable\",\"reason\":\"compositor input method slot in use\"}\n");
    fflush(stdout);
    g_running = 0;
}

static const struct zwp_input_method_v2_listener im_listener = {
    .activate = im_activate,
    .deactivate = im_deactivate,
    .surrounding_text = im_surrounding_text,
    .text_change_cause = im_text_change_cause,
    .content_type = im_content_type,
    .done = im_done,
    .unavailable = im_unavailable,
};

static void registry_global(void *data, struct wl_registry *reg, uint32_t name,
                            const char *iface, uint32_t version) {
    (void)version;
    struct app_state *st = data;
    if (strcmp(iface, wl_seat_interface.name) == 0 && !st->seat) {
        st->seat = wl_registry_bind(reg, name, &wl_seat_interface, 1);
    } else if (strcmp(iface, zwp_input_method_manager_v2_interface.name) == 0 && !st->im_mgr) {
        st->im_mgr = wl_registry_bind(reg, name, &zwp_input_method_manager_v2_interface, 1);
    }
}

static void registry_global_remove(void *data, struct wl_registry *reg, uint32_t name) {
    (void)data; (void)reg; (void)name;
}

static const struct wl_registry_listener registry_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

int main(void) {
    prctl(PR_SET_PDEATHSIG, SIGTERM);
    signal(SIGTERM, handle_sig);
    signal(SIGINT, handle_sig);
    setvbuf(stdout, NULL, _IOLBF, 0);

    struct app_state st = {0};
    st.display = wl_display_connect(NULL);
    if (!st.display) {
        fprintf(stderr, "Cannot connect to Wayland display\n");
        return 1;
    }

    st.registry = wl_display_get_registry(st.display);
    wl_registry_add_listener(st.registry, &registry_listener, &st);
    wl_display_roundtrip(st.display);

    if (!st.seat || !st.im_mgr) {
        printf("{\"event\":\"unavailable\",\"reason\":\"zwp_input_method_manager_v2 missing\"}\n");
        fflush(stdout);
        wl_display_disconnect(st.display);
        return 2;
    }

    st.im = zwp_input_method_manager_v2_get_input_method(st.im_mgr, st.seat);
    zwp_input_method_v2_add_listener(st.im, &im_listener, &st);
    wl_display_roundtrip(st.display);

    if (st.unavailable) {
        zwp_input_method_v2_destroy(st.im);
        zwp_input_method_manager_v2_destroy(st.im_mgr);
        wl_seat_destroy(st.seat);
        wl_registry_destroy(st.registry);
        wl_display_disconnect(st.display);
        return 2;
    }

    printf("{\"event\":\"ready\",\"backend\":\"wayland_im_v2\"}\n");
    fflush(stdout);

    int wl_fd = wl_display_get_fd(st.display);
    while (g_running) {
        while (wl_display_prepare_read(st.display) != 0) {
            if (wl_display_dispatch_pending(st.display) < 0) {
                g_running = 0;
                break;
            }
        }
        if (!g_running) break;

        if (wl_display_flush(st.display) < 0 && errno != EAGAIN) {
            wl_display_cancel_read(st.display);
            break;
        }

        struct pollfd pfd = { .fd = wl_fd, .events = POLLIN, .revents = 0 };
        int rc = poll(&pfd, 1, -1);
        if (rc < 0) {
            wl_display_cancel_read(st.display);
            if (errno == EINTR) continue;
            break;
        }
        if (pfd.revents & POLLIN) {
            if (wl_display_read_events(st.display) < 0) break;
        } else {
            wl_display_cancel_read(st.display);
        }
        if (wl_display_dispatch_pending(st.display) < 0) break;
        if (pfd.revents & (POLLERR | POLLHUP)) break;
    }

    if (st.im) zwp_input_method_v2_destroy(st.im);
    if (st.im_mgr) zwp_input_method_manager_v2_destroy(st.im_mgr);
    if (st.seat) wl_seat_destroy(st.seat);
    if (st.registry) wl_registry_destroy(st.registry);
    wl_display_disconnect(st.display);
    return st.unavailable ? 2 : 0;
}
