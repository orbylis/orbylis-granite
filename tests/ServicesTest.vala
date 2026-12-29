/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// Dates, colours, drawing, and everything that talks to the desktop over D-Bus, against stand-ins on a private bus.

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

/* Serves the stand-ins from a thread of their own, as the library calls them synchronously */
private class FakeDesktop {
    public FakePortal portal = new FakePortal ();
    public FakeContractor contractor = new FakeContractor ();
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
                foreach (var name in new string[] { "org.freedesktop.portal.Desktop", "io.elementary.Contractor" }) {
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

private void test_date_formats () {
    assert_cmpstr (Granite.DateTime.get_default_time_format (), CompareOperator.EQ, "%H:%M");
    assert_cmpstr (Granite.DateTime.get_default_time_format (false, true), CompareOperator.EQ, "%H:%M:%S");
    assert_cmpstr (Granite.DateTime.get_default_time_format (true), CompareOperator.EQ, "%-l:%M %p");
    assert_cmpstr (Granite.DateTime.get_default_time_format (true, true), CompareOperator.EQ, "%-l:%M:%S %p");

    string[] formats = { "%b", "%Y", "%b %e", "%b %e %Y", "%a", "%a %Y", "%a, %b %e", "%a, %b %e, %Y" };
    for (int i = 0; i < formats.length; i++) {
        assert_cmpstr (Granite.DateTime.get_default_date_format ((i & 4) != 0, (i & 2) != 0, (i & 1) != 0),
                       CompareOperator.EQ, formats[i]);
    }

    assert_cmpstr (Granite.DateTime.seconds_to_time (100), CompareOperator.EQ, "01:40");
    assert_cmpstr (Granite.DateTime.seconds_to_time (-100), CompareOperator.EQ, "-1:40");
    assert_cmpstr (Granite.DateTime.seconds_to_time (3723), CompareOperator.EQ, "1:02:03");
}

private void test_relative_dates () {
    desktop.portal.put ("org.gnome.desktop.interface", "clock-format", new Variant.string ("24h"));
    var now = new DateTime.now_local ();
    // Close to midnight the neighbouring times fall on another day
    if (now.get_hour () > 0 && now.get_hour () < 23) {
        assert_cmpstr (Granite.DateTime.get_relative_datetime (now.add_seconds (-5)), CompareOperator.EQ, "Now");
        assert_cmpstr (Granite.DateTime.get_relative_datetime (now.add_minutes (-5)), CompareOperator.EQ, "5m ago");
        assert_cmpstr (Granite.DateTime.get_relative_datetime (now.add_seconds (630)), CompareOperator.EQ, "in 10m");
    }
    assert_cmpstr (Granite.DateTime.get_relative_datetime (now.add_days (-1)), CompareOperator.EQ, "Yesterday");
    assert_cmpstr (Granite.DateTime.get_relative_datetime (now.add_days (1)), CompareOperator.EQ, "Tomorrow");
    var soon = now.add_days (3);
    assert_cmpstr (Granite.DateTime.get_relative_datetime (soon), CompareOperator.EQ, soon.format ("%a"));
    var old = now.add_years (-3);
    assert_cmpstr (Granite.DateTime.get_relative_datetime (old), CompareOperator.EQ, old.format ("%x"));
    var later = new DateTime.local (now.get_year (), now.get_month () > 6 ? 1 : 12, 15, 12, 0, 0);
    assert_cmpstr (Granite.DateTime.get_relative_datetime (later), CompareOperator.EQ, later.format ("%b %e"));
}

/* The hours away from now, on the same day */
private void test_hours_away () {
    var now = new DateTime.now_local ();
    foreach (var hours in new int[] { -20, -13, -3, 3, 13, 20 }) {
        // Half a minute further out, so that the rounding does not depend on how long the call takes
        var then = now.add_hours (hours).add_seconds (hours > 0 ? 30 : -30);
        if (!Granite.DateTime.is_same_day (now, then)) {
            continue;
        }

        var text = Granite.DateTime.get_relative_datetime (then);
        if (hours == -3) {
            assert_cmpstr (text, CompareOperator.EQ, "3h ago");
        } else if (hours == 3) {
            assert_cmpstr (text, CompareOperator.EQ, "in 3h");
        } else {
            assert_true (":" in text);
        }
    }
}

private void test_color () {
    var color = new Granite.Drawing.Color (1, 0, 0, 1);
    assert_cmpfloat (color.get_hue (), CompareOperator.EQ, 0);
    assert_cmpfloat (color.get_sat (), CompareOperator.EQ, 1);
    assert_cmpfloat (color.get_val (), CompareOperator.EQ, 1);
    assert_cmpstr (color.to_string (), CompareOperator.EQ, "rgb(255,0,0)");

    var copy = new Granite.Drawing.Color.from_int (color.to_int ());
    assert_cmpfloat (copy.R, CompareOperator.EQ, 1);
    assert_cmpfloat (copy.A, CompareOperator.EQ, 1);
    assert_cmpstr (new Granite.Drawing.Color.from_string ("#00ff00").to_string (), CompareOperator.EQ, "rgb(0,255,0)");
    var gdk = Gdk.Color () { red = 0, green = 0, blue = uint16.MAX };
    assert_cmpfloat (new Granite.Drawing.Color.from_gdk (gdk).get_hue (), CompareOperator.EQ, 240);
    assert_cmpfloat (new Granite.Drawing.Color.from_rgba ({ 0, 1, 1, 1 }).get_hue (), CompareOperator.EQ, 180);

    // Every sixth of the colour wheel
    foreach (var hue in new double[] { 30, 90, 150, 210, 270, 330, 360 }) {
        assert_cmpfloat_with_epsilon (color.set_hue (hue).get_hue (), hue % 360, 0.001);
    }
    // 360 is red again, not black
    assert_cmpfloat (color.set_hue (360).get_val (), CompareOperator.EQ, 1);
    color.set_hue (0).add_hue (-30);
    assert_cmpfloat_with_epsilon (color.get_hue (), 330, 0.001);

    assert_cmpfloat_with_epsilon (color.set_sat (0.5).get_sat (), 0.5, 0.001);
    assert_cmpfloat_with_epsilon (color.set_min_sat (0.8).get_sat (), 0.8, 0.001);
    assert_cmpfloat_with_epsilon (color.set_max_sat (0.3).get_sat (), 0.3, 0.001);
    assert_cmpfloat_with_epsilon (color.multiply_sat (2).get_sat (), 0.6, 0.001);
    assert_cmpfloat_with_epsilon (color.set_val (0.5).get_val (), 0.5, 0.001);
    assert_cmpfloat_with_epsilon (color.set_min_value (0.7).get_val (), 0.7, 0.001);
    assert_cmpfloat_with_epsilon (color.set_max_val (0.6).get_val (), 0.6, 0.001);
    assert_cmpfloat_with_epsilon (color.brighten_val (0.5).get_val (), 0.8, 0.001);
    assert_cmpfloat_with_epsilon (color.darken_val (0.5).get_val (), 0.7, 0.001);
    assert_cmpfloat_with_epsilon (color.darken_by_sat (0.5).get_val (), 0.4, 0.001);
    assert_cmpfloat (color.set_alpha (0.25).A, CompareOperator.EQ, 0.25);
    assert_cmpfloat (color.set_sat (0).get_hue (), CompareOperator.EQ, 0);
    assert_cmpfloat (color.set_val (0).get_sat (), CompareOperator.EQ, 0);

    color.settings_deserialize ("255;;0;;300;;-4");
    assert_cmpstr (color.settings_serialize (), CompareOperator.EQ, "255;;0;;255;;0");
}

private Granite.Drawing.BufferSurface red_dot (int size) {
    var buffer = new Granite.Drawing.BufferSurface (size, size);
    buffer.context.set_source_rgb (1, 0, 0);
    buffer.context.rectangle (size / 4, size / 4, size / 2, size / 2);
    buffer.context.fill ();
    return buffer;
}

private uint8 alpha_at (Granite.Drawing.BufferSurface buffer, int x, int y) {
    var pixbuf = buffer.load_to_pixbuf ();
    unowned uint8[] pixels = pixbuf.get_pixels ();
    return pixels[y * pixbuf.rowstride + x * 4 + 3];
}

private void test_drawing () {
    var buffer = red_dot (32);
    assert_cmpint (alpha_at (buffer, 16, 16), CompareOperator.EQ, 255);
    assert_cmpint (alpha_at (buffer, 6, 16), CompareOperator.EQ, 0);
    var average = buffer.average_color ();
    assert_cmpfloat_with_epsilon (average.get_hue (), 0, 0.001);
    assert_cmpfloat_with_epsilon (average.get_val (), 0.8, 0.001);
    assert_cmpfloat_with_epsilon (Granite.Drawing.Utilities.average_color (buffer.load_to_pixbuf ()).get_hue (), 0, 0.001);

    // A blur spreads the dot past its edge
    buffer.exponential_blur (0);
    assert_cmpint (alpha_at (buffer, 6, 16), CompareOperator.EQ, 0);
    buffer.exponential_blur (4);
    assert_cmpint (alpha_at (buffer, 6, 16), CompareOperator.GT, 0);
    buffer = red_dot (32);
    buffer.fast_blur (0);
    buffer.fast_blur (40);
    assert_cmpint (alpha_at (buffer, 6, 16), CompareOperator.EQ, 0);
    buffer.fast_blur (4, 2);
    assert_cmpint (alpha_at (buffer, 6, 16), CompareOperator.GT, 0);
    buffer = red_dot (32);
    buffer.gaussian_blur (4);
    assert_cmpint (alpha_at (buffer, 6, 16), CompareOperator.GT, 0);

    buffer.clear ();
    assert_cmpint (alpha_at (buffer, 16, 16), CompareOperator.EQ, 0);

    var similar = new Granite.Drawing.BufferSurface.with_surface (8, 8, buffer.surface);
    var other = new Granite.Drawing.BufferSurface.with_buffer_surface (8, 4, similar);
    assert_cmpint (other.width + other.height, CompareOperator.EQ, 12);

    var context = new Cairo.Context (other.surface);
    Granite.Drawing.Utilities.cairo_rounded_rectangle (context, 0, 0, 8, 4, 1);
    double x1, y1, x2, y2;
    context.path_extents (out x1, out y1, out x2, out y2);
    assert_cmpfloat (x2 - x1, CompareOperator.EQ, 8);
}

private void test_logger () {
    if (Test.subprocess ()) {
        Granite.Services.Logger.initialize ("test");
        Granite.Services.Logger.DisplayLevel = Granite.Services.LogLevel.DEBUG;
        Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR);
        debug ("a debug line");
        message ("a plain line");
        Granite.Services.Logger.notification ("a notice");
        warning ("a warning\nover two lines");
        log ("domain", LogLevelFlags.LEVEL_CRITICAL, "a critical line");
        log (null, LogLevelFlags.LEVEL_INFO, "an info line");
        Granite.Services.Logger.DisplayLevel = Granite.Services.LogLevel.FATAL;
        message ("a hidden line");
        return;
    }

    Test.trap_subprocess (null, 30 * 1000000, 0);
    Test.trap_assert_passed ();
    Test.trap_assert_stdout ("*DEBUG*a debug line*INFO*a plain line*NOTIFY*a notice*WARNING*a warningover two lines*"
                             + "FATAL*[domain]*a critical line*INFO*an info line*");
    Test.trap_assert_stdout_unmatched ("*a hidden line*");
}

private void test_paths () {
    try {
        var home = DirUtils.make_tmp ("granite-paths-XXXXXX");
        Environment.set_variable ("XDG_CONFIG_HOME", home + "/config", true);
        Environment.set_variable ("XDG_DATA_HOME", home + "/data", true);
        Environment.set_variable ("XDG_CACHE_HOME", home + "/cache", true);
        Environment.set_variable ("XDG_DATA_DIRS", home + "/one:" + home + "/two", true);
        Granite.Services.Paths.initialize ("app", "/usr/share/app");
        assert_cmpstr (Granite.Services.Paths.user_config_folder.get_path (), CompareOperator.EQ, home + "/config/app");
        assert_true (FileUtils.test (home + "/cache/app", FileTest.IS_DIR));
        assert_cmpuint (Granite.Services.Paths.xdg_data_dir_folders.length (), CompareOperator.EQ, 2);
        assert_false (Granite.Services.Paths.ensure_directory_exists (Granite.Services.Paths.user_data_folder));
        assert_true (Granite.Services.Paths.ensure_directory_exists (File.new_for_path (home + "/new")));
    } catch (Error e) {
        error ("%s", e.message);
    }
}

private void test_command () {
    var command = new Granite.Services.SimpleCommand ("/", "/bin/echo hello");
    var status = -1;
    var changed = "";
    command.done.connect ((code) => status = code);
    command.standard_changed.connect ((text) => changed += text);
    command.run ();
    wait_for (() => status == 0 && changed == "hello\n");
    assert_cmpstr (command.output_str, CompareOperator.EQ, "hello\n");

    var failing = new Granite.Services.SimpleCommand ("/", "/bin/ls /nonexistent-granite");
    var errors = "";
    failing.error_changed.connect ((text) => errors += text);
    failing.run ();
    wait_for (() => "nonexistent-granite" in errors);
}

private void test_system () {
    try {
        var home = DirUtils.make_tmp ("granite-system-XXXXXX");
        var marker = home + "/opened";
        var desktop_file = home + "/notes.desktop";
        FileUtils.set_contents (desktop_file,
            "[Desktop Entry]\nType=Application\nName=Notes\nExec=sh -c 'echo \"$0\" >> %s' %%f\n".printf (marker));
        Granite.Services.System.launch_with_files (File.new_for_path (desktop_file), { File.new_for_path (desktop_file) });
        Granite.Services.System.launch (File.new_for_path (desktop_file));
        Granite.Services.System.launch (File.new_for_path (home + "/missing.desktop"));
        wait_for (() => {
            try {
                string opened;
                FileUtils.get_contents (marker, out opened);
                return desktop_file in opened;
            } catch (FileError e) {
                return false;
            }
        });
        assert_true (Granite.Services.System.execute_command ("true"));
    } catch (Error e) {
        error ("%s", e.message);
    }
}

public class TestSettings : Granite.Services.Settings {
    public string clock_format { get; set; }

    public TestSettings () {
        base ("org.gnome.desktop.interface");
    }

    protected override void verify (string key) {
        if (key == "clock-format" && clock_format != "12h") {
            clock_format = "24h";
        }
    }
}

private void test_settings_object () {
    var schema = new GLib.Settings ("org.gnome.desktop.interface");
    schema.set_string ("clock-format", "12h");
    var settings = new TestSettings ();
    assert_cmpstr (settings.clock_format, CompareOperator.EQ, "12h");

    var changes = 0;
    settings.changed.connect (() => changes++);
    settings.clock_format = "24h";
    assert_cmpstr (schema.get_string ("clock-format"), CompareOperator.EQ, "24h");
    schema.set_string ("clock-format", "12h");
    wait_for (() => settings.clock_format == "12h");
    assert_cmpint (changes, CompareOperator.GE, 2);
}

private Variant scheme (uint32 value) {
    return new Variant.uint32 (value);
}

private void test_color_scheme () {
    var settings = Granite.Settings.get_default ();
    assert_true (settings.prefers_color_scheme == Granite.Settings.ColorScheme.DARK);
    desktop.portal.setting_changed ("org.freedesktop.appearance", "color-scheme", scheme (2));
    wait_for (() => settings.prefers_color_scheme == Granite.Settings.ColorScheme.LIGHT);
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

        var all_contracts = Granite.Services.ContractorProxy.get_all_contracts ();
        assert_cmpint (all_contracts.size, CompareOperator.EQ, 2);
        var mail = all_contracts[0];
        assert_cmpstr (mail.get_display_name (), CompareOperator.EQ, "Send by Mail");
        assert_cmpstr (mail.get_description (), CompareOperator.EQ, "Attach to a message");
        assert_cmpstr (((ThemedIcon) mail.get_icon ()).names[0], CompareOperator.EQ, "mail-send");
        assert_cmpstr (((FileIcon) all_contracts[1].get_icon ()).file.get_path (), CompareOperator.EQ,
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

int main (string[] args) {
    unowned string[] test_args = args;
    if (!init_test (ref test_args)) {
        return 77;
    }

    Test.add_func ("/services/logger", test_logger);
    Test.add_func ("/services/badge/without-application", test_badge_without_application);

    Gtk.Application? app = null;
    if (!Test.subprocess ()) {
        desktop = new FakeDesktop ();
        desktop.portal.put ("org.freedesktop.appearance", "color-scheme", scheme (1));
        desktop.start ();
        app = new Gtk.Application ("org.orbylis.granite.ServicesTest", ApplicationFlags.NON_UNIQUE);
        try {
            app.register ();
        } catch (Error e) {
            error ("%s", e.message);
        }
        GLib.Application.set_default (app);
    }

    Test.add_func ("/services/date-time/formats", test_date_formats);
    Test.add_func ("/services/date-time/relative", test_relative_dates);
    Test.add_func ("/services/date-time/hours", test_hours_away);
    Test.add_func ("/services/color", test_color);
    Test.add_func ("/services/drawing", test_drawing);
    Test.add_func ("/services/paths", test_paths);
    Test.add_func ("/services/command", test_command);
    Test.add_func ("/services/system", test_system);
    Test.add_func ("/services/settings-object", test_settings_object);
    Test.add_func ("/services/color-scheme", test_color_scheme);
    Test.add_func ("/services/history", test_history);
    Test.add_func ("/services/contracts", test_contracts);
    Test.add_func ("/services/badge/launcher", test_launcher_badge);
    return Test.run ();
}
