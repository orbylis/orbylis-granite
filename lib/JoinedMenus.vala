/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// A header bar menu button's popover grows a tab over the button, so the two read as one shape. Granite.init () turns
// this on for every Gtk.MenuButton in a Gtk.HeaderBar; apps change nothing. The colors are the system stylesheet's
// (joined_menu_bg_color and joined_menu_border_color; joined_menu_square for square corners). With a stylesheet that
// does not name them, popovers are left as GTK draws them.
namespace Granite.JoinedMenus {
    internal const int PAD = 12;    // room around the shape for its shadow
    internal const int ENDS = 5;    // space above a menu's first and below its last row
    internal const int RADIUS = 6;
    private const string CSS_CLASS = "joined";

    private const string CSS = """
        popover.joined { padding: 0; backdrop-filter: none; }
        popover.joined > contents {
            background: none;
            border: none;
            box-shadow: none;
            margin: 0;
            padding: 0;
            backdrop-filter: none;
        }
    """;

    private static bool hooked = false;

    internal void init () {
        if (hooked) {
            return;
        }

        hooked = true;
        // Signals have to be registered before they can be looked up
        typeof (Gtk.Widget).class_ref ();
        typeof (Gtk.ToggleButton).class_ref ();
        // The popover has to be restyled before it is first placed: GTK does not take a new shadow into account once
        // it is showing. A menu button opens its popover from its toggle's signal, which this comes ahead of
        Signal.add_emission_hook (Signal.lookup ("toggled", typeof (Gtk.ToggleButton)), 0, on_toggled);
        // For popovers opened by popup () instead
        Signal.add_emission_hook (Signal.lookup ("show", typeof (Gtk.Widget)), 0, on_show);
    }

    internal void init_for_display (Gdk.Display display) {
        var provider = new Gtk.CssProvider ();
        provider.load_from_string (CSS);
        Gtk.StyleContext.add_provider_for_display (display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    }

    private bool on_toggled (SignalInvocationHint hint, Value[] values) {
        var toggle = values[0].get_object () as Gtk.ToggleButton;
        if (toggle != null && toggle.active) {
            var button = toggle.get_parent () as Gtk.MenuButton;
            if (button != null && button.popover != null) {
                update (button.popover);
            }
        }

        return true;
    }

    private bool on_show (SignalInvocationHint hint, Value[] values) {
        var popover = values[0].get_object () as Gtk.Popover;
        if (popover != null) {
            update (popover);
        }

        return true;
    }

    // Where the tab goes: the button's size, how far below the button's top the menu starts, and whether the button is
    // in the header bar's left-hand half
    internal struct Tab {
        public int width;
        public int height;
        public int depth;
        public int top;     // room above the tab
        public int side;    // and beside it, at the end of the popover it is on
        public bool at_start;
    }

    // Libadwaita's header bar is its own widget, found by name so that Granite does not need libadwaita
    private Gtk.Widget? header_bar_of (Gtk.Widget widget) {
        for (var parent = widget.parent; parent != null; parent = parent.parent) {
            if (parent is Gtk.HeaderBar || parent.get_type ().name () == "AdwHeaderBar") {
                return parent;
            }
        }

        return null;
    }

    private bool tab_for (Gtk.MenuButton button, out Tab tab) {
        tab = {};
        var bar = header_bar_of (button);
        Graphene.Rect bounds = {};
        if (bar == null || button.direction != Gtk.ArrowType.DOWN || !button.compute_bounds (bar, out bounds)) {
            return false;
        }

        tab.width = (int) bounds.get_width ();
        tab.height = (int) bounds.get_height ();
        tab.depth = (int) Math.round (bar.get_height () - bounds.get_y ());
        // No higher than the window: a maximized one is at the top of the work area, and a popover reaching above that
        // would be pushed down off its button
        Graphene.Rect in_window = {};
        if (!button.compute_bounds ((Gtk.Widget) button.root, out in_window)) {
            return false;
        }
        tab.top = ((int) Math.floor (in_window.get_y ())).clamp (0, PAD);
        var middle = bounds.get_x () + bounds.get_width () / 2;
        tab.at_start = middle < bar.get_width () / 2;    // the left-hand half, in either text direction
        var beside = tab.at_start
            ? in_window.get_x ()
            : ((Gtk.Widget) button.root).get_width () - in_window.get_x () - in_window.get_width ();
        tab.side = ((int) Math.floor (beside)).clamp (0, PAD);
        return tab.width > 0 && tab.depth > 0;
    }

    private bool color (Gtk.Widget widget, string name, out Gdk.RGBA rgba) {
        return widget.get_style_context ().lookup_color (name, out rgba);
    }

    // What GTK and the app had set on a popover before it was joined
    private class Before : Object {
        public bool has_arrow;
        public Gtk.Align halign;
        public int x;
        public int y;
    }

    internal void update (Gtk.Popover popover) {
        var button = popover.get_parent () as Gtk.MenuButton;
        if (button == null) {
            return;
        }

        Tab tab;
        Gdk.RGBA unused;
        if (!tab_for (button, out tab) || !color (popover, "joined_menu_bg_color", out unused)) {
            restore (popover);
            return;
        }

        var shape = shape_for (popover, button);
        if (shape == null) {
            return;
        }

        if (popover.get_data<Before> ("granite-before") == null) {
            var before = new Before () { has_arrow = popover.has_arrow, halign = popover.halign };
            popover.get_offset (out before.x, out before.y);
            popover.set_data<Before> ("granite-before", before);
        }

        popover.add_css_class (CSS_CLASS);
        popover.has_arrow = false;
        // Widget alignment follows the text direction, so "start" is the right-hand end in right-to-left text
        var rtl = popover.get_direction () == Gtk.TextDirection.RTL;
        popover.halign = tab.at_start != rtl ? Gtk.Align.START : Gtk.Align.END;
        popover.set_offset (tab.at_start ? -tab.side : tab.side, -tab.height - tab.top);
        frame_of (shape).open (shape, tab);
    }

    private void restore (Gtk.Popover popover) {
        var before = popover.get_data<Before> ("granite-before");
        if (before == null) {
            return;
        }

        popover.remove_css_class (CSS_CLASS);
        popover.has_arrow = before.has_arrow;
        popover.halign = before.halign;
        popover.set_offset (before.x, before.y);
        var frame = frame_of (popover.child);
        if (frame != null) {
            frame.close (popover.child);
        }

        popover.steal_data<Before> ("granite-before");
    }

    internal delegate void Background (Gtk.Widget widget, Gtk.Snapshot snapshot);

    // JoinedMenusScrolled.c
    [CCode (cname = "granite_joined_menus_scrolled_new")]
    private extern Gtk.ScrolledWindow scrolled_new (owned Background background);

    // What the shape around a popover's content knows. It is kept on the widget that draws it
    internal class Frame : Object {
        public weak Gtk.MenuButton button;
        // Given margins to make room for the tab and the shadow
        public weak Gtk.Widget content;
        public Tab? tab = null;
        // What the button shows. It is followed while the menu is open: a copy taken while the button is waiting to
        // be redrawn is empty
        private Gtk.WidgetPaintable? icon = null;

        public void paint_on (Gtk.Widget shape, Gtk.Snapshot snapshot) {
            if (tab != null) {
                paint (snapshot, shape, icon, tab);
            }
        }

        public void open (Gtk.Widget shape, Tab tab) {
            this.tab = tab;
            var toggle = button.get_first_child () as Gtk.ToggleButton;
            if (toggle != null && toggle.child != null) {
                icon = new Gtk.WidgetPaintable (toggle.child);
                icon.invalidate_contents.connect (shape.queue_draw);
            }
            set_margins (content, tab);
            shape.queue_draw ();
        }

        public void close (Gtk.Widget shape) {
            tab = null;
            icon = null;
            set_margins (content, null);
            shape.queue_draw ();
        }
    }

    internal Frame? frame_of (Gtk.Widget? shape) {
        return shape != null ? shape.get_data<Frame> ("granite-frame") : null;
    }

    private void keep (Gtk.Widget shape, Frame frame) {
        shape.set_data<Frame> ("granite-frame", frame);

        var click = new Gtk.GestureClick ();
        click.pressed.connect (on_tab_pressed);
        shape.add_controller (click);
    }

    private void on_tab_pressed (Gtk.GestureClick click, int n, double x, double y) {
        var shape = click.widget;
        var frame = frame_of (shape);
        if (frame != null) {
            close_from_tab (shape, frame.button, frame.tab, x, y);
        }
    }

    // The widget that draws the shape: the popover's child, put there on the first opening
    private Gtk.Widget? shape_for (Gtk.Popover popover, Gtk.MenuButton button) {
        // Held here while it moves
        Gtk.Widget? child = popover.child;
        if (child == null) {
            return null;
        }

        if (frame_of (child) != null) {
            return child;
        }

        var frame = new Frame ();
        frame.button = button;
        Gtk.Widget shape;
        if (popover is Gtk.PopoverMenu) {
            // A menu popover looks for a scrolled window, its viewport and its pages, so the replacement is a scrolled
            // window that takes the pages over
            var scrolled = child as Gtk.ScrolledWindow;
            var viewport = scrolled != null ? scrolled.child as Gtk.Viewport : null;
            Gtk.Widget? pages = viewport != null ? viewport.child : null;
            if (pages == null) {
                return null;
            }

            viewport.child = null;
            var replacement = scrolled_new (frame.paint_on);
            var holder = new Gtk.Viewport (null, null) { child = pages };
            replacement.child = holder;
            frame.content = holder;
            shape = replacement;
        } else {
            popover.child = null;
            var bin = new BinShape (child);
            frame.content = bin.content;
            shape = bin;
        }

        keep (shape, frame);
        popover.child = shape;
        return shape;
    }

    private void set_margins (Gtk.Widget content, Tab? tab) {
        var left = tab != null ? (tab.at_start ? tab.side : PAD) : 0;
        var right = tab != null ? (tab.at_start ? PAD : tab.side) : 0;
        var rtl = content.get_direction () == Gtk.TextDirection.RTL;
        content.margin_start = rtl ? right : left;
        content.margin_end = rtl ? left : right;
        content.margin_top = tab != null ? tab.top + tab.depth + ENDS : 0;
        content.margin_bottom = tab != null ? PAD + ENDS : 0;
        content.width_request = tab != null ? tab.width + 4 * RADIUS : -1;
    }

    // Pressing the tab closes the menu, as pressing the button under it did. So does pressing the clear room beside
    // it, which is over the header bar but part of the popover, so the press would otherwise go nowhere
    private void close_from_tab (Gtk.Widget shape, Gtk.MenuButton button, Tab? tab, double x, double y) {
        if (tab != null && y < tab.top + tab.depth) {
            button.popdown ();
        }
    }

    internal int tab_left (Tab tab, int width) {
        return tab.at_start ? tab.side : width - tab.side - tab.width;
    }

    internal Gsk.Path outline (Tab tab, int width, int height, int radius) {
        // Drawn with the tab on the right, and mirrored for a button at the other end
        bool mirrored = tab.at_start;
        float r = radius;
        float o = 0.5f;    // strokes sit on pixel centers
        float left = PAD + o, right = width - tab.side - o, top = tab.top + o;
        float body = tab.top + tab.depth + o, bottom = height - PAD - o;
        float side = width - tab.side - tab.width + o;

        var builder = new Gsk.PathBuilder ();
        builder.move_to (mirrored ? width - side : side, top + r);
        arc (builder, mirrored, width, r, side + r, top, true);
        line (builder, mirrored, width, right - r, top);
        arc (builder, mirrored, width, r, right, top + r, true);
        line (builder, mirrored, width, right, bottom - r);
        arc (builder, mirrored, width, r, right - r, bottom, true);
        line (builder, mirrored, width, left + r, bottom);
        arc (builder, mirrored, width, r, left, bottom - r, true);
        line (builder, mirrored, width, left, body + r);
        arc (builder, mirrored, width, r, left + r, body, true);
        line (builder, mirrored, width, side - r, body);
        // The inward curve where the tab meets the menu
        arc (builder, mirrored, width, r, side, body - r, false);
        builder.close ();
        return builder.to_path ();
    }

    private void line (Gsk.PathBuilder builder, bool mirrored, int width, float x, float y) {
        builder.line_to (mirrored ? width - x : x, y);
    }

    private void arc (Gsk.PathBuilder builder, bool mirrored, int width, float r, float x, float y, bool clockwise) {
        if (r > 0) {
            builder.svg_arc_to (r, r, 0, false, clockwise != mirrored, mirrored ? width - x : x, y);
        } else {
            line (builder, mirrored, width, x, y);
        }
    }

    private void paint (Gtk.Snapshot snapshot, Gtk.Widget shape, Gtk.WidgetPaintable? icon, Tab tab) {
        Gdk.RGBA fill, edge, square;
        if (!color (shape, "joined_menu_bg_color", out fill)) {
            return;
        }

        if (!color (shape, "joined_menu_border_color", out edge)) {
            edge = { 0, 0, 0, 0.2f };
        }

        var radius = color (shape, "joined_menu_square", out square) ? 0 : RADIUS;
        int width = shape.get_width (), height = shape.get_height ();
        var path = outline (tab, width, height, radius);

        Gsk.Shadow shadow = { { 0, 0, 0, radius > 0 ? 0.28f : 0.12f }, 0, 2, 8 };
        snapshot.push_shadow ({ shadow });
        snapshot.append_fill (path, Gsk.FillRule.WINDING, fill);
        snapshot.pop ();
        snapshot.append_stroke (path, new Gsk.Stroke (1), edge);

        var left = tab_left (tab, width);
        Gdk.RGBA separator = { edge.red, edge.green, edge.blue, edge.alpha * 0.7f };
        Graphene.Rect line_rect = {};
        line_rect.init (left + 6, tab.top + tab.depth, tab.width - 12, 1);
        snapshot.append_color (separator, line_rect);

        // The button lies under the popover, so what it shows is drawn again on the tab
        if (icon != null) {
            int w = icon.get_intrinsic_width (), h = icon.get_intrinsic_height ();
            Graphene.Point origin = {};
            origin.init (left + (tab.width - w) / 2, tab.top + (tab.height - h) / 2);
            snapshot.save ();
            snapshot.translate (origin);
            icon.snapshot (snapshot, w, h);
            snapshot.restore ();
        }
    }

    // Around the content of a popover the app filled itself
    internal class BinShape : Gtk.Widget {
        public Gtk.Box content;

        public BinShape (Gtk.Widget app_child) {
            layout_manager = new Gtk.BinLayout ();
            content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            content.append (app_child);
            content.set_parent (this);
        }

        public override void snapshot (Gtk.Snapshot snapshot) {
            var frame = frame_of (this);
            if (frame != null) {
                frame.paint_on (this, snapshot);
            }

            base.snapshot (snapshot);
        }

        public override void dispose () {
            if (content != null) {
                content.unparent ();
                content = null;
            }

            base.dispose ();
        }
    }
}
