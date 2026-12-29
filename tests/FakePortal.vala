/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

/* The desktop's settings, as its portal would answer them: without one, Granite looks for an accounts service */
[DBus (name = "org.freedesktop.portal.Settings")]
public class FakePortal : Object {
    public Variant read (string namespace_, string key) throws DBusError, IOError {
        if (key == "color-scheme") {
            return new Variant.variant (new Variant.uint32 (0));
        }
        if (key == "accent-color") {
            return new Variant.variant (new Variant ("(ddd)", 0.0, 0.0, 1.0));
        }

        throw new DBusError.FAILED ("no such setting");
    }
}

/* Served from a thread of its own, as the library calls it synchronously */
void start_portal () {
    var ready = new AsyncQueue<string> ();
    new Thread<void*> ("portal", () => {
        var context = new MainContext ();
        context.push_thread_default ();
        try {
            var connection = new DBusConnection.for_address_sync (
                Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"),
                DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
            connection.register_object ("/org/freedesktop/portal/desktop", new FakePortal ());
            connection.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                  "RequestName", new Variant ("(su)", "org.freedesktop.portal.Desktop", 0), null,
                                  DBusCallFlags.NONE, -1);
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
