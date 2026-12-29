/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

private class Fixture {
    public Gtk.Window window;
    public Gtk.MenuButton start;
    public Gtk.MenuButton end;

    public Fixture (Gtk.Popover? end_popover = null) {
        var menu = new Menu ();
        menu.append ("New Window", "app.new");
        start = new Gtk.MenuButton () { icon_name = "open-menu-symbolic", menu_model = menu };
        end = new Gtk.MenuButton () { icon_name = "open-menu-symbolic" };
        if (end_popover != null) {
            end.popover = end_popover;
        } else {
            end.menu_model = menu;
        }

        var bar = new Gtk.HeaderBar ();
        bar.pack_start (start);
        bar.pack_end (end);
        window = new Gtk.Window () { titlebar = bar, default_width = 500, default_height = 300 };
        window.present ();
        wait ();
    }

    public void wait () {
        var loop = new MainLoop ();
        Timeout.add (150, () => { loop.quit (); return Source.REMOVE; });
        loop.run ();
    }

    public void open (Gtk.MenuButton button) {
        button.popup ();
        wait ();
    }

    public void shut (Gtk.MenuButton button) {
        button.popdown ();
        wait ();
    }
}

private Gtk.CssProvider? colors = null;

private void assert_tab_on_button (Gtk.MenuButton button) {
    var popover = button.popover;
    var popup = (Gdk.Popup) popover.get_surface ();
    Graphene.Rect bounds = {};
    assert_true (button.compute_bounds ((Gtk.Widget) button.root, out bounds));
    double x, y;
    ((Gtk.Native) button.root).get_surface_transform (out x, out y);
    var pad = Granite.JoinedMenus.PAD;
    var width = popover.child.get_width ();
    var at_start = popover.halign == Gtk.Align.START;
    var root_width = ((Gtk.Widget) button.root).get_width ();
    var beside = at_start ? bounds.get_x () : root_width - bounds.get_x () - bounds.get_width ();
    var side = int.min (pad, (int) beside);
    var tab_left = popup.get_position_x () + (at_start ? side : width - side - (int) bounds.get_width ());
    assert_cmpint (tab_left, CompareOperator.EQ, (int) (x + bounds.get_x ()));
    assert_cmpint (popup.get_position_y () + int.min (pad, (int) bounds.get_y ()), CompareOperator.EQ, (int) (y + bounds.get_y ()));
}

private void set_colors (string css) {
    if (colors == null) {
        colors = new Gtk.CssProvider ();
        Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), colors, Gtk.STYLE_PROVIDER_PRIORITY_THEME);
    }

    colors.load_from_string (css);
}

private const string NAMED = "popover.background > arrow, popover.background > contents { box-shadow: 0 3px 6px black; } " +
    "@define-color joined_menu_bg_color white; @define-color joined_menu_border_color gray;";

private void test_menu_joins_at_either_end () {
    set_colors (NAMED);
    var fixture = new Fixture ();

    fixture.open (fixture.end);
    var popover = fixture.end.popover;
    assert_true (popover.has_css_class ("joined"));
    assert_false (popover.has_arrow);
    assert_true (popover.halign == Gtk.Align.END);
    assert_cmpstr (popover.child.get_type ().name (), CompareOperator.EQ, "GraniteJoinedScrolled");
    int x, y;
    popover.get_offset (out x, out y);
    assert_cmpint (x, CompareOperator.GT, 0);
    assert_cmpint (y, CompareOperator.LT, -fixture.end.get_height ());
    assert_tab_on_button (fixture.end);
    fixture.shut (fixture.end);

    // Opening again keeps the one shape
    var shape = popover.child;
    fixture.open (fixture.end);
    assert_true (popover.child == shape);
    fixture.shut (fixture.end);

    fixture.open (fixture.start);
    assert_true (fixture.start.popover.halign == Gtk.Align.START);
    fixture.start.popover.get_offset (out x, out y);
    assert_cmpint (x, CompareOperator.LT, 0);
    assert_tab_on_button (fixture.start);
    fixture.shut (fixture.start);
    fixture.window.destroy ();
}

private void test_custom_popover_keeps_its_content () {
    set_colors (NAMED + "@define-color joined_menu_square transparent;");
    var label = new Gtk.Button.with_label ("Zoom");
    var popover = new Gtk.Popover () { child = label };
    var fixture = new Fixture (popover);

    fixture.open (fixture.end);
    assert_true (popover.child is Granite.JoinedMenus.BinShape);
    assert_true (label.is_ancestor (popover.child));
    assert_cmpint (label.get_width (), CompareOperator.GT, 0);
    fixture.shut (fixture.end);

    // The app can replace its content; the next opening wraps the new one
    var next = new Gtk.Button.with_label ("Other");
    popover.child = next;
    fixture.open (fixture.end);
    assert_true (next.is_ancestor (popover.child));
    fixture.shut (fixture.end);
    fixture.window.destroy ();
}

private void test_left_alone_without_the_colors () {
    set_colors ("");
    var fixture = new Fixture ();
    fixture.open (fixture.end);
    assert_false (fixture.end.popover.has_css_class ("joined"));
    assert_true (fixture.end.popover.has_arrow);
    fixture.shut (fixture.end);

    // And put back when the stylesheet stops naming them
    set_colors (NAMED);
    fixture.open (fixture.end);
    assert_false (fixture.end.popover.has_arrow);
    fixture.shut (fixture.end);
    set_colors ("");
    fixture.open (fixture.end);
    assert_true (fixture.end.popover.has_arrow);
    assert_false (fixture.end.popover.has_css_class ("joined"));
    fixture.shut (fixture.end);
    fixture.window.destroy ();
}

private void test_outline_mirrors () {
    Granite.JoinedMenus.Tab tab = { 28, 28, 34, 6, 12, false };
    Graphene.Rect right, left;
    Granite.JoinedMenus.outline (tab, 200, 150, 6).get_bounds (out right);
    tab.at_start = true;
    Granite.JoinedMenus.outline (tab, 200, 150, 6).get_bounds (out left);
    assert_cmpfloat (right.get_x (), CompareOperator.EQ, left.get_x ());
    assert_cmpfloat (right.get_width (), CompareOperator.EQ, left.get_width ());
    assert_cmpint (Granite.JoinedMenus.tab_left (tab, 200), CompareOperator.EQ, tab.side);
}

public static int main (string[] args) {
    Test.init (ref args);
    Gtk.init ();
    // Xvfb makes GDK warn about its frame timings when a popup is drawn; criticals stay fatal
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    Granite.JoinedMenus.init ();
    Granite.JoinedMenus.init_for_display (Gdk.Display.get_default ());

    Test.add_func ("/joined-menus/menu-at-either-end", test_menu_joins_at_either_end);
    Test.add_func ("/joined-menus/custom-popover", test_custom_popover_keeps_its_content);
    Test.add_func ("/joined-menus/no-colors", test_left_alone_without_the_colors);
    Test.add_func ("/joined-menus/outline", test_outline_mirrors);
    return Test.run ();
}
