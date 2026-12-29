/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

/*
 * A GtkScrolledWindow that draws something behind what it scrolls. A menu popover looks up its pages through a
 * scrolled window, so the shape of a joined menu has to be one. GTK keeps the struct private, so the type cannot be
 * declared in C or Vala; it is registered here with the sizes GLib reports for its parent.
 */

#include <gtk/gtk.h>

typedef void (*GraniteBackground) (GtkWidget *widget, GtkSnapshot *snapshot, gpointer target);

typedef struct {
    GraniteBackground draw;
    gpointer target;
    GDestroyNotify destroy;
} Background;

static GtkWidgetClass *parent_class = NULL;

static void free_background (gpointer data) {
    Background *background = data;
    if (background->destroy != NULL) {
        background->destroy (background->target);
    }

    g_free (background);
}

static void snapshot (GtkWidget *widget, GtkSnapshot *s) {
    Background *background = g_object_get_data (G_OBJECT (widget), "granite-background");
    if (background != NULL) {
        background->draw (widget, s, background->target);
    }

    parent_class->snapshot (widget, s);
}

static void class_init (gpointer klass, gpointer data) {
    parent_class = g_type_class_peek_parent (klass);
    GTK_WIDGET_CLASS (klass)->snapshot = snapshot;
}

static GType scrolled_get_type (void) {
    static gsize type = 0;
    if (g_once_init_enter (&type)) {
        GTypeQuery parent;
        g_type_query (GTK_TYPE_SCROLLED_WINDOW, &parent);
        GType registered = g_type_register_static_simple (GTK_TYPE_SCROLLED_WINDOW, "GraniteJoinedScrolled",
                                                          parent.class_size, class_init, parent.instance_size, NULL, 0);
        g_once_init_leave (&type, registered);
    }

    return type;
}

GtkScrolledWindow *granite_joined_menus_scrolled_new (GraniteBackground draw, gpointer target, GDestroyNotify destroy) {
    Background *background = g_new0 (Background, 1);
    background->draw = draw;
    background->target = target;
    background->destroy = destroy;

    GtkScrolledWindow *scrolled = g_object_new (scrolled_get_type (), "propagate-natural-width", TRUE,
                                                "propagate-natural-height", TRUE, NULL);
    g_object_set_data_full (G_OBJECT (scrolled), "granite-background", background, free_background);
    // A full reference for the caller, as Vala expects of what a function returns
    return g_object_ref_sink (scrolled);
}
