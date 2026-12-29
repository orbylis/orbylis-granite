/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// The widgets as an app uses them, and as a person pokes at them.

private void test_accels () {
    assert_cmpstr (Granite.accel_to_string (null), CompareOperator.EQ, "");
    string[,] cases = {
        { "<Super>Up", "⌘ + ↑" }, { "<Control><Shift>Down", "Shift + Ctrl + ↓" }, { "<Alt>Left", "Alt + ←" },
        { "Right", "→" }, { "Alt_L", "Left Alt" }, { "Alt_R", "Right Alt" }, { "backslash", "\\" },
        { "Control_R", "Right Ctrl" }, { "Control_L", "Left Ctrl" }, { "minus", "Minus" }, { "plus", "Plus" },
        { "equal", "Equals" }, { "Return", "Enter" }, { "Shift_L", "Left Shift" }, { "Shift_R", "Right Shift" },
        { "F5", "F5" }
    };
    for (int i = 0; i < cases.length[0]; i++) {
        assert_cmpstr (Granite.accel_to_string (cases[i, 0]), CompareOperator.EQ, cases[i, 1]);
    }

    var secondary = Granite.TOOLTIP_SECONDARY_TEXT_MARKUP;
    assert_cmpstr (Granite.markup_accel_tooltip ({ "<Control>q", "", "<Control>q", "F1" }, "Quit"),
                   CompareOperator.EQ, "Quit\n" + secondary.printf ("Ctrl + Q, F1"));
    assert_cmpstr (Granite.markup_accel_tooltip (null, "Only words"), CompareOperator.EQ, "Only words");

    assert_cmpfloat (Granite.contrasting_foreground_color ({ 0, 0, 0, 1 }).red, CompareOperator.EQ, 1);
    assert_cmpfloat (Granite.contrasting_foreground_color ({ 1, 1, 1, 1 }).red, CompareOperator.EQ, 0);
}

private void test_styling () {
    var label = new Gtk.Label ("styled");
    show (label);
    foreach (var style in new Granite.TextStyle[] { TITLE, H1, H2, H3 }) {
        Granite.Widgets.Utils.apply_text_style_to_label (style, label);
    }
    assert_true (label.get_style_context ().has_class ("h3"));
    assert_nonnull (Granite.Widgets.Utils.set_color_primary (window, { 1, 0, 0, 1 }));
    assert_nonnull (Granite.Widgets.Utils.set_theming (label, "label { color: red; }", "mine",
                                                       Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION));
    assert_true (label.get_style_context ().has_class ("mine"));
    assert_null (Granite.Widgets.Utils.get_css_provider ("label { nonsense"));

    var schema = Granite.Widgets.Utils.get_button_layout_schema ();
    assert_nonnull (schema);
    var settings = new GLib.Settings (schema);
    Granite.CloseButtonPosition position;
    settings.set_string ("button-layout", "close:maximize");
    assert_true (Granite.Widgets.Utils.get_default_close_button_position (out position));
    assert_true (position == Granite.CloseButtonPosition.LEFT);
    settings.set_string ("button-layout", "maximize:close");
    assert_true (Granite.Widgets.Utils.get_default_close_button_position (out position));
    assert_true (position == Granite.CloseButtonPosition.RIGHT);
    settings.set_string ("button-layout", "maximize:minimize");
    assert_false (Granite.Widgets.Utils.get_default_close_button_position (out position));
    settings.set_string ("button-layout", "close");
    assert_false (Granite.Widgets.Utils.get_default_close_button_position (out position));

    var composited = new Granite.Widgets.CompositedWindow ();
    assert_false (composited.decorated);
    assert_true (composited.get_style_context ().has_class ("composited"));
    composited.destroy ();
}

private void test_accel_label () {
    var label = new Granite.AccelLabel ("Save", "<Control><Shift>s");
    show (label);
    assert_nonnull (label_saying (label, "Ctrl"));
    label.label = "Save As";
    label.accel_string = "F12";
    assert_nonnull (label_saying (label, "Save As"));
    assert_nonnull (label_saying (label, "F12"));
    assert_null (label_saying (label, "Ctrl"));

    var app = (Gtk.Application) GLib.Application.get_default ();
    app.set_accels_for_action ("app.quit", { "<Control>q" });
    var quit = new Granite.AccelLabel.from_action_name ("Quit", "app.quit");
    assert_cmpstr (quit.accel_string, CompareOperator.EQ, "<Primary>q");
}

private void test_alert_view () {
    var alert = new Granite.Widgets.AlertView ("Empty", "Nothing yet", "dialog-warning");
    show (alert);
    var revealer = (Gtk.Revealer) first (alert, typeof (Gtk.Revealer));
    var activated = 0;
    alert.action_activated.connect (() => activated++);

    alert.show_action ();
    assert_false (revealer.reveal_child);
    alert.show_action ("Add");
    assert_true (revealer.reveal_child);
    button_saying (alert, "Add").clicked ();
    assert_cmpint (activated, CompareOperator.EQ, 1);
    alert.hide_action ();
    assert_false (revealer.reveal_child);

    alert.title = "Still empty";
    alert.description = "Wait";
    assert_cmpstr (alert.title + alert.description, CompareOperator.EQ, "Still emptyWait");
    var image = first (alert, typeof (Gtk.Image));
    alert.icon_name = "";
    assert_false (image.visible);
    alert.icon_name = "dialog-error";
    assert_true (image.visible);
    assert_cmpstr (alert.icon_name, CompareOperator.EQ, "dialog-error");
}

private void test_async_image () {
    var image = new Granite.AsyncImage (false);
    show (image);
    var done = 0;
    image.set_from_icon_name_async.begin ("image-missing", Gtk.IconSize.DIALOG, null, () => done++);
    wait_for (() => done == 1);
    assert_cmpint (image.size_async, CompareOperator.EQ, 48);
    assert_true (image.surface != null);
    // The second time comes from the cache
    image.set_from_gicon_async.begin (new ThemedIcon ("image-missing"), 48, null, () => done++);
    image.set_from_gicon_async.begin (new ThemedIcon ("image-missing"), 0, null, () => done++);
    wait_for (() => done == 3);

    var missing = false;
    image.set_from_gicon_async.begin (new ThemedIcon ("granite-no-such-icon"), 24, null, (obj, res) => {
        try {
            image.set_from_gicon_async.end (res);
        } catch (Error e) {
            missing = true;
        }
    });
    wait_for (() => missing);

    string path;
    try {
        FileUtils.close (FileUtils.open_tmp ("granite-XXXXXX.png", out path));
        new Gdk.Pixbuf (Gdk.Colorspace.RGB, true, 8, 40, 20).save (path, "png");
    } catch (Error e) {
        error ("%s", e.message);
    }
    var file = File.new_for_path (path);
    image.set_from_gicon_async.begin (new FileIcon (file), 20, null, () => done++);
    wait_for (() => done == 4);
    image.set_from_file_async.begin (File.new_for_path (path + ".none"), 10, 10, true, null, (obj, res) => {
        try {
            image.set_from_file_async.end (res);
            assert_not_reached ();
        } catch (Error e) {
            done++;
        }
    });
    wait_for (() => done == 5);
    FileUtils.remove (path);

    // Loads once it is on screen, and again when the direction turns
    var later = new Granite.AsyncImage.from_icon_name_async ("image-missing", Gtk.IconSize.MENU);
    var eager = new Granite.AsyncImage.from_gicon_async (new ThemedIcon ("image-missing"), 32);
    var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
    window.remove (image);
    box.add (later);
    box.add (eager);
    show (box);
    wait_for (() => later.surface != null && eager.surface != null);
    later.set_direction (Gtk.TextDirection.RTL);
    later.reset_style ();
    pass (100);
}

private void test_avatar () {
    var fallback = new Granite.Widgets.Avatar.with_default_icon (32);
    var plain = new Granite.Widgets.Avatar ();
    var drawn = new Granite.Widgets.Avatar.from_pixbuf (new Gdk.Pixbuf (Gdk.Colorspace.RGB, true, 8, 32, 32));
    var broken = new Granite.Widgets.Avatar.from_file ("/nonexistent/face.png", 24);
    var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
    box.add (fallback);
    box.add (plain);
    box.add (drawn);
    box.add (broken);
    show (box);
    assert_nonnull (fallback.pixbuf);
    assert_nonnull (broken.pixbuf);
    assert_cmpint (drawn.width_request, CompareOperator.EQ, 40);

    var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, 100, 100);
    box.draw (new Cairo.Context (surface));
    Gdk.Screen.get_default ().monitors_changed ();
    drawn.pixbuf = null;
    // GTK 3 makes a request of 0 into 1
    assert_cmpint (drawn.width_request, CompareOperator.EQ, 1);
    drawn.draw (new Cairo.Context (surface));
}

private void test_cell_renderers () {
    var badge = new Granite.Widgets.CellRendererBadge () { text = "12" };
    var expander = new Granite.Widgets.CellRendererExpander () { is_expander = true };
    var label = new Gtk.Label ("host");
    show (label);

    int minimum, natural, height;
    badge.get_preferred_width (label, out minimum, out natural);
    assert_cmpint (natural, CompareOperator.GT, 0);
    badge.get_preferred_height_for_width (label, natural, out height, null);
    assert_cmpint (height, CompareOperator.GT, 0);
    assert_true (badge.get_request_mode () == Gtk.SizeRequestMode.HEIGHT_FOR_WIDTH);
    assert_true (expander.get_request_mode () == Gtk.SizeRequestMode.HEIGHT_FOR_WIDTH);

    var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, 100, 100);
    var context = new Cairo.Context (surface);
    Gdk.Rectangle area = { 0, 0, 60, 30 };
    badge.render (context, label, area, area, 0);
    foreach (var category in new bool[] { false, true }) {
        expander.is_category_expander = category;
        expander.is_expanded = category;
        expander.get_preferred_width (label, out minimum, out natural);
        expander.get_preferred_height_for_width (label, natural, out height, null);
        assert_cmpint (natural, CompareOperator.EQ, expander.get_arrow_size (label) + 2 * (int) expander.xpad);
        expander.render (context, label, area, area, 0);
    }
    expander.is_expander = false;
    expander.render (context, label, area, area, 0);
}

private void test_collapsible_paned () {
    var paned = new Granite.Widgets.CollapsiblePaned (Gtk.Orientation.HORIZONTAL);
    paned.pack1 (new Gtk.Label ("left"), true, true);
    paned.pack2 (new Gtk.Label ("right"), true, true);
    show (paned);
    paned.position = 200;
    pass (50);
    var handle = paned.get_handle_window ();
    uint32 time = 100000;

    // Without a collapse mode a double click is just a click
    button (paned, Gdk.EventType.2BUTTON_PRESS, 1, 1, 1, 0, handle, time);
    assert_cmpint (paned.position, CompareOperator.EQ, 200);

    foreach (var mode in new Granite.CollapseMode[] { Granite.CollapseMode.FIRST, Granite.CollapseMode.LAST }) {
        paned.collapse_mode = mode;
        paned.position = 200;
        pass (50);
        button (paned, Gdk.EventType.BUTTON_PRESS, 1, 1, 1, 0, handle, time);
        assert_true (button (paned, Gdk.EventType.BUTTON_PRESS, 1, 1, 1, 0, handle, time + 1));
        button (paned, Gdk.EventType.2BUTTON_PRESS, 1, 1, 1, 0, handle, time + 2);
        pass (50);
        assert_cmpint (paned.position, CompareOperator.EQ, mode == Granite.CollapseMode.FIRST ? 0 : paned.max_position);
        button (paned, Gdk.EventType.2BUTTON_PRESS, 1, 1, 1, 0, handle, time + 3);
        pass (50);
        assert_cmpint (paned.position, CompareOperator.EQ, 200);
        time += 100000;
    }
}

private void test_date_picker () {
    var picker = new Granite.Widgets.DatePicker ();
    show (picker);
    var changes = 0;
    picker.date_changed.connect (() => changes++);
    picker.date = new DateTime.local (2001, 2, 3, 0, 0, 0);
    assert_cmpstr (picker.text, CompareOperator.EQ, picker.date.format ("%b %e %Y"));
    assert_cmpint (changes, CompareOperator.EQ, 1);

    picker.icon_release (Gtk.EntryIconPosition.SECONDARY, new Gdk.Event (Gdk.EventType.BUTTON_RELEASE));
    Gtk.Calendar? calendar = null;
    foreach (var popover in popovers ()) {
        calendar = (Gtk.Calendar) first (popover, typeof (Gtk.Calendar));
        assert_true (popover.visible);
    }
    calendar.select_day (17);
    assert_cmpint (picker.date.get_day_of_month (), CompareOperator.EQ, 17);

    var named = new Granite.Widgets.DatePicker.with_format ("%Y");
    assert_cmpstr (named.text, CompareOperator.EQ, new DateTime.now_local ().format ("%Y"));
}

/* Popovers hang off the window, not off what they point at */
private Gtk.Popover[] popovers () {
    Gtk.Popover[] found = {};
    var widgets = all (window, typeof (Gtk.Popover));
    for (int i = 0; i < widgets.length; i++) {
        if (widgets[i].visible) {
            found += (Gtk.Popover) widgets[i];
        }
    }
    return found;
}

private void open_time (Granite.Widgets.TimePicker picker) {
    picker.icon_release (Gtk.EntryIconPosition.SECONDARY, new Gdk.Event (Gdk.EventType.BUTTON_RELEASE));
}

/* A grid lists its children in no useful order: the spin buttons are told apart by their ranges */
private Gtk.SpinButton spin (Gtk.Popover popover, bool minutes) {
    var spins = all (popover, typeof (Gtk.SpinButton));
    for (int i = 0; i < spins.length; i++) {
        var found = (Gtk.SpinButton) spins[i];
        if ((found.adjustment.upper == 59) == minutes) {
            return found;
        }
    }
    assert_not_reached ();
}

private DateTime at (int hour, int minute) {
    return new DateTime.local (2026, 1, 2, hour, minute, 0);
}

/* Types into the entry and presses Enter */
private void type_time (Granite.Widgets.TimePicker picker, string text) {
    picker.text = text;
    picker.activate ();
}

private void test_typed_times () {
    var settings = new GLib.Settings ("org.gnome.desktop.interface");
    settings.set_string ("clock-format", "24h");
    var picker = new Granite.Widgets.TimePicker ();
    show (picker);
    picker.time = at (8, 0);
    var changes = 0;
    picker.time_changed.connect (() => changes++);

    string[,] cases = {
        { "19:45", "19:45" }, { "1930", "19:30" }, { "7", "07:00" }, { "3:15 pm", "15:15" }, { "3:15 am", "03:15" },
        { "12 am", "00:00" }, { "12:10 pm", "12:10" }, { "7pm", "19:00" },
        // Nothing to make of these: the last time stays
        { "2561", "19:00" }, { "123456", "19:00" }
    };
    for (int i = 0; i < cases.length[0]; i++) {
        type_time (picker, cases[i, 0]);
        assert_cmpstr (picker.text, CompareOperator.EQ, cases[i, 1]);
    }
    assert_cmpint (changes, CompareOperator.GT, 0);

    scroll (picker, Gdk.ScrollDirection.UP);
    assert_cmpstr (picker.text, CompareOperator.EQ, "19:01");
    scroll (picker, Gdk.ScrollDirection.DOWN);
    assert_cmpstr (picker.text, CompareOperator.EQ, "19:00");
    picker.text = "8";
    focus_out (picker);
    assert_cmpstr (picker.text, CompareOperator.EQ, "08:00");
}

private void test_time_popover () {
    var settings = new GLib.Settings ("org.gnome.desktop.interface");
    settings.set_string ("clock-format", "24h");
    var picker = new Granite.Widgets.TimePicker ();
    show (picker);
    picker.time = at (15, 7);
    open_time (picker);
    var popover = popovers ()[0];
    var hours = spin (popover, false);
    var minutes = spin (popover, true);
    assert_cmpint (hours.get_value_as_int (), CompareOperator.EQ, 15);
    assert_cmpstr (minutes.text, CompareOperator.EQ, "07");
    hours.value = 9;
    minutes.value = 42;
    assert_cmpstr (picker.text, CompareOperator.EQ, "09:42");
}

private void test_twelve_hour_popover () {
    var settings = new GLib.Settings ("org.gnome.desktop.interface");
    settings.set_string ("clock-format", "12h");
    var picker = new Granite.Widgets.TimePicker.with_format ("%H:%M", "%H:%M");
    show (picker);
    picker.time = at (15, 7);
    open_time (picker);
    var popover = popovers ()[0];
    var hours = spin (popover, false);
    var halves = (Granite.Widgets.ModeButton) first (popover, typeof (Granite.Widgets.ModeButton));
    assert_true (halves.visible);
    assert_cmpint (halves.selected, CompareOperator.EQ, 1);
    assert_cmpint (hours.get_value_as_int (), CompareOperator.EQ, 3);

    // Choosing an hour keeps the half of the day
    hours.value = 4;
    assert_cmpstr (picker.text, CompareOperator.EQ, "16:07");
    hours.value = 12;
    assert_cmpstr (picker.text, CompareOperator.EQ, "12:07");
    halves.selected = 0;
    assert_cmpstr (picker.text, CompareOperator.EQ, "00:07");
    hours.value = 11;
    assert_cmpstr (picker.text, CompareOperator.EQ, "11:07");
    hours.value = 12;
    assert_cmpstr (picker.text, CompareOperator.EQ, "00:07");
    halves.selected = 1;
    assert_cmpstr (picker.text, CompareOperator.EQ, "12:07");

    popover.hide ();
    picker.time = at (0, 30);
    open_time (picker);
    assert_cmpint (halves.selected, CompareOperator.EQ, 0);
    assert_cmpint (hours.get_value_as_int (), CompareOperator.EQ, 12);
}

private void test_dialogs () {
    var dialog = new Granite.Dialog ();
    assert_false (dialog.deletable);
    assert_true (dialog.get_style_context ().has_class ("csd"));
    dialog.destroy ();

    var message = new Granite.MessageDialog.with_image_from_icon_name ("Delete?", "For good", "edit-delete");
    assert_cmpstr (message.primary_text + message.secondary_text, CompareOperator.EQ, "Delete?For good");
    assert_cmpstr (((ThemedIcon) message.image_icon).names[0], CompareOperator.EQ, "edit-delete");
    message.badge_icon = new ThemedIcon ("dialog-warning");
    assert_cmpstr (((ThemedIcon) message.badge_icon).names[0], CompareOperator.EQ, "dialog-warning");
    assert_nonnull (message.get_widget_for_response (Gtk.ResponseType.CLOSE));

    var check = new Gtk.CheckButton ();
    message.custom_bin.add (check);
    assert_cmpint (message.secondary_label.margin_bottom, CompareOperator.EQ, 18);
    message.show_error_details ("first failure");
    assert_cmpint (message.custom_bin.margin_top, CompareOperator.EQ, 12);
    message.show_error_details ("disk full");
    var view = (Gtk.TextView) first (message, typeof (Gtk.TextView));
    assert_cmpstr (view.buffer.text, CompareOperator.EQ, "disk full");
    message.custom_bin.remove (check);
    assert_cmpint (message.custom_bin.margin_top, CompareOperator.EQ, 0);
    message.custom_bin.add (check);
    assert_cmpint (message.custom_bin.margin_top, CompareOperator.EQ, 6);
    message.destroy ();

    var cancel = new Granite.MessageDialog ("a", "b", new ThemedIcon ("edit-delete"), Gtk.ButtonsType.CANCEL);
    assert_nonnull (cancel.get_widget_for_response (Gtk.ResponseType.CANCEL));
    cancel.destroy ();
    var none = new Granite.MessageDialog ("a", "b", new ThemedIcon ("edit-delete"), Gtk.ButtonsType.NONE);
    assert_null (none.get_widget_for_response (Gtk.ResponseType.CLOSE));
    none.destroy ();
    // Choices it does not offer only warn
    new Granite.MessageDialog ("a", "b", new ThemedIcon ("edit-delete"), Gtk.ButtonsType.OK).destroy ();
}

private void test_header_label () {
    var header = new Granite.HeaderLabel ("Network");
    assert_true (header.get_style_context ().has_class (Granite.STYLE_CLASS_H4_LABEL));
    assert_true (header.halign == Gtk.Align.START);
}

private void test_hypertext () {
    var view = new Granite.HyperTextView ();
    show (view);
    view.buffer.text = "see https://elementary.io/ or write to someone@example.com today";
    pass (500);

    string[] uris = {};
    view.buffer.tag_table.foreach ((tag) => {
        uris += tag.get_data<string?> ("uri") ?? "";
    });
    assert_true ("https://elementary.io/" in uris);
    assert_true ("mailto:someone@example.com" in uris);

    // Hovering a link explains how to follow it
    Gtk.TextIter iter;
    view.buffer.get_iter_at_offset (out iter, 8);
    Gdk.Rectangle place;
    view.get_iter_location (iter, out place);
    int x, y;
    view.buffer_to_window_coords (Gtk.TextWindowType.WIDGET, place.x + 1, place.y + place.height / 2, out x, out y);
    motion (view, x, y);
    assert_true (view.has_tooltip);
    motion (view, x, y + 300);
    assert_false (view.has_tooltip);

    key (window, Gdk.Key.Control_L);
    view.buffer.place_cursor (view_end (view));
    button (view, Gdk.EventType.BUTTON_RELEASE, 1, x, y);
    key (window, Gdk.Key.Control_L, 0, Gdk.EventType.KEY_RELEASE);
    focus_out (view);

    // Editing a line drops its old links
    view.buffer.text = "nothing to follow";
    pass (500);
    view.buffer = new Gtk.TextBuffer (null);
    view.buffer.text = "http://example.com/x";
    pass (500);
    assert_cmpint (view.buffer.tag_table.get_size (), CompareOperator.EQ, 1);
}

private Gtk.TextIter view_end (Gtk.TextView view) {
    Gtk.TextIter iter;
    view.buffer.get_end_iter (out iter);
    return iter;
}

private void test_mode_button () {
    var modes = new Granite.Widgets.ModeButton ();
    var changed = 0;
    modes.mode_changed.connect (() => changed++);
    assert_cmpint (modes.append_text ("one"), CompareOperator.EQ, 0);
    modes.append_icon ("view-grid-symbolic", Gtk.IconSize.BUTTON);
    modes.append_pixbuf (new Gdk.Pixbuf (Gdk.Colorspace.RGB, true, 8, 8, 8));
    show (modes);
    assert_cmpuint (modes.n_items, CompareOperator.EQ, 3);
    assert_cmpint (modes.selected, CompareOperator.EQ, -1);

    var items = all (modes, typeof (Gtk.ToggleButton));
    ((Gtk.ToggleButton) items[0]).clicked ();
    assert_cmpint (modes.selected, CompareOperator.EQ, 0);
    // The chosen one cannot be clicked away
    ((Gtk.ToggleButton) items[0]).clicked ();
    assert_true (((Gtk.ToggleButton) items[0]).active);
    modes.selected = 0;
    modes.selected = 1;
    assert_false (((Gtk.ToggleButton) items[0]).active);
    assert_cmpint (changed, CompareOperator.EQ, 2);

    // The wheel moves along, passing over hidden ones
    scroll (items[1], Gdk.ScrollDirection.DOWN);
    assert_cmpint (modes.selected, CompareOperator.EQ, 2);
    modes.set_item_visible (1, false);
    scroll (items[2], Gdk.ScrollDirection.UP);
    assert_cmpint (modes.selected, CompareOperator.EQ, 0);
    scroll (items[0], Gdk.ScrollDirection.LEFT);
    assert_cmpint (modes.selected, CompareOperator.EQ, 0);
    scroll (items[0], Gdk.ScrollDirection.SMOOTH);

    modes.selected = -1;
    assert_false (((Gtk.ToggleButton) items[0]).active);
    scroll (items[0], Gdk.ScrollDirection.RIGHT);
    assert_cmpint (modes.selected, CompareOperator.EQ, -1);

    var removed = -1;
    modes.mode_removed.connect ((index) => removed = index);
    modes.remove (1);
    assert_cmpint (removed, CompareOperator.EQ, 1);
    assert_cmpuint (modes.n_items, CompareOperator.EQ, 2);
    modes.clear_children ();
    assert_cmpuint (modes.n_items, CompareOperator.EQ, 0);
}

private void test_mode_switch () {
    var mode = new Granite.ModeSwitch.from_icon_name ("list-add", "list-remove");
    show (mode);
    mode.primary_icon_tooltip_text = "Light";
    mode.secondary_icon_tooltip_text = "Dark";
    var inner = (Gtk.Switch) first (mode, typeof (Gtk.Switch));
    var boxes = all (mode, typeof (Gtk.EventBox));
    mode.active = true;
    assert_true (inner.active);
    var add = 0;
    string name;
    ((Gtk.Image) first (boxes[0], typeof (Gtk.Image))).get ("icon-name", out name);
    if (name != "list-add") {
        add = 1;
    }
    button (boxes[add], Gdk.EventType.BUTTON_RELEASE, 1);
    assert_false (mode.active);
    button (boxes[1 - add], Gdk.EventType.BUTTON_RELEASE, 1);
    assert_true (mode.active);
    inner.active = false;
    assert_false (mode.active);

    // Mirrored in a right-to-left layout
    mode.set_direction (Gtk.TextDirection.RTL);
    mode.active = true;
    assert_false (inner.active);
    inner.active = true;
    assert_false (mode.active);

    var gicons = new Granite.ModeSwitch (new ThemedIcon ("list-add"), new ThemedIcon ("list-remove"));
    assert_nonnull (gicons.primary_icon_gicon);
}

private void test_overlay_bar () {
    var overlay = new Gtk.Overlay ();
    overlay.add (new Gtk.Label ("content"));
    var bar = new Granite.Widgets.OverlayBar (overlay);
    bar.label = "Working";
    show (overlay);
    assert_cmpstr (bar.status, CompareOperator.EQ, "Working");
    bar.status = "Still working";
    assert_cmpstr (bar.label, CompareOperator.EQ, "Still working");
    bar.active = true;
    assert_true (bar.active);

    // It gets out of the pointer's way
    assert_true (bar.halign == Gtk.Align.END);
    crossing (overlay, Gdk.EventType.ENTER_NOTIFY);
    assert_true (bar.halign == Gtk.Align.START);
    crossing (overlay, Gdk.EventType.ENTER_NOTIFY);
    assert_true (bar.halign == Gtk.Align.END);
    overlay.remove (bar);
}

private void test_seek_bar () {
    var seek = new Granite.SeekBar (100);
    show (seek);
    seek.playback_progress = 0.5;
    assert_cmpstr (seek.progression_label.label, CompareOperator.EQ, "00:50");
    assert_cmpstr (seek.duration_label.label, CompareOperator.EQ, "01:40");
    seek.playback_progress = 2;
    assert_cmpfloat (seek.playback_progress, CompareOperator.EQ, 1);
    seek.playback_progress = -1;
    assert_cmpfloat (seek.playback_progress, CompareOperator.EQ, 0);
    seek.playback_duration = -5;
    assert_cmpfloat (seek.playback_duration, CompareOperator.EQ, 0);
    seek.playback_duration = 200;

    button (seek.scale, Gdk.EventType.BUTTON_PRESS, 1);
    assert_true (seek.is_grabbing);
    seek.scale.set_value (0.25);
    motion (seek.scale, 1, 1);
    button (seek.scale, Gdk.EventType.BUTTON_RELEASE, 1);
    assert_false (seek.is_grabbing);
    crossing (seek.scale, Gdk.EventType.ENTER_NOTIFY);
    assert_true (seek.is_hovering);
    crossing (seek.scale, Gdk.EventType.LEAVE_NOTIFY);
    assert_false (seek.is_hovering);

    int minimum, natural;
    seek.get_preferred_width (out minimum, out natural);
    assert_cmpint (natural, CompareOperator.GE, minimum);
    new Granite.SeekBar (10).get_preferred_width (out minimum, out natural);
}

private class Page : Granite.SimpleSettingsPage {
    public Page () {
        Object (activatable: true, description: "Turns it on", header: "Simple", icon_name: "list-add",
                title: "First");
    }
}

private class PlainPage : Granite.SimpleSettingsPage {
    public PlainPage () {
        Object (title: "Second", icon_name: "list-add");
    }
}

private class CustomPage : Granite.SettingsPage {
    public CustomPage () {
        Object (display_widget: new Gtk.Spinner (), status: "Spinning", header: "Other", title: "Third");
    }
}

private void test_settings_pages () {
    var page = new Page ();
    var stack = new Gtk.Stack ();
    stack.add_named (page, "first");
    stack.add_named (new CustomPage (), "third");
    var sidebar = new Granite.SettingsSidebar (stack);
    var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
    box.add (sidebar);
    box.add (stack);
    show (box);

    stack.add_named (new PlainPage (), "second");
    stack.show_all ();
    var list = (Gtk.ListBox) first (sidebar, typeof (Gtk.ListBox));
    assert_cmpuint (list.get_children ().length (), CompareOperator.EQ, 3);
    sidebar.visible_child_name = "Third";
    assert_cmpstr (sidebar.visible_child_name, CompareOperator.EQ, "Third");
    assert_cmpstr (stack.visible_child_name, CompareOperator.EQ, "third");
    list.select_row (list.get_row_at_index (0));
    assert_true (stack.visible_child == page);

    // What the page says shows in its row
    var row = list.get_row_at_index (0);
    page.title = "Renamed";
    page.description = "Changed";
    page.icon_name = "list-remove";
    page.status = "Enabled";
    foreach (var type in new Granite.SettingsPage.StatusType[] { ERROR, OFFLINE, SUCCESS, WARNING }) {
        page.status_type = type;
    }
    assert_nonnull (label_saying (row, "Renamed"));
    assert_nonnull (label_saying (row, "<span font_size='small'>Enabled</span>"));
    assert_nonnull (label_saying (page, "Renamed"));
    assert_nonnull (label_saying (page, "Changed"));
    var images = all (row, typeof (Gtk.Image));
    var shown = "";
    for (int i = 0; i < images.length; i++) {
        shown += ((Gtk.Image) images[i]).icon_name + " ";
    }
    assert_true ("list-remove" in shown && "user-away" in shown);

    assert_false (page.action_area.visible);
    var action = new Gtk.Button.with_label ("Do");
    action.show ();
    page.action_area.add (action);
    assert_true (page.action_area.visible);
    page.action_area.remove (action);
    assert_false (page.action_area.visible);
    assert_nonnull (page.status_switch);
    assert_nonnull (page.content_area);
}

private void test_storage_bar () {
    var bar = new Granite.Widgets.StorageBar.with_total_usage (1000000, 500000);
    show (bar);
    var description = _("%s free out of %s").printf (format_size (500000), format_size (1000000));
    assert_nonnull (label_saying (bar, description));
    bar.update_block_size (Granite.Widgets.StorageBar.ItemDescription.AUDIO, 100000);
    bar.update_block_size (Granite.Widgets.StorageBar.ItemDescription.VIDEO, 100000);
    bar.update_block_size (Granite.Widgets.StorageBar.ItemDescription.APP, 0);
    assert_nonnull (label_saying (bar, description));
    bar.update_block_size (Granite.Widgets.StorageBar.ItemDescription.PHOTO, 600000);
    assert_nonnull (label_saying (bar, _("%s free out of %s").printf (format_size (200000), format_size (1000000))));
    bar.total_usage = 2000000;
    assert_true (bar.total_usage == 1000000);
    bar.storage = 3000000;
    bar.inner_margin_sides = 4;
    assert_cmpint (bar.inner_margin_sides, CompareOperator.EQ, 4);
    pass (100);
    var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, 600, 500);
    window.draw (new Cairo.Context (surface));
    assert_cmpstr (Granite.Widgets.StorageBar.ItemDescription.get_name (OTHER), CompareOperator.EQ, "Files");
    var small = new Granite.Widgets.StorageBar (10);
    assert_true (small.storage == 10);
}

private void test_switch_model_button () {
    var model = new Granite.SwitchModelButton ("Wi-Fi");
    show (model);
    var inner = (Gtk.Switch) first (model, typeof (Gtk.Switch));
    model.description = null;
    model.active = true;
    assert_true (inner.active);
    button (model, Gdk.EventType.BUTTON_RELEASE, 1);
    wait_for (() => !inner.active && !model.active);
    model.description = "Uses the radio";
    model.show_all ();
    var revealer = (Gtk.Revealer) first (model, typeof (Gtk.Revealer));
    model.active = true;
    assert_true (revealer.reveal_child);
    model.description = "Still the radio";
    assert_nonnull (label_saying (model, "Still the radio"));
    model.description = "";
    assert_cmpuint (all (model, typeof (Gtk.Revealer)).length, CompareOperator.EQ, 0);
}

private void test_toast () {
    var overlay = new Gtk.Overlay ();
    overlay.add (new Gtk.Label ("content"));
    var toast = new Granite.Widgets.Toast ("Saved");
    overlay.add_overlay (toast);
    show (overlay);
    var closed = 0;
    var acted = 0;
    toast.closed.connect (() => closed++);
    toast.default_action.connect (() => acted++);

    toast.title = "Sent";
    assert_nonnull (label_saying (toast, "Sent"));
    toast.send_notification ();
    assert_true (toast.reveal_child);
    var event_box = first (toast, typeof (Gtk.EventBox));
    pass (400);
    crossing (event_box, Gdk.EventType.ENTER_NOTIFY);
    crossing (event_box, Gdk.EventType.LEAVE_NOTIFY);
    // It leaves by itself
    wait_for (() => !toast.reveal_child);

    toast.set_default_action ("Undo");
    toast.send_notification ();
    button_saying (toast, "Undo").clicked ();
    assert_cmpint (acted, CompareOperator.EQ, 1);
    assert_false (toast.reveal_child);
    toast.set_default_action (null);
    toast.send_notification ();
    var buttons = all (toast, typeof (Gtk.Button));
    for (int i = 0; i < buttons.length; i++) {
        if (buttons[i].get_style_context ().has_class ("close-button")) {
            ((Gtk.Button) buttons[i]).clicked ();
        }
    }
    assert_cmpint (closed, CompareOperator.EQ, 1);
}

private void test_validated_entry () {
    Regex digits;
    try {
        digits = new Regex ("^[0-9]+$");
    } catch (RegexError e) {
        error ("%s", e.message);
    }
    var entry = new Granite.ValidatedEntry.from_regex (digits);
    entry.min_length = 3;
    entry.text = "12";
    assert_false (entry.is_valid);
    assert_true (entry.get_style_context ().has_class (Gtk.STYLE_CLASS_ERROR));
    entry.text = "123";
    assert_true (entry.is_valid);
    assert_false (entry.get_style_context ().has_class (Gtk.STYLE_CLASS_ERROR));
    entry.text = "abc";
    assert_false (entry.is_valid);
    entry.text = "";
    assert_null (entry.secondary_icon_name);
}

private void test_welcome () {
    var welcome = new Granite.Widgets.Welcome ("Hello", "Pick one");
    var chosen = -1;
    welcome.activated.connect ((index) => chosen = index);
    assert_cmpint (welcome.append ("list-add", "New", "Start one"), CompareOperator.EQ, 0);
    welcome.append_with_pixbuf (new Gdk.Pixbuf (Gdk.Colorspace.RGB, true, 8, 8, 8), "Open", "Find one");
    show (welcome);
    welcome.title = "Hi";
    welcome.subtitle = "Choose";
    assert_cmpstr (welcome.title + welcome.subtitle, CompareOperator.EQ, "HiChoose");

    var open = welcome.get_button_from_index (1);
    open.clicked ();
    assert_cmpint (chosen, CompareOperator.EQ, 1);
    open.title = "Open File";
    open.description = "From disk";
    assert_cmpstr (open.title + open.description, CompareOperator.EQ, "Open FileFrom disk");
    open.icon = new Gtk.Image ();
    open.icon = null;
    assert_null (open.icon);

    welcome.set_item_visible (1, false);
    assert_false (open.visible);
    welcome.set_item_sensitivity (1, false);
    assert_false (open.sensitive);
    welcome.remove_item (0);
    assert_true (welcome.get_button_from_index (0) == open);
    assert_null (welcome.get_button_from_index (5));
}

public class OldApplication : Granite.Application {
    public OldApplication () {
        base ();
    }

    construct {
        application_id = "org.orbylis.granite.OldApplication";
        flags = ApplicationFlags.NON_UNIQUE;
        program_name = "Old";
        exec_name = "old";
        build_version = "1.0";
        build_data_dir = "/usr/share";
    }

    protected override void activate () {
    }
}

private void test_old_application () {
    if (Test.subprocess ()) {
        var app = new OldApplication ();
        assert_cmpint (app.run ({ "old", "--debug" }), CompareOperator.EQ, 0);
        assert_true (Granite.Services.Logger.DisplayLevel == Granite.Services.LogLevel.DEBUG);
        return;
    }

    Test.trap_subprocess (null, 30 * 1000000, 0);
    Test.trap_assert_passed ();
    Test.trap_assert_stdout ("*Old version: 1.0*");
}

int main (string[] args) {
    unowned string[] test_args = args;
    if (!init_test (ref test_args)) {
        return 77;
    }

    if (!Test.subprocess ()) {
        var app = new Gtk.Application ("org.orbylis.granite.WidgetsTest", ApplicationFlags.NON_UNIQUE);
        try {
            app.register ();
        } catch (Error e) {
            error ("%s", e.message);
        }
        GLib.Application.set_default (app);
    }

    Test.add_func ("/widgets/old-application", test_old_application);
    add_window_case ("widgets", "accels", test_accels);
    add_window_case ("widgets", "styling", test_styling);
    add_window_case ("widgets", "accel-label", test_accel_label);
    add_window_case ("widgets", "alert-view", test_alert_view);
    add_window_case ("widgets", "async-image", test_async_image);
    add_window_case ("widgets", "avatar", test_avatar);
    add_window_case ("widgets", "cell-renderers", test_cell_renderers);
    add_window_case ("widgets", "collapsible-paned", test_collapsible_paned);
    add_window_case ("widgets", "date-picker", test_date_picker);
    add_window_case ("widgets", "typed-times", test_typed_times);
    add_window_case ("widgets", "time-popover", test_time_popover);
    add_window_case ("widgets", "twelve-hour-popover", test_twelve_hour_popover);
    add_window_case ("widgets", "dialogs", test_dialogs);
    add_window_case ("widgets", "header-label", test_header_label);
    add_window_case ("widgets", "hypertext", test_hypertext);
    add_window_case ("widgets", "mode-button", test_mode_button);
    add_window_case ("widgets", "mode-switch", test_mode_switch);
    add_window_case ("widgets", "overlay-bar", test_overlay_bar);
    add_window_case ("widgets", "seek-bar", test_seek_bar);
    add_window_case ("widgets", "settings-pages", test_settings_pages);
    add_window_case ("widgets", "storage-bar", test_storage_bar);
    add_window_case ("widgets", "switch-model-button", test_switch_model_button);
    add_window_case ("widgets", "toast", test_toast);
    add_window_case ("widgets", "validated-entry", test_validated_entry);
    add_window_case ("widgets", "welcome", test_welcome);
    return Test.run ();
}
