/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// GTK takes a color scheme set by the application over the system's for good, so following the system again has to
// leave none set
private void follows_the_system_after_an_override () {
    var gtk_settings = Gtk.Settings.get_default ();
    var style_manager = Granite.StyleManager.get_default ();
    var system = gtk_settings.gtk_interface_color_scheme;

    // GTK reads the stylesheet's dark or light variant when the theme is named
    var named = 0;
    gtk_settings.notify["gtk-theme-name"].connect (() => named++);

    style_manager.color_scheme = DARK;
    assert_cmpint (gtk_settings.gtk_interface_color_scheme, CompareOperator.EQ, Gtk.InterfaceColorScheme.DARK);
    assert_cmpint (named, CompareOperator.EQ, 1);

    style_manager.color_scheme = DEFAULT;
    assert_cmpint (named, CompareOperator.EQ, 2);
    assert_cmpint (gtk_settings.gtk_interface_color_scheme, CompareOperator.EQ, system);
}

public static int main (string[] args) {
    Test.init (ref args);
    Gtk.init ();
    // Granite warns when the portal here has no settings to give it
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR);
    Test.log_set_fatal_handler (() => false);
    Granite.init ();
    Test.add_func ("/style-manager/follows-the-system", follows_the_system_after_an_override);
    return Test.run ();
}
