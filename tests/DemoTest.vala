/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// The demo's pages, driven as a person would.

private delegate bool Match (Gtk.Widget widget);

private Gtk.Widget[] find (Gtk.Widget root, Match match) {
    Gtk.Widget[] found = {};
    if (match (root)) {
        found += root;
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        foreach (var widget in find (child, match)) {
            found += widget;
        }
    }
    return found;
}

private Gtk.Widget[] of_type (Gtk.Widget root, Type type) {
    return find (root, (widget) => widget.get_type ().is_a (type));
}

private Gtk.Button button_saying (Gtk.Widget root, string text) {
    var found = find (root, (widget) => widget is Gtk.Button && ((Gtk.Button) widget).label == text);
    assert_cmpint (found.length, CompareOperator.GE, 1);
    return (Gtk.Button) found[0];
}

/* The button that shows a label somewhere inside it */
private Gtk.Button button_holding (Gtk.Widget root, string text) {
    var found = find (root, (widget) => widget is Gtk.Label && ((Gtk.Label) widget).label == text);
    assert_cmpint (found.length, CompareOperator.GE, 1);
    return (Gtk.Button) found[0].get_ancestor (typeof (Gtk.Button));
}

private void pass (uint ms) {
    var loop = new MainLoop ();
    Timeout.add (ms, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

private delegate bool Condition ();

private void wait_for (Condition condition) {
    var deadline = get_monotonic_time () + 10 * 1000000;
    while (!condition ()) {
        assert_true (get_monotonic_time () < deadline);
        MainContext.default ().iteration (false);
        Thread.usleep (2000);
    }
}

private bool revealed (Gtk.Widget root) {
    var toast = of_type (root, typeof (Granite.Toast))[0];
    return ((Gtk.Revealer) of_type (toast, typeof (Gtk.Revealer))[0]).reveal_child;
}

private Gtk.Window? other_than (Gtk.Window window) {
    var all = Gtk.Window.get_toplevels ();
    for (uint i = 0; i < all.get_n_items (); i++) {
        var found = (Gtk.Window) all.get_item (i);
        if (found != window && found.visible && found is Gtk.Dialog) {
            return found;
        }
    }
    return null;
}

/* A window for the case to fill, closed again afterwards */
private Gtk.Window window;

private void window_up () {
    window = new Gtk.Window ();
}

private void window_down () {
    // GLib also calls this for a case it frees without having run it (-p, a subprocess)
    if (window == null) {
        return;
    }

    window.destroy ();
    window = null;
}

private void test_dialogs () {
    var parent = window;
    var page = new DialogsView (parent);
    parent.child = page;
    parent.present ();

    foreach (var opener in new string[] { "Show Dialog", "Show MessageDialog" }) {
        // Cancelling closes without a word; the suggested action also says it did something
        foreach (var suggested in new bool[] { false, true }) {
            button_saying (page, opener).clicked ();
            var dialog = (Gtk.Dialog) other_than (parent);
            assert_true (dialog.transient_for == parent);
            dialog.response (suggested ? Gtk.ResponseType.ACCEPT : Gtk.ResponseType.CANCEL);
            assert_null (other_than (parent));
            assert_true (revealed (page) == suggested);
        }
        var toast = (Granite.Toast) of_type (page, typeof (Granite.Toast))[0];
        toast.withdraw ();
    }
}

private void test_toast_page () {
    var page = new ToastView ();
    window.child = page;
    window.present ();
    button_saying (page, "Press Me").clicked ();
    assert_true (revealed (page));
    button_saying (page, "Do Things").clicked ();
    var toast = (Granite.Toast) of_type (page, typeof (Granite.Toast))[0];
    assert_cmpstr (toast.title, CompareOperator.EQ, "Already did the thing");
    assert_cmpint (find (page, (w) => w is Gtk.Label && ((Gtk.Label) w).label == "Did The Thing").length,
                   CompareOperator.EQ, 1);
}

private void test_controls () {
    var page = new ControlsView ();
    // The scale button has one of its own
    var scales = find (page, (w) => w is Gtk.Scale && w.get_ancestor (typeof (Gtk.ScaleButton)) == null);
    var bars = of_type (page, typeof (Gtk.ProgressBar));
    var levels = of_type (page, typeof (Gtk.LevelBar));
    assert_cmpint (scales.length, CompareOperator.EQ, 2);
    assert_cmpfloat (((Gtk.ProgressBar) bars[0]).fraction, CompareOperator.EQ, 0.8);

    ((Gtk.Scale) scales[0]).adjustment.value = 0.5;
    assert_cmpfloat (((Gtk.ProgressBar) bars[0]).fraction, CompareOperator.EQ, 0.5);
    assert_cmpfloat (((Gtk.LevelBar) levels[0]).value, CompareOperator.EQ, 0.5);
    assert_cmpfloat (((Gtk.LevelBar) levels[1]).value, CompareOperator.EQ, 2.0);
    ((Gtk.Scale) scales[1]).adjustment.value = 0.4;
    assert_cmpfloat (((Gtk.ProgressBar) bars[1]).fraction, CompareOperator.EQ, 0.4);
    assert_cmpfloat (((Gtk.LevelBar) levels[3]).value, CompareOperator.EQ, 10.0);

    // One accent colour at a time, each named in its tooltip
    var accents = find (page, (w) => w is Gtk.CheckButton && w.has_css_class (Granite.CssClass.ACCENT));
    assert_cmpint (accents.length, CompareOperator.EQ, 12);
    ((Gtk.CheckButton) accents[0]).active = true;
    ((Gtk.CheckButton) accents[3]).active = true;
    assert_false (((Gtk.CheckButton) accents[0]).active);
    assert_true (Granite.AccentColor.YELLOW.to_name () in accents[3].tooltip_markup);
}

private void test_lists () {
    var page = new ListsView ();
    window.child = page;
    window.present ();
    window.set_default_size (600, 900);
    var list = (Gtk.ListBox) of_type (page, typeof (Gtk.ListBox))[0];
    var separators = (Granite.SwitchModelButton) of_type (page, typeof (Granite.SwitchModelButton))[0];
    assert_true (list.show_separators);
    separators.active = false;
    assert_false (list.show_separators);

    wait_for (() => find (page, (w) => w is Gtk.Label && ((Gtk.Label) w).label == "Row 5").length == 1);
    wait_for (() => find (page, (w) => w is Gtk.Label && ((Gtk.Label) w).label == "Videos").length == 1);

    // Each opening of a row's menu is counted in it
    var row = (Granite.ListItem) of_type (of_type (page, typeof (Gtk.ListView))[0], typeof (Granite.ListItem))[0];
    var menu = (MenuModel) row.menu_model;
    row.setup_menu ();
    row.setup_menu ();
    string label;
    assert_true (menu.get_item_attribute (menu.get_n_items () - 1, Menu.ATTRIBUTE_LABEL, "s", out label));
    assert_cmpstr (label, CompareOperator.EQ, "Opened 2 times");
}

private void test_welcome () {
    var page = new WelcomeView ();
    window.child = page;
    window.present ();

    // Links open in the browser the person has, here one that only writes the address down
    foreach (var choice in new string[] { "Visit Valadoc", "Get Granite Source" }) {
        button_holding (page, choice).clicked ();
    }
    var log = Path.build_filename (Environment.get_variable ("DEMO_TEST_DIR"), "opened");
    string opened = "";
    wait_for (() => {
        try {
            FileUtils.get_contents (log, out opened);
        } catch (FileError e) {
            return false;
        }
        return "valadoc.org/granite" in opened && "github.com/elementary/granite" in opened;
    });

    var hide = button_holding (page, "Hide This Button");
    assert_true (hide.visible);
    hide.clicked ();
    assert_false (hide.visible);
}

private void test_form () {
    var page = new FormView ();
    var entry = (Granite.ValidatedEntry) of_type (page, typeof (Granite.ValidatedEntry))[0];
    var submit = button_saying (page, "Submit");
    assert_false (submit.sensitive);
    entry.text = "Capitals9";
    assert_false (submit.sensitive);
    entry.text = "lowercase9";
    assert_true (submit.sensitive);

    var date = (Granite.DatePicker) of_type (page, typeof (Granite.DatePicker))[0];
    date.date = new DateTime.local (2001, 2, 3, 0, 0, 0);
    var expected = date.date.format (Granite.DateTime.get_default_date_format (true, true, true));
    assert_cmpint (find (page, (w) => w is Gtk.Label && ((Gtk.Label) w).label == expected).length,
                   CompareOperator.EQ, 1);
}

private void test_style_and_overlay () {
    var css = new CSSView (window);
    window.child = css;
    var devel = (Granite.SwitchModelButton) of_type (css, typeof (Granite.SwitchModelButton))[0];
    devel.active = true;
    devel.clicked ();
    assert_true (window.has_css_class (Granite.CssClass.DEVEL) == devel.active);
    devel.active = !devel.active;
    devel.clicked ();
    assert_true (window.has_css_class (Granite.CssClass.DEVEL) == devel.active);

    var overlay = new OverlayBarView ();
    var spinner = (Gtk.ToggleButton) button_saying (overlay, "Show Spinner");
    var bar = (Granite.OverlayBar) of_type (overlay, typeof (Granite.OverlayBar))[0];
    spinner.active = true;
    assert_true (bar.active);
    spinner.active = false;
    assert_false (bar.active);
}

private void test_static_pages () {
    var box = new BoxView ();
    assert_cmpstr (box.title, CompareOperator.EQ, "Granite.Box");
    var labels = new LabelView ();
    assert_cmpint (of_type (labels, typeof (Granite.AccelLabel)).length, CompareOperator.EQ, 1);
    var uris = new SettingsUrisView ();
    var links = of_type (uris, typeof (Gtk.LinkButton));
    assert_cmpint (links.length, CompareOperator.EQ, 7);
    foreach (var link in links) {
        assert_true (((Gtk.LinkButton) link).uri.has_prefix ("settings://"));
    }

    var hypertext = new HyperTextViewGrid ();
    var view = (Granite.HyperTextView) of_type (hypertext, typeof (Granite.HyperTextView))[0];
    pass (500);
    var tagged = false;
    view.buffer.tag_table.foreach ((tag) => {
        tagged = tagged || tag.get_data<string?> ("uri") == "https://elementary.io/";
    });
    assert_true (tagged);

    // The map is not shown: showing it would fetch tiles
    var map = new MapsView ();
    assert_cmpstr (map.title, CompareOperator.EQ, "Shumate.SimpleMap");
    var utils = new UtilsView ();
    var tooltips = find (utils, (w) => w is Gtk.Button && w.tooltip_markup != null && "Ctrl" in w.tooltip_markup);
    assert_cmpint (tooltips.length, CompareOperator.EQ, 2);
}

private class Launcher {
    public double progress = -1;
    public int64 count = -1;
    public bool progress_visible = false;
    public bool count_visible = false;
}

private void test_application_page () {
    if (Environment.get_variable ("DEMO_TEST_BUS") == null) {
        Test.skip ("no dbus-daemon");
        return;
    }
    var launcher = new Launcher ();
    DBusConnection bus;
    try {
        bus = Bus.get_sync (BusType.SESSION);
    } catch (Error e) {
        error ("%s", e.message);
    }
    var subscription = bus.signal_subscribe (null, "com.canonical.Unity.LauncherEntry", "Update", null, null,
                                             DBusSignalFlags.NONE, (c, s, p, i, n, parameters) => {
        var changed = parameters.get_child_value (1);
        var progress = changed.lookup_value ("progress", VariantType.DOUBLE);
        var count = changed.lookup_value ("count", VariantType.INT64);
        var progress_visible = changed.lookup_value ("progress-visible", VariantType.BOOLEAN);
        var count_visible = changed.lookup_value ("count-visible", VariantType.BOOLEAN);
        if (progress != null) {
            launcher.progress = progress.get_double ();
        }
        if (count != null) {
            launcher.count = count.get_int64 ();
        }
        if (progress_visible != null) {
            launcher.progress_visible = progress_visible.get_boolean ();
        }
        if (count_visible != null) {
            launcher.count_visible = count_visible.get_boolean ();
        }
    });

    var page = new ApplicationView ();
    var switches = of_type (page, typeof (Gtk.Switch));
    var scale = (Gtk.Scale) of_type (page, typeof (Gtk.Scale))[0];
    var spin = (Gtk.SpinButton) of_type (page, typeof (Gtk.SpinButton))[0];
    assert_false (scale.sensitive);
    assert_false (spin.sensitive);
    ((Gtk.Switch) switches[0]).active = true;
    ((Gtk.Switch) switches[1]).active = true;
    assert_true (scale.sensitive);
    assert_true (spin.sensitive);
    scale.set_value (0.5);
    spin.value = 3;
    wait_for (() => launcher.progress == 0.5 && launcher.count == 3 && launcher.progress_visible
                    && launcher.count_visible);
    bus.signal_unsubscribe (subscription);
}

private TestDBus bus_daemon;

int main (string[] args) {
    // A home of its own, with a browser that only notes what it was asked to open
    string dir;
    try {
        dir = DirUtils.make_tmp ("granite-demo-XXXXXX");
        DirUtils.create_with_parents (dir + "/data/applications", 0700);
        FileUtils.set_contents (dir + "/data/applications/notes.desktop",
            "[Desktop Entry]\nType=Application\nName=Notes\nExec=sh -c 'echo \"$0\" >> %s/opened' %%u\n".printf (dir)
            + "MimeType=x-scheme-handler/https;\n");
        DirUtils.create_with_parents (dir + "/config", 0700);
        FileUtils.set_contents (dir + "/config/mimeapps.list",
            "[Default Applications]\nx-scheme-handler/https=notes.desktop\n");
    } catch (Error e) {
        error ("%s", e.message);
    }
    Environment.set_variable ("DEMO_TEST_DIR", dir, true);
    Environment.set_variable ("XDG_DATA_HOME", dir + "/data", true);
    Environment.set_variable ("XDG_CONFIG_HOME", dir + "/config", true);
    Environment.set_variable ("XDG_CACHE_HOME", dir + "/cache", true);
    Environment.set_variable ("GSETTINGS_BACKEND", "memory", true);
    Environment.set_variable ("GDK_DEBUG", "no-portals", true);

    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    // Before GTK, for GTestDBus; it clears the display
    var display = Environment.get_variable ("DISPLAY");
    var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
    if (Environment.find_program_in_path ("dbus-daemon") != null) {
        bus_daemon = new TestDBus (TestDBusFlags.NONE);
        bus_daemon.up ();
        Environment.set_variable ("DEMO_TEST_BUS", "1", true);
    } else {
        Environment.unset_variable ("DBUS_SESSION_BUS_ADDRESS");
    }
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }
    if (wayland != null) {
        Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
    }
    if (!Gtk.init_check ()) {
        return 77;
    }
    Granite.init ();

    var app = new Gtk.Application ("org.orbylis.granite.DemoTest", ApplicationFlags.NON_UNIQUE);
    try {
        app.register ();
    } catch (Error e) {
        error ("%s", e.message);
    }
    GLib.Application.set_default (app);

    Test.add_func ("/demo/controls", test_controls);
    Test.add_func ("/demo/form", test_form);
    Test.add_func ("/demo/static-pages", test_static_pages);
    Test.add_func ("/demo/application", test_application_page);
    var in_window = new TestSuite ("demo");
    in_window.add (new TestCase ("dialogs", window_up, test_dialogs, window_down));
    in_window.add (new TestCase ("toast", window_up, test_toast_page, window_down));
    in_window.add (new TestCase ("lists", window_up, test_lists, window_down));
    in_window.add (new TestCase ("welcome", window_up, test_welcome, window_down));
    in_window.add (new TestCase ("style-and-overlay", window_up, test_style_and_overlay, window_down));
    TestSuite.get_root ().add_suite ((owned) in_window);
    return Test.run ();
}
