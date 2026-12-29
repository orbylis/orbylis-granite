/*
 * Copyright 2024 elementary, Inc. (https://elementary.io)
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

/**
 * A class for managing the style of the application. This handles switching light and dark mode based
 * based on system preference or application preference (see {@link color_scheme}), etc.
 */
[Version (since = "7.7.0")]
public class Granite.StyleManager : Object {
    private static Gtk.CssProvider? accent_provider = null;
    private static Gtk.CssProvider? base_provider = null;
    private static Gtk.CssProvider? app_provider = null;
    private static HashTable<Gdk.Display, StyleManager>? style_managers_by_displays;

    /**
     * Returns the {@link Granite.StyleManager} that handles the default display
     * as gotten by {@link Gdk.Display.get_default}.
     */
    public static unowned StyleManager get_default () {
        return style_managers_by_displays[Gdk.Display.get_default ()];
    }

    /**
     * Returns the {@link Granite.StyleManager} that handles the given {@link Gdk.Display}.
     */
    public static unowned StyleManager get_for_display (Gdk.Display display) {
        return style_managers_by_displays[display];
    }

    internal static void init_for_display (Gdk.Display display) {
        if (style_managers_by_displays == null) {
            style_managers_by_displays = new HashTable<Gdk.Display, StyleManager> (null, null);
        }

        style_managers_by_displays[display] = new StyleManager (display);
        JoinedMenus.init_for_display (display);
    }

    /**
     * The {@link Gtk.InterfaceColorScheme} requested by the application
     * Uses value from {@link Gtk.Settings.gtk_interface_color_scheme} when set to {@link Gtk.InterfaceColorScheme.DEFAULT}.
     * Default value is {@link Granite.Settings.ColorScheme.NO_PREFERENCE}
     */
    public Gtk.InterfaceColorScheme color_scheme { get; set; default = DEFAULT; }

    /**
     * The {@link Gdk.Display} handled by #this.
     */
    public Gdk.Display display { get; construct; }

    private StyleManager (Gdk.Display display) {
        Object (display: display);
    }

    // Controls are drawn by the system stylesheet, the GTK theme that the rest of the desktop uses. On top of it go only
    // the styles of Granite's own widgets and the CSS variables apps are written against.
    private const string SYSTEM_THEME = "io.elementary.stylesheet.";
    private const string FALLBACK_THEME = SYSTEM_THEME + "blueberry";

    private bool scheme_overridden = false;
    private int drawn_variant = -1;
    private string loaded_resource = "";

    static construct {
        base_provider = new Gtk.CssProvider ();

        unowned GLib.Application? app = Application.get_default ();
        if (app != null) {
            var app_path = app.resource_base_path;
            if (app_path != null) {
                var resource_uri = "resource://" + app_path;
                var file = File.new_for_uri (resource_uri).get_child ("Application.css");

                if (file.query_exists ()) {
                    app_provider = new Gtk.CssProvider ();
                    app_provider.load_from_file (file);
                }
            }
        }
    }

    construct {
        var gtk_settings = Gtk.Settings.get_for_display (display);

        // Granite's styles only work over the system stylesheet. High contrast is left to GTK.
        var theme = gtk_settings.gtk_theme_name;
        if (theme == null || !(theme.has_prefix (SYSTEM_THEME) || theme.has_prefix ("HighContrast"))) {
            gtk_settings.gtk_theme_name = FALLBACK_THEME;
        }

        if (app_provider != null) {
            Gtk.StyleContext.add_provider_for_display (display, app_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
        }

        gtk_settings.notify["gtk-interface-color-scheme"].connect (update_color_scheme);
        notify["color-scheme"].connect (update_color_scheme);
        Granite.Settings.get_default ().notify["accent-color"].connect (update_accent_color);

        gtk_settings.notify["gtk-theme-name"].connect (update_theme);

        update_theme ();
        update_color_scheme ();

        var icon_theme = Gtk.IconTheme.get_for_display (display);
        icon_theme.add_resource_path ("/org/orbylis/granite");
    }

    // Tokyo has its own colors, square corners and a hue of each accent, all set by its stylesheet. Under it Granite's
    // styles go below the theme, so that their variables only fill what the theme leaves out, and no accent is set.
    private bool is_tokyo () {
        var name = Gtk.Settings.get_for_display (display).gtk_theme_name;
        return name != null && name.has_suffix ("-tokyo");
    }

    private void update_theme () {
        Gtk.StyleContext.remove_provider_for_display (display, base_provider);
        Gtk.StyleContext.add_provider_for_display (
            display, base_provider, Gtk.STYLE_PROVIDER_PRIORITY_THEME - (is_tokyo () ? 1 : 0)
        );
        update_accent_color ();
    }

    private void update_color_scheme () {
        var gtk_settings = Gtk.Settings.get_for_display (display);

        // An application's own choice goes into GTK's setting, and is taken out again to follow the system once more
        if (color_scheme != DEFAULT) {
            scheme_overridden = true;
            if (gtk_settings.gtk_interface_color_scheme != color_scheme) {
                gtk_settings.gtk_interface_color_scheme = color_scheme;
            }
        } else if (scheme_overridden) {
            scheme_overridden = false;
            gtk_settings.reset_property ("gtk-interface-color-scheme");
        }

        // GTK reads the dark variant of the system stylesheet when the theme is named, not when the color scheme changes:
        // name it again. (Writing gtk-application-prefer-dark-theme did that too, but GTK 4.20 deprecated it.)
        var dark = gtk_settings.gtk_interface_color_scheme == DARK;
        if ((int) dark != drawn_variant) {
            drawn_variant = (int) dark;
            gtk_settings.notify_property ("gtk-theme-name");
        }

        var resource = "/org/orbylis/granite/%s.css".printf (dark ? "Classic-dark" : "Classic");
        if (resource != loaded_resource) {
            loaded_resource = resource;
            base_provider.load_from_resource (resource);
        }

        if (app_provider != null) {
            app_provider.prefers_color_scheme = dark ? Gtk.InterfaceColorScheme.DARK : Gtk.InterfaceColorScheme.LIGHT;
        }
    }

    private void update_accent_color () {
        if (accent_provider == null) {
            accent_provider = new Gtk.CssProvider ();
        }

        var accent_color = Granite.Settings.get_default ().accent_color.to_string ();

        Gtk.StyleContext.remove_provider_for_display (display, accent_provider);
        if (is_tokyo ()) {
            return;
        }

        accent_provider.load_from_string (
            "@define-color accent_color %s; :root { --accent-color: %s; }".printf (accent_color, accent_color)
        );
        Gtk.StyleContext.add_provider_for_display (display, accent_provider, Gtk.STYLE_PROVIDER_PRIORITY_THEME + 2);
    }
}
