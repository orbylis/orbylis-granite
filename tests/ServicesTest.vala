/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// Everything that talks to the desktop over D-Bus, against stand-ins on a private bus.

/* The portal's settings, as the desktop would answer them */
[DBus (name = "org.freedesktop.portal.Settings")]
public class FakePortal : Object {
    private HashTable<string, Variant> values = new HashTable<string, Variant> (str_hash, str_equal);
    private int broken = 0;

    public signal void setting_changed (string namespace_, string key, Variant value);

    [DBus (visible = false)]
    public void put (string namespace_, string key, Variant value) {
        lock (values) {
            values[namespace_ + " " + key] = value;
        }
    }

    [DBus (visible = false)]
    public void set_broken (bool is_broken) {
        AtomicInt.set (ref broken, is_broken ? 1 : 0);
    }

    public Variant read (string namespace_, string key) throws DBusError, IOError {
        lock (values) {
            var value = values[namespace_ + " " + key];
            if (AtomicInt.get (ref broken) == 1 || value == null) {
                throw new DBusError.FAILED ("portal is broken");
            }

            return new Variant.variant (value);
        }
    }

    public HashTable<string, HashTable<string, Variant>> read_all (string[] namespaces) throws DBusError, IOError {
        if (AtomicInt.get (ref broken) == 1) {
            throw new DBusError.FAILED ("portal is broken");
        }

        var all = new HashTable<string, HashTable<string, Variant>> (str_hash, str_equal);
        lock (values) {
            foreach (var wanted in namespaces) {
                var found = new HashTable<string, Variant> (str_hash, str_equal);
                values.foreach ((name, value) => {
                    if (name.has_prefix (wanted + " ")) {
                        found[name.substring (wanted.length + 1)] = value;
                    }
                });
                all[wanted] = found;
            }
        }

        return all;
    }
}

public struct FakeContract {
    public string id;
    public string display_name;
    public string description;
    public string icon;
}

[DBus (name = "io.elementary.Contractor")]
public class FakeContractor : Object {
    private int revision = 0;
    private string[] calls = {};

    public signal void contracts_changed ();

    [DBus (visible = false)]
    public void change () {
        AtomicInt.inc (ref revision);
        contracts_changed ();
    }

    [DBus (visible = false)]
    public string[] taken () {
        lock (calls) {
            var made = calls;
            calls = {};
            return made;
        }
    }

    private FakeContract[] contracts () {
        var mail = FakeContract () {
            id = "mail",
            display_name = AtomicInt.get (ref revision) == 0 ? "Send by Mail" : "Mail It",
            description = "Attach to a message",
            icon = "mail-send"
        };
        if (AtomicInt.get (ref revision) > 0) {
            return { mail };
        }

        return { mail, FakeContract () { id = "wall", display_name = "Set as Wallpaper", description = "",
                                          icon = "/usr/share/pixmaps/wall.png" } };
    }

    private void record (string call) {
        lock (calls) {
            calls += call;
        }
    }

    public FakeContract[] list_all_contracts () throws DBusError, IOError {
        return contracts ();
    }

    public FakeContract[] get_contracts_by_mime (string mime_type) throws DBusError, IOError {
        record ("mime " + mime_type);
        return { contracts ()[0] };
    }

    public FakeContract[] get_contracts_by_mimelist (string[] mime_types) throws DBusError, IOError {
        record ("mimes " + string.joinv (",", mime_types));
        return { contracts ()[0] };
    }

    public void execute_with_uri (string id, string uri) throws DBusError, IOError {
        record ("run %s %s".printf (id, uri));
    }

    public void execute_with_uri_list (string id, string[] uris) throws DBusError, IOError {
        record ("run %s %s".printf (id, string.joinv (" ", uris)));
    }
}

/* The accounts service, which answers for the color scheme when the portal cannot */
[DBus (name = "org.freedesktop.Accounts")]
public class FakeAccounts : Object {
    public const string USER_PATH = "/org/freedesktop/Accounts/User1000";

    public string find_user_by_name (string username) throws DBusError, IOError {
        return USER_PATH;
    }
}

[DBus (name = "org.orbylis.pantheon.AccountsService")]
public class FakeUser : Object {
    public int prefers_color_scheme { get; set; default = 1; }
}

/* Serves the stand-ins from a thread of their own, as the library calls them synchronously */
private class FakeDesktop {
    public FakePortal portal = new FakePortal ();
    public FakeContractor contractor = new FakeContractor ();
    public FakeAccounts accounts = new FakeAccounts ();
    public FakeUser user = new FakeUser ();
    private AsyncQueue<string> ready = new AsyncQueue<string> ();
    private Thread<void*> thread;

    public void start () {
        thread = new Thread<void*> ("fakes", () => {
            var context = new MainContext ();
            context.push_thread_default ();
            try {
                var connection = new DBusConnection.for_address_sync (
                    Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"),
                    DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
                connection.register_object ("/org/freedesktop/portal/desktop", portal);
                connection.register_object ("/io/elementary/contractor", contractor);
                connection.register_object ("/org/freedesktop/Accounts", accounts);
                connection.register_object (FakeAccounts.USER_PATH, user);
                // Vala's D-Bus objects do not announce their changed properties
                user.notify["prefers-color-scheme"].connect (() => {
                    var changed = new VariantBuilder (new VariantType ("a{sv}"));
                    changed.add ("{sv}", "PrefersColorScheme", new Variant.int32 (user.prefers_color_scheme));
                    try {
                        connection.emit_signal (null, FakeAccounts.USER_PATH, "org.freedesktop.DBus.Properties",
                            "PropertiesChanged", new Variant ("(sa{sv}as)", "org.orbylis.pantheon.AccountsService",
                            changed, null));
                    } catch (Error e) {
                        error ("%s", e.message);
                    }
                });
                foreach (var name in new string[] { "org.freedesktop.portal.Desktop", "io.elementary.Contractor",
                                                  "org.freedesktop.Accounts" }) {
                    connection.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                          "RequestName", new Variant ("(su)", name, 0), null, DBusCallFlags.NONE, -1);
                }
                ready.push ("ready");
                new MainLoop (context).run ();
                connection.close_sync ();
            } catch (Error e) {
                error ("%s", e.message);
            }
            return null;
        });
        ready.pop ();
    }
}

private FakeDesktop desktop;

private delegate bool Condition ();

private void wait_for (Condition condition, uint seconds = 5) {
    var deadline = get_monotonic_time () + seconds * 1000000;
    while (!condition ()) {
        assert_true (get_monotonic_time () < deadline);
        MainContext.default ().iteration (false);
        Thread.usleep (2000);
    }
}

private Variant rgb (double red, double green, double blue) {
    return new Variant ("(ddd)", red, green, blue);
}

private void test_accent_color () {
    var settings = Granite.Settings.get_default ();
    assert_cmpstr (settings.accent_color.to_string (), CompareOperator.EQ, "rgb(255,0,0)");

    var told = 0;
    var handler = settings.notify["accent-color"].connect (() => told++);
    desktop.portal.setting_changed ("org.freedesktop.appearance", "color-scheme", new Variant.uint32 (1));
    desktop.portal.setting_changed ("org.freedesktop.appearance", "accent-color", rgb (0, 0, 1));
    wait_for (() => told > 0);
    assert_cmpstr (settings.accent_color.to_string (), CompareOperator.EQ, "rgb(0,0,255)");
    assert_cmpint (told, CompareOperator.EQ, 1);
    settings.disconnect (handler);
}

private void test_accent_color_without_portal () {
    if (Test.subprocess ()) {
        Granite.init ();
        assert_cmpstr (Granite.Settings.get_default ().accent_color.to_string (), CompareOperator.EQ,
                       "rgb(54,137,230)");
        return;
    }

    desktop.portal.set_broken (true);
    Test.trap_subprocess (null, 30 * 1000000, 0);
    desktop.portal.set_broken (false);
    Test.trap_assert_passed ();
    Test.trap_assert_stderr ("*portal is broken*");
}

private void test_color_scheme () {
    var settings = Granite.Settings.get_default ();
    var style = Granite.StyleManager.get_default ();
    var gtk_settings = Gtk.Settings.get_default ();
    assert_true (style == Granite.StyleManager.get_for_display (Gdk.Display.get_default ()));
    assert_true (style.display == Gdk.Display.get_default ());
    // Whatever an earlier case left behind
    desktop.portal.setting_changed ("org.freedesktop.appearance", "color-scheme", new Variant.uint32 (0));
    wait_for (() => !gtk_settings.gtk_application_prefer_dark_theme
                    && settings.prefers_color_scheme == Granite.Settings.ColorScheme.NO_PREFERENCE);

    // The desktop turns dark, and the app with it
    desktop.portal.setting_changed ("org.freedesktop.appearance", "color-scheme", new Variant.uint32 (1));
    wait_for (() => gtk_settings.gtk_application_prefer_dark_theme);
    assert_true (settings.prefers_color_scheme == Granite.Settings.ColorScheme.DARK);

    // The app can insist, and then follow the desktop again
    style.color_scheme = LIGHT;
    assert_false (gtk_settings.gtk_application_prefer_dark_theme);
    style.color_scheme = NO_PREFERENCE;
    assert_true (gtk_settings.gtk_application_prefer_dark_theme);
    desktop.portal.setting_changed ("org.freedesktop.appearance", "color-scheme", new Variant.uint32 (2));
    wait_for (() => !gtk_settings.gtk_application_prefer_dark_theme);
    style.color_scheme = DARK;
    assert_true (gtk_settings.gtk_application_prefer_dark_theme);
    style.color_scheme = NO_PREFERENCE;
    assert_false (gtk_settings.gtk_application_prefer_dark_theme);
}

private void test_color_scheme_without_portal () {
    if (Test.subprocess ()) {
        Granite.init ();
        var settings = Granite.Settings.get_default ();
        assert_true (settings.prefers_color_scheme == Granite.Settings.ColorScheme.DARK);
        assert_true (Gtk.Settings.get_default ().gtk_application_prefer_dark_theme);
        try {
            var bus = Bus.get_sync (BusType.SYSTEM);
            bus.call.begin ("org.freedesktop.Accounts", FakeAccounts.USER_PATH, "org.freedesktop.DBus.Properties",
                            "Set", new Variant ("(ssv)", "org.orbylis.pantheon.AccountsService",
                            "PrefersColorScheme", new Variant.int32 (2)), null, DBusCallFlags.NONE, -1);
        } catch (Error e) {
            error ("%s", e.message);
        }
        wait_for (() => settings.prefers_color_scheme == Granite.Settings.ColorScheme.LIGHT);
        return;
    }

    desktop.portal.set_broken (true);
    Test.trap_subprocess (null, 30 * 1000000, 0);
    desktop.portal.set_broken (false);
    Test.trap_assert_passed ();
}

private void test_history () {
    var portal = desktop.portal;
    portal.put ("org.gnome.desktop.privacy", "remember-recent-files", new Variant.boolean (false));
    assert_false (Granite.Services.System.history_is_enabled ());
    portal.put ("org.gnome.desktop.privacy", "remember-recent-files", new Variant.boolean (true));
    assert_true (Granite.Services.System.history_is_enabled ());

    // The desktop's own setting answers when the portal does not
    portal.set_broken (true);
    var settings = new GLib.Settings ("org.gnome.desktop.privacy");
    settings.set_boolean ("remember-recent-files", false);
    assert_false (Granite.Services.System.history_is_enabled ());
    settings.set_boolean ("remember-recent-files", true);
    assert_true (Granite.Services.System.history_is_enabled ());
    portal.set_broken (false);
}

private Gtk.SpinButton[] spin_buttons (Gtk.Widget root) {
    Gtk.SpinButton[] found = {};
    if (root is Gtk.SpinButton) {
        found += (Gtk.SpinButton) root;
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        foreach (var spin in spin_buttons (child)) {
            found += spin;
        }
    }
    return found;
}

private Gtk.ToggleButton? toggle_saying (Gtk.Widget root, string text) {
    if (root is Gtk.ToggleButton && ((Gtk.ToggleButton) root).label == text) {
        return (Gtk.ToggleButton) root;
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        var found = toggle_saying (child, text);
        if (found != null) {
            return found;
        }
    }
    return null;
}

private Gtk.Popover popover_of (Gtk.Widget picker) {
    for (var child = picker.get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (child is Gtk.Popover) {
            return (Gtk.Popover) child;
        }
    }
    assert_not_reached ();
}

private DateTime at (int hour, int minute) {
    return new DateTime.local (2026, 1, 2, hour, minute, 0);
}

private void set_clock (string format) {
    desktop.portal.put ("org.gnome.desktop.interface", "clock-format", new Variant.string (format));
}

/* Types into the entry and presses Enter */
private void type (Granite.TimePicker picker, string text) {
    picker.text = text;
    picker.activate ();
}

private void test_typed_times () {
    set_clock ("24h");
    var picker = new Granite.TimePicker ();
    picker.time = at (8, 0);
    var changes = 0;
    picker.time_changed.connect (() => changes++);

    string[,] cases = {
        { "19:45", "19:45" }, { "1930", "19:30" }, { "7", "07:00" }, { "3:15 pm", "15:15" }, { "3:15 am", "03:15" },
        { "12 am", "00:00" }, { "12:10 pm", "12:10" }, { "7pm", "19:00" }, { "19 am", "19:00" },
        // Nothing to make of these: the last time stays
        { "2561", "19:00" }, { "123456", "19:00" }
    };
    for (int i = 0; i < cases.length[0]; i++) {
        type (picker, cases[i, 0]);
        assert_cmpstr (picker.text, CompareOperator.EQ, cases[i, 1]);
        assert_cmpstr (picker.time.format ("%H:%M"), CompareOperator.EQ, cases[i, 1]);
    }
    assert_cmpint (changes, CompareOperator.GT, 0);

    set_clock ("12h");
    type (picker, "16:05");
    assert_cmpstr (picker.text.strip (), CompareOperator.EQ, at (16, 5).format ("%-l:%M %p").strip ());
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

private void test_time_popover () {
    set_clock ("24h");
    var picker = new Granite.TimePicker ();
    window.child = picker;
    window.present ();
    picker.time = at (15, 7);

    picker.icon_release (Gtk.EntryIconPosition.SECONDARY);
    var spins = spin_buttons (popover_of (picker));
    assert_cmpint (spins.length, CompareOperator.EQ, 2);
    assert_cmpint (spins[0].get_value_as_int (), CompareOperator.EQ, 15);
    assert_cmpstr (spins[1].text, CompareOperator.EQ, "07");
    assert_false (toggle_saying (popover_of (picker), "AM").parent.visible);
    spins[0].value = 9;
    spins[1].value = 42;
    assert_cmpstr (picker.text, CompareOperator.EQ, "09:42");

    // The wheel moves a minute at a time
    var controllers = picker.observe_controllers ();
    for (uint i = 0; i < controllers.get_n_items (); i++) {
        var scroll = controllers.get_item (i) as Gtk.EventControllerScroll;
        if (scroll != null) {
            scroll.scroll (0, -1);
            assert_cmpstr (picker.text, CompareOperator.EQ, "09:43");
            scroll.scroll (1, 0);
            assert_cmpstr (picker.text, CompareOperator.EQ, "09:42");
        }
    }
}

private void test_twelve_hour_popover () {
    set_clock ("12h");
    var picker = new Granite.TimePicker.with_format ("%H:%M", "%H:%M");
    window.child = picker;
    window.present ();
    var popover = popover_of (picker);
    var am = toggle_saying (popover, "AM");
    var pm = toggle_saying (popover, "PM");

    picker.time = at (15, 7);
    picker.icon_release (Gtk.EntryIconPosition.SECONDARY);
    var hours = spin_buttons (popover)[0];
    assert_true (am.parent.visible);
    assert_true (pm.active);
    assert_cmpint (hours.get_value_as_int (), CompareOperator.EQ, 3);

    // Choosing an hour keeps the half of the day
    hours.value = 4;
    assert_cmpstr (picker.text, CompareOperator.EQ, "16:07");
    hours.value = 12;
    assert_cmpstr (picker.text, CompareOperator.EQ, "12:07");

    am.clicked ();
    assert_cmpstr (picker.text, CompareOperator.EQ, "00:07");
    // Choosing the half that is already chosen changes nothing
    am.clicked ();
    assert_cmpstr (picker.text, CompareOperator.EQ, "00:07");
    hours.value = 11;
    assert_cmpstr (picker.text, CompareOperator.EQ, "11:07");
    pm.clicked ();
    assert_cmpstr (picker.text, CompareOperator.EQ, "23:07");

    popover.popdown ();
    picker.time = at (0, 30);
    picker.icon_release (Gtk.EntryIconPosition.SECONDARY);
    assert_true (am.active);
    assert_cmpint (hours.get_value_as_int (), CompareOperator.EQ, 12);
}

private class Badges {
    public HashTable<string, Variant> seen = new HashTable<string, Variant> (str_hash, str_equal);
    public string uri = "";
}

private void test_launcher_badge () {
    var badges = new Badges ();
    DBusConnection bus;
    try {
        bus = Bus.get_sync (BusType.SESSION);
    } catch (Error e) {
        error ("%s", e.message);
    }
    var subscription = bus.signal_subscribe (null, "com.canonical.Unity.LauncherEntry", "Update", null, null,
                                             DBusSignalFlags.NONE, (c, s, p, i, n, parameters) => {
        badges.uri = parameters.get_child_value (0).get_string ();
        var iter = parameters.get_child_value (1).iterator ();
        string key;
        Variant value;
        while (iter.next ("{sv}", out key, out value)) {
            badges.seen[key] = value;
        }
    });

    var done = 0;
    Granite.Services.Application.set_badge.begin (7, () => done++);
    Granite.Services.Application.set_badge_visible.begin (true, () => done++);
    Granite.Services.Application.set_progress.begin (0.25, () => done++);
    Granite.Services.Application.set_progress_visible.begin (true, () => done++);
    wait_for (() => done == 4 && badges.seen.size () == 4);
    assert_cmpstr (badges.uri, CompareOperator.EQ, "application://org.orbylis.granite.ServicesTest.desktop");
    assert_true (badges.seen["count"].get_int64 () == 7);
    assert_true (badges.seen["count-visible"].get_boolean ());
    assert_cmpfloat (badges.seen["progress"].get_double (), CompareOperator.EQ, 0.25);
    assert_true (badges.seen["progress-visible"].get_boolean ());
    bus.signal_unsubscribe (subscription);
}

private void refused_badge (string reason) {
    var done = false;
    Granite.Services.Application.set_badge.begin (1, (obj, res) => {
        try {
            Granite.Services.Application.set_badge.end (res);
            assert_not_reached ();
        } catch (Error e) {
            assert_cmpstr (e.message, CompareOperator.EQ, reason);
        }
        done = true;
    });
    wait_for (() => done);
}

private void test_badge_without_application () {
    if (Test.subprocess ()) {
        refused_badge ("No GApplication has been defined");
        var app = new GLib.Application (null, ApplicationFlags.FLAGS_NONE);
        GLib.Application.set_default (app);
        refused_badge ("The GApplication has no application-id defined");
        return;
    }

    Test.trap_subprocess (null, 30 * 1000000, 0);
    Test.trap_assert_passed ();
}

private void test_contracts () {
    var contractor = desktop.contractor;
    try {
        var proxy = Granite.Services.ContractorProxy.get_instance ();
        assert_true (proxy == Granite.Services.ContractorProxy.get_instance ());

        var all = Granite.Services.ContractorProxy.get_all_contracts ();
        assert_cmpint (all.size, CompareOperator.EQ, 2);
        var mail = all[0];
        assert_cmpstr (mail.get_display_name (), CompareOperator.EQ, "Send by Mail");
        assert_cmpstr (mail.get_description (), CompareOperator.EQ, "Attach to a message");
        assert_cmpstr (((ThemedIcon) mail.get_icon ()).names[0], CompareOperator.EQ, "mail-send");
        assert_cmpstr (((FileIcon) all[1].get_icon ()).file.get_path (), CompareOperator.EQ,
                       "/usr/share/pixmaps/wall.png");

        FileIOStream stream;
        var file = File.new_tmp ("contract-XXXXXX.txt", out stream);
        file.replace_contents ("words".data, null, false, FileCreateFlags.NONE, null);
        var second = File.new_for_path ("/nonexistent/second");
        mail.execute_with_file (file);
        mail.execute_with_files ({ file, second });
        assert_cmpstr (string.joinv (";", contractor.taken ()), CompareOperator.EQ,
                       "run mail %s;run mail %s %s".printf (file.get_uri (), file.get_uri (), second.get_uri ()));

        assert_true (Granite.Services.ContractorProxy.get_contracts_by_mime ("image/png")[0] == mail);
        assert_true (Granite.Services.ContractorProxy.get_contracts_for_file (file)[0] == mail);
        assert_cmpstr (string.joinv (";", contractor.taken ()), CompareOperator.EQ,
                       "mime image/png;mimes text/plain");

        // The same contract objects follow what the service says now
        var changed = 0;
        proxy.contracts_changed.connect (() => changed++);
        contractor.change ();
        wait_for (() => changed == 1);
        assert_cmpstr (mail.get_display_name (), CompareOperator.EQ, "Mail It");
        assert_cmpint (Granite.Services.ContractorProxy.get_all_contracts ().size, CompareOperator.EQ, 1);
        file.delete ();
    } catch (Error e) {
        error ("%s", e.message);
    }
}

// Never released: its watcher ends the daemon with this process
private TestDBus bus_daemon;

int main (string[] args) {
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return 77;
    }
    Environment.set_variable ("GSETTINGS_BACKEND", "memory", true);
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    // The bus starts before GTK, as GTestDBus's watcher must not inherit its drivers; it clears the display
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
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"), true);
    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.add_func ("/services/accent-color/without-portal", test_accent_color_without_portal);
    Test.add_func ("/services/color-scheme/without-portal", test_color_scheme_without_portal);
    if (!Test.subprocess ()) {
        desktop = new FakeDesktop ();
        desktop.portal.put ("org.freedesktop.appearance", "accent-color", rgb (1, 0, 0));
        desktop.portal.put ("org.freedesktop.appearance", "color-scheme", new Variant.uint32 (0));
        desktop.start ();
        Granite.init ();
    }

    // Made only here: a subprocess looks at what happens without one
    Gtk.Application? app = null;
    if (!Test.subprocess ()) {
        app = new Gtk.Application ("org.orbylis.granite.ServicesTest", ApplicationFlags.NON_UNIQUE);
        try {
            app.register ();
        } catch (Error e) {
            error ("%s", e.message);
        }
        GLib.Application.set_default (app);
    }

    Test.add_func ("/services/accent-color/portal", test_accent_color);
    Test.add_func ("/services/color-scheme/portal", test_color_scheme);
    Test.add_func ("/services/history", test_history);
    Test.add_func ("/services/contracts", test_contracts);
    Test.add_func ("/services/badge/launcher", test_launcher_badge);
    Test.add_func ("/services/badge/without-application", test_badge_without_application);
    Test.add_func ("/services/time-picker/typed", test_typed_times);
    var in_group = new TestSuite ("time-picker");
    in_group.add (new TestCase ("popover", window_up, test_time_popover, window_down));
    in_group.add (new TestCase ("twelve-hour", window_up, test_twelve_hour_popover, window_down));
    var in_window = new TestSuite ("services");
    in_window.add_suite ((owned) in_group);
    TestSuite.get_root ().add_suite ((owned) in_window);
    return Test.run ();
}
