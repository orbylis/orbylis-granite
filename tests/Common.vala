/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// What the tests share: the environment they start in, and ways to look at and prod widgets.

// Never released: its watcher ends the daemon with this process
private TestDBus bus_daemon;

/* The bus starts before GTK, as GTestDBus's watcher must not inherit its drivers; it clears the display */
public bool init_test (ref unowned string[] args) {
    Environment.set_variable ("GSETTINGS_BACKEND", "memory", true);
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    if (!Test.subprocess ()) {
        var display = Environment.get_variable ("DISPLAY");
        var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
        var runtime = Environment.get_variable ("XDG_RUNTIME_DIR");
        bus_daemon = new TestDBus (TestDBusFlags.NONE);
        bus_daemon.up ();
        if (display != null) {
            Environment.set_variable ("DISPLAY", display, true);
        }
        if (wayland != null) {
            Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
        }
        if (runtime != null) {
            Environment.set_variable ("XDG_RUNTIME_DIR", runtime, true);
        }
    }
    // Nothing of the real system is asked
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"), true);
    unowned string[]? none = null;
    return Gtk.init_check (ref none);
}

public delegate bool Condition ();

public void wait_for (Condition condition, uint seconds = 10) {
    var deadline = get_monotonic_time () + seconds * 1000000;
    while (!condition ()) {
        assert_true (get_monotonic_time () < deadline);
        MainContext.default ().iteration (false);
        Thread.usleep (2000);
    }
}

public void pass (uint ms) {
    var end = get_monotonic_time () + ms * 1000;
    wait_for (() => get_monotonic_time () >= end);
}

/* Every widget of a type below and including the root, internal children too */
public GenericArray<Gtk.Widget> all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, type, found);
    return found;
}

private void collect (Gtk.Widget root, Type type, GenericArray<Gtk.Widget> into) {
    if (root.get_type ().is_a (type)) {
        into.add (root);
    }
    var container = root as Gtk.Container;
    if (container != null) {
        container.forall ((child) => collect (child, type, into));
    }
}

public Gtk.Widget first (Gtk.Widget root, Type type) {
    var found = all (root, type);
    assert_true (found.length > 0);
    return found[0];
}

public Gtk.Label? label_saying (Gtk.Widget root, string text) {
    var found = all (root, typeof (Gtk.Label));
    for (int i = 0; i < found.length; i++) {
        if (((Gtk.Label) found[i]).label == text) {
            return (Gtk.Label) found[i];
        }
    }
    return null;
}

public Gtk.Button button_saying (Gtk.Widget root, string text) {
    var found = all (root, typeof (Gtk.Button));
    for (int i = 0; i < found.length; i++) {
        var button = (Gtk.Button) found[i];
        if (button.label == text || label_saying (button, text) != null) {
            return button;
        }
    }
    error ("no button “%s”", text);
}

/* A window for the case to fill, closed again afterwards */
public Gtk.Window window;

public void window_up () {
    window = new Gtk.Window ();
    window.set_default_size (600, 500);
}

public void window_down () {
    // GLib also calls this for a case it frees without having run it (-p, a subprocess)
    if (window == null) {
        return;
    }

    window.destroy ();
    window = null;
    pass (20);
}

public void show (Gtk.Widget widget) {
    window.add (widget);
    window.show_all ();
    pass (50);
}

public delegate void CaseFunc ();

/* A case that gets a window */
public void add_window_case (string suite, string name, owned CaseFunc func) {
    Test.add_data_func ("/%s/%s".printf (suite, name), () => {
        window_up ();
        func ();
        window_down ();
    });
}

/* Events as the display server would send them */
private void address (Gdk.Event event, Gtk.Widget widget, Gdk.Window? target) {
    var to = target ?? widget.get_window ();
    // Freeing the event drops a reference
    to.ref ();
    event.any.window = to;
    event.set_device (to.get_display ().get_default_seat ().get_pointer ());
}

public bool button (Gtk.Widget widget, Gdk.EventType type, uint number, double x = 1, double y = 1,
                    Gdk.ModifierType state = 0, Gdk.Window? target = null, uint32 time = 0) {
    var event = new Gdk.Event (type);
    address (event, widget, target);
    event.button.button = number;
    event.button.x = x;
    event.button.y = y;
    event.button.state = state;
    event.button.time = time;
    return widget.event (event);
}

public bool motion (Gtk.Widget widget, double x, double y) {
    var event = new Gdk.Event (Gdk.EventType.MOTION_NOTIFY);
    address (event, widget, null);
    event.motion.x = x;
    event.motion.y = y;
    return widget.event (event);
}

public bool crossing (Gtk.Widget widget, Gdk.EventType type) {
    var event = new Gdk.Event (type);
    address (event, widget, null);
    event.any.window.ref ();
    event.crossing.subwindow = event.any.window;
    return widget.event (event);
}

public bool scroll (Gtk.Widget widget, Gdk.ScrollDirection direction) {
    var event = new Gdk.Event (Gdk.EventType.SCROLL);
    address (event, widget, null);
    event.scroll.direction = direction;
    return widget.event (event);
}

public bool key (Gtk.Widget widget, uint keyval, Gdk.ModifierType state = 0,
                 Gdk.EventType type = Gdk.EventType.KEY_PRESS) {
    var event = new Gdk.Event (type);
    address (event, widget, null);
    event.key.keyval = keyval;
    event.key.state = state;
    return widget.event (event);
}

public bool focus_out (Gtk.Widget widget) {
    var event = new Gdk.Event (Gdk.EventType.FOCUS_CHANGE);
    address (event, widget, null);
    event.focus_change.@in = 0;
    return widget.event (event);
}
