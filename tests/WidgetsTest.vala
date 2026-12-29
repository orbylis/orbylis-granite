/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// The widgets through their public API, as an app uses them.

void collect (Gtk.Widget root, Type type, GenericArray<Gtk.Widget> into) {
    if (root.get_type ().is_a (type)) {
        into.add (root);
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        collect (child, type, into);
    }
}

GenericArray<Gtk.Widget> all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, type, found);
    return found;
}

string[] labels (Gtk.Widget root) {
    string[] texts = {};
    var found = all (root, typeof (Gtk.Label));
    foreach (unowned var label in found.data) {
        texts += ((Gtk.Label) label).label;
    }
    return texts;
}

Gtk.Label label_saying (Gtk.Widget root, string text) {
    var found = all (root, typeof (Gtk.Label));
    foreach (unowned var label in found.data) {
        if (((Gtk.Label) label).label == text) {
            return (Gtk.Label) label;
        }
    }
    error ("no label “%s”", text);
}

void test_box_and_bin () {
    var box = new Granite.Box (VERTICAL);
    assert_true (box.has_css_class ("border-spacing-single"));
    box.child_spacing = DOUBLE;
    assert_true (box.has_css_class ("border-spacing-double"));
    assert_false (box.has_css_class ("border-spacing-single"));
    box.child_spacing = NONE;
    assert_false (box.has_css_class ("border-spacing-double"));
    box.child_spacing = HALF;
    assert_true (box.has_css_class ("border-spacing-half"));
    box.child_spacing = LINKED;
    assert_true (box.has_css_class ("linked"));

    var bin = new Granite.Bin ();
    var first = new Gtk.Label ("first");
    var second = new Gtk.Label ("second");
    bin.child = first;
    assert_true (first.parent == bin);
    bin.child = second;
    assert_null (first.parent);
    assert_true (second.parent == bin);
    bin.child = null;
    assert_null (second.parent);
}

void test_header_label () {
    var entry = new Gtk.Entry ();
    var header = new Granite.HeaderLabel ("Network") { mnemonic_widget = entry };
    assert_true (header.has_css_class ("title-4"));
    header.size = H1;
    assert_true (header.has_css_class ("title-1"));
    assert_false (header.has_css_class ("title-4"));
    header.size = H2;
    header.size = H3;
    assert_true (header.has_css_class ("title-3"));
    assert_false (header.has_css_class ("title-2"));
    header.label = "Wi-Fi";
    assert_true (label_saying (header, "Wi-Fi").mnemonic_widget == entry);

    assert_null (header.secondary_text);
    header.secondary_text = "Connected";
    header.secondary_text = "Offline";
    assert_cmpstr (header.secondary_text, CompareOperator.EQ, "Offline");
    header.secondary_text = "";
    assert_null (header.secondary_text);
    assert_cmpint (labels (header).length, CompareOperator.EQ, 1);
}

void test_accel_label () {
    var label = new Granite.AccelLabel ("Save", "<Control><Shift>s");
    assert_cmpstr (string.joinv (",", labels (label)), CompareOperator.EQ, "Save,Shift,Ctrl,S");
    label.label = "Save As";
    label.accel_string = "F12";
    assert_cmpstr (string.joinv (",", labels (label)), CompareOperator.EQ, "Save As,F12");

    var app = (Gtk.Application) GLib.Application.get_default ();
    app.set_accels_for_action ("app.quit", { "<Control>q" });
    var quit = new Granite.AccelLabel.from_action_name ("Quit", "app.quit");
    assert_cmpstr (quit.accel_string, CompareOperator.EQ, "<Control>q");
}

void test_placeholder () {
    var placeholder = new Granite.Placeholder ("No Mail");
    var image = (Gtk.Image) all (placeholder, typeof (Gtk.Image))[0];
    assert_false (image.visible);
    placeholder.description = "Add an account";
    placeholder.icon = new ThemedIcon ("mail-unread");
    assert_true (image.visible);
    assert_true (label_saying (placeholder, "Add an account").visible);
    placeholder.description = "";
    assert_false (label_saying (placeholder, "").visible);

    var clicked = false;
    var button = placeholder.append_button (new ThemedIcon ("list-add"), "New Account", "Sign in");
    button.clicked.connect (() => clicked = true);
    button.clicked ();
    assert_true (clicked);
    assert_true (button.parent.visible);
    label_saying (button, "New Account");
    label_saying (button, "Sign in");
}

void test_message_dialog () {
    var dialog = new Granite.MessageDialog.with_image_from_icon_name ("Delete?", "For good", "edit-delete");
    assert_cmpstr (dialog.primary_text, CompareOperator.EQ, "Delete?");
    assert_cmpstr (dialog.title, CompareOperator.EQ, "Delete?");
    assert_cmpstr (dialog.secondary_text, CompareOperator.EQ, "For good");
    assert_cmpstr (((ThemedIcon) dialog.image_icon).names[0], CompareOperator.EQ, "edit-delete");
    dialog.badge_icon = new ThemedIcon ("dialog-warning");
    assert_cmpstr (((ThemedIcon) dialog.badge_icon).names[0], CompareOperator.EQ, "dialog-warning");
    assert_nonnull (dialog.get_widget_for_response (Gtk.ResponseType.CLOSE));

    dialog.custom_bin.append (new Gtk.CheckButton ());
    dialog.show_error_details ("first failure");
    dialog.show_error_details ("disk full");
    assert_cmpint (all (dialog, typeof (Gtk.Expander)).length, CompareOperator.EQ, 1);
    var expander = (Gtk.Expander) all (dialog, typeof (Gtk.Expander))[0];
    expander.expanded = true;
    label_saying (expander, "disk full");
    dialog.destroy ();

    var cancel = new Granite.MessageDialog ("a", "b", new ThemedIcon ("x"), Gtk.ButtonsType.CANCEL);
    assert_nonnull (cancel.get_widget_for_response (Gtk.ResponseType.CANCEL));
    var extra = (Gtk.Button) cancel.add_button ("Go", 7);
    assert_true (cancel.get_widget_for_response (7) == extra);
    cancel.destroy ();
}

void test_switch_model_button () {
    var button = new Granite.SwitchModelButton ("Night Light");
    var toggle = (Gtk.Switch) all (button, typeof (Gtk.Switch))[0];
    button.active = true;
    assert_true (toggle.active);
    toggle.active = false;
    assert_false (button.active);
    button.text = "Night";
    label_saying (button, "Night");
    button.description = "Warmer colors";
    var revealer = (Gtk.Revealer) all (button, typeof (Gtk.Revealer))[0];
    button.active = true;
    assert_true (revealer.reveal_child);
    button.description = "Cooler colors";
    assert_cmpint (all (button, typeof (Gtk.Revealer)).length, CompareOperator.EQ, 1);
    button.description = null;
    assert_cmpint (all (button, typeof (Gtk.Revealer)).length, CompareOperator.EQ, 0);
    button.description = "";
    button.description = "Back again";
    assert_true (((Gtk.Revealer) all (button, typeof (Gtk.Revealer))[0]).reveal_child);
}

void test_list_item () {
    var item = new Granite.ListItem () { text = "Item" };
    item.description = "";
    assert_cmpint (all (item, typeof (Gtk.Label)).length, CompareOperator.EQ, 1);
    item.description = "First";
    item.description = "Second";
    label_saying (item, "Second");
    assert_cmpint (all (item, typeof (Gtk.Label)).length, CompareOperator.EQ, 2);
    item.description = null;
    item.description = "";
    assert_cmpint (all (item, typeof (Gtk.Label)).length, CompareOperator.EQ, 1);
}

void test_tool_box () {
    var tools = new Granite.ToolBox ();
    var content = new Gtk.Label ("content");
    var top = new Gtk.Button ();
    var bottom = new Gtk.Button ();
    tools.content = content;
    tools.add_top_bar (top);
    tools.add_bottom_bar (bottom);
    assert_true (tools.content == content);
    assert_true (content.parent == tools);
    assert_true (top.parent.has_css_class ("top"));
    assert_true (bottom.parent.has_css_class ("bottom"));
    tools.remove (top);
    tools.remove (bottom);
    tools.remove (content);
    assert_null (top.parent);
    assert_null (bottom.parent);
    assert_null (content.parent);
}

void test_validated_entry () {
    var entry = new Granite.ValidatedEntry () { min_length = 3 };
    entry.text = "ab";
    assert_false (entry.is_valid);
    assert_true (entry.has_css_class ("error"));
    assert_cmpstr (entry.secondary_icon_name, CompareOperator.EQ, "process-error-symbolic");
    entry.text = "abc";
    assert_true (entry.is_valid);
    assert_false (entry.has_css_class ("error"));
    entry.text = "";
    assert_null (entry.secondary_icon_name);

    try {
        var digits = new Granite.ValidatedEntry.from_regex (new Regex ("^[0-9]+$"));
        digits.text = "12a";
        assert_false (digits.is_valid);
        digits.text = "12";
        assert_true (digits.is_valid);
    } catch (RegexError e) {
        error ("%s", e.message);
    }
}

void test_back_button () {
    var back = new Granite.BackButton ("Accounts");
    label_saying (back, "Accounts");
    back.label = "Home";
    label_saying (back, "Home");
    assert_cmpstr (back.action_name, CompareOperator.EQ, "navigation.pop");
    assert_true ("Alt" in back.tooltip_markup);
}

void test_time_picker () {
    var picker = new Granite.TimePicker.with_format ("%I:%M %p", "%H:%M");
    var changed = 0;
    picker.time_changed.connect (() => changed++);
    picker.time = new DateTime.local (2026, 1, 2, 15, 7, 0);
    assert_true (picker.text == "15:07" || picker.text == "03:07 PM");
    assert_cmpint (picker.time.get_hour (), CompareOperator.EQ, 15);
    assert_cmpint (changed, CompareOperator.EQ, 0);
}

Gtk.EventController controller (Gtk.Widget widget, Type type, uint nth = 0) {
    var list = widget.observe_controllers ();
    for (uint i = 0; i < list.get_n_items (); i++) {
        var found = (Gtk.EventController) list.get_item (i);
        if (found.get_type ().is_a (type) && nth-- == 0) {
            return found;
        }
    }
    error ("no %s", type.name ());
}

void pass (uint ms) {
    var loop = new MainLoop ();
    Timeout.add (ms, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

/* A window for the case to fill, closed again afterwards */
Gtk.Window window;

void window_up () {
    window = new Gtk.Window ();
}

void window_down () {
    // GLib also calls this for a case it frees without having run it (-p, a subprocess)
    if (window == null) {
        return;
    }

    window.destroy ();
    window = null;
}

void test_date_picker () {
    var picker = new Granite.DatePicker.with_format ("%Y-%m-%d");
    assert_false (picker.editable);
    picker.date = new DateTime.local (2026, 3, 4, 0, 0, 0);
    assert_cmpstr (picker.text, CompareOperator.EQ, "2026-03-04");

    var popover = (Gtk.Popover) all (picker, typeof (Gtk.Popover))[0];
    var calendar = (Gtk.Calendar) popover.child;
    assert_cmpint (calendar.date.get_day_of_month (), CompareOperator.EQ, 4);
    calendar.select_day (new DateTime.local (2026, 3, 9, 0, 0, 0));
    calendar.day_selected ();
    assert_cmpstr (picker.text, CompareOperator.EQ, "2026-03-09");

    window.child = picker;
    window.present ();
    picker.icon_release (Gtk.EntryIconPosition.SECONDARY);
    assert_true (popover.visible);

    var usual = new Granite.DatePicker ();
    assert_cmpstr (usual.format, CompareOperator.EQ, Granite.DateTime.get_default_date_format (false, true, true));
}

void test_toast () {
    var toast = new Granite.Toast ("Saved");
    window.child = toast;
    window.present ();
    var revealer = (Gtk.Revealer) all (toast, typeof (Gtk.Revealer))[0];
    Granite.Toast.DismissReason[] reasons = {};
    toast.dismissed.connect ((reason) => reasons += reason);
    var closed = 0;
    toast.closed.connect (() => closed++);
    var opened = 0;
    toast.default_action.connect (() => opened++);
    var buttons = all (toast, typeof (Gtk.Button));
    var action = (Gtk.Button) buttons[1];
    var close = (Gtk.Button) buttons[0];
    if (close.icon_name != "window-close-symbolic") {
        action = (Gtk.Button) buttons[0];
        close = (Gtk.Button) buttons[1];
    }

    toast.title = "Saved again";
    label_saying (toast, "Saved again");
    assert_false (action.visible);
    toast.set_default_action ("Undo");
    assert_true (action.visible);
    assert_cmpstr (action.label, CompareOperator.EQ, "Undo");

    toast.send_notification ();
    assert_true (revealer.reveal_child);
    action.clicked ();
    assert_false (revealer.reveal_child);
    assert_cmpint (opened, CompareOperator.EQ, 1);

    toast.send_notification ();
    close.clicked ();
    assert_false (revealer.reveal_child);
    toast.send_notification ();
    toast.withdraw ();
    assert_cmpint (reasons.length, CompareOperator.EQ, 2);
    assert_cmpint (closed, CompareOperator.EQ, 1);
    assert_true (reasons[0] == Granite.Toast.DismissReason.CLOSED);
    assert_true (reasons[1] == Granite.Toast.DismissReason.WITHDRAWN);

    // It stays while the pointer is on it, and leaves on its own afterwards
    toast.set_default_action ("");
    assert_false (action.visible);
    toast.send_notification ();
    var motion = (Gtk.EventControllerMotion) controller (toast, typeof (Gtk.EventControllerMotion));
    motion.enter (1, 1);
    pass (2300);
    assert_true (revealer.reveal_child);
    motion.leave ();
    pass (2300);
    assert_false (revealer.reveal_child);
    assert_cmpint (reasons.length, CompareOperator.EQ, 3);
    assert_true (reasons[2] == Granite.Toast.DismissReason.EXPIRED);
}

void test_overlay_bar () {
    var overlay = new Gtk.Overlay ();
    var bar = new Granite.OverlayBar (overlay) { label = "Copying" };
    assert_true (bar.parent == overlay);
    label_saying (bar, "Copying");
    var revealer = (Gtk.Revealer) all (bar, typeof (Gtk.Revealer))[0];
    assert_false (revealer.reveal_child);
    bar.active = true;
    assert_true (revealer.reveal_child);

    // It gets out of the pointer's way
    var motion = (Gtk.EventControllerMotion) controller (bar, typeof (Gtk.EventControllerMotion));
    assert_true (bar.halign == Gtk.Align.END);
    motion.enter (1, 1);
    assert_true (bar.halign == Gtk.Align.START);
    motion.enter (1, 1);
    assert_true (bar.halign == Gtk.Align.END);
}

void test_mode_switch () {
    var modes = new Granite.ModeSwitch.from_icon_name ("day", "night");
    var toggle = (Gtk.Switch) all (modes, typeof (Gtk.Switch))[0];
    // The switch has images of its own
    var images = new GenericArray<Gtk.Widget> ();
    images.add (modes.get_first_child ());
    images.add (modes.get_last_child ());
    assert_cmpstr (((Gtk.Image) images[0]).icon_name, CompareOperator.EQ, "day");
    modes.primary_icon_tooltip_text = "Light";
    assert_cmpstr (images[0].tooltip_text, CompareOperator.EQ, "Light");

    toggle.active = true;
    assert_true (modes.active);
    modes.active = false;
    assert_false (toggle.active);
    var night = (Gtk.GestureClick) controller (images[1], typeof (Gtk.GestureClick));
    night.released (1, 0, 0);
    assert_true (modes.active);
    assert_true (toggle.active);
    var day = (Gtk.GestureClick) controller (images[0], typeof (Gtk.GestureClick));
    day.released (1, 0, 0);
    assert_false (modes.active);

    // Mirrored for right-to-left
    modes.set_direction (Gtk.TextDirection.RTL);
    modes.active = true;
    assert_false (toggle.active);
    toggle.active = true;
    assert_false (modes.active);

    var icons = new Granite.ModeSwitch (new ThemedIcon ("a"), new ThemedIcon ("b"));
    assert_cmpstr (((ThemedIcon) icons.secondary_icon_gicon).names[0], CompareOperator.EQ, "b");
}

/* The settings pages an app subclasses, as Switchboard plugs do */
class NetworkPage : Granite.SimpleSettingsPage {
    public NetworkPage () {
        Object (
            activatable: true,
            description: "Addresses",
            header: "Hardware",
            icon_name: "network-wired",
            status: "Connected",
            status_type: Granite.SettingsPage.StatusType.SUCCESS,
            title: "Network"
        );
    }
}

class PlainPage : Granite.SimpleSettingsPage {
    public PlainPage () {
        Object (display_widget: new Gtk.Label ("P"), title: "Plain");
    }
}

string[] icon_names (Gtk.Widget root) {
    string[] names = {};
    var found = all (root, typeof (Gtk.Image));
    foreach (unowned var image in found.data) {
        if (((Gtk.Image) image).icon_name != null) {
            names += ((Gtk.Image) image).icon_name;
        }
    }
    return names;
}

void test_settings_pages () {
    var page = new NetworkPage ();
    assert_nonnull (page.status_switch);
    assert_cmpstr (page.title, CompareOperator.EQ, "Network");
    assert_cmpstr (page.icon_name, CompareOperator.EQ, "network-wired");
    assert_cmpstr (page.description, CompareOperator.EQ, "Addresses");
    label_saying (page, "Addresses");

    page.title = "Wired";
    label_saying (page, "Wired");
    page.description = "Routes";
    label_saying (page, "Routes");
    page.icon_name = "network-wireless";
    assert_true ("network-wireless" in icon_names (page));

    var child = new Gtk.Label ("replaced");
    page.child = child;
    assert_true (child.is_ancestor (page));

    var plain = new PlainPage ();
    assert_null (plain.status_switch);
}

void test_settings_sidebar () {
    var stack = new Gtk.Stack ();
    var network = new NetworkPage ();
    var plain = new PlainPage ();
    stack.add_named (network, "Network");
    stack.add_named (plain, "Plain");
    var sidebar = new Granite.SettingsSidebar (stack);
    window.child = sidebar;
    window.present ();
    var list = (Gtk.ListBox) all (sidebar, typeof (Gtk.ListBox))[0];

    // Each page has a row, with what it says about itself
    label_saying (list, "Hardware");
    label_saying (list, "Connected");
    label_saying (list, "P");
    assert_true ("emblem-enabled" in icon_names (list));

    network.status = "Cable unplugged";
    label_saying (list, "Cable unplugged");
    network.title = "Ethernet";
    label_saying (list, "Ethernet");
    network.icon_name = "network-offline";
    assert_true ("network-offline" in icon_names (list));
    network.status_type = ERROR;
    assert_true ("emblem-error" in icon_names (list));
    network.status_type = OFFLINE;
    assert_true ("emblem-disabled" in icon_names (list));
    network.status_type = WARNING;
    assert_true ("emblem-warning" in icon_names (list));
    network.status_type = NONE;
    assert_false ("emblem-warning" in icon_names (list));

    // Choosing a row shows its page, and naming a page chooses its row
    list.select_row (list.get_row_at_index (1));
    assert_true (stack.visible_child == plain);
    assert_cmpstr (sidebar.visible_child_name, CompareOperator.EQ, "Plain");
    sidebar.visible_child_name = "Ethernet";
    assert_true (stack.visible_child == network);
}

void test_color_primary () {
    Gdk.RGBA red = { 1.0f, 0.0f, 0.0f, 1.0f };
    var provider = Granite.Widgets.Utils.set_color_primary (window, red);
    assert_nonnull (provider);
    assert_true ("color_primary" in provider.to_string ());
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), provider);
}

/* The addresses marked on the text, in the order they appear */
string[] links (Gtk.TextBuffer buffer) {
    string[] found = {};
    Gtk.TextIter at;
    buffer.get_start_iter (out at);
    do {
        foreach (var tag in at.get_tags ()) {
            var uri = tag.get_data<string?> ("uri");
            if (uri != null && !(uri in found)) {
                found += uri;
            }
        }
    } while (at.forward_char ());
    return found;
}

void test_hyper_text_view () {
    var view = new Granite.HyperTextView ();
    view.buffer.text = "See https://elementary.io/docs or write to ünï team@elementary.io today";
    pass (500);
    var found = links (view.buffer);
    assert_cmpint (found.length, CompareOperator.EQ, 2);
    assert_true ("https://elementary.io/docs" in found);
    assert_true ("mailto:team@elementary.io" in found);

    // Edited text is looked at again
    view.buffer.text = "Now only mailto:help@example.org here";
    pass (500);
    found = links (view.buffer);
    assert_cmpint (found.length, CompareOperator.EQ, 1);
    assert_cmpstr (found[0], CompareOperator.EQ, "mailto:help@example.org");

    var replaced = new Gtk.TextBuffer (null);
    view.buffer = replaced;
    replaced.text = "https://example.org/new";
    pass (500);
    assert_cmpstr (links (replaced)[0], CompareOperator.EQ, "https://example.org/new");
}

// Never released: its watcher ends the daemon with this process
private TestDBus bus_daemon;

int main (string[] args) {
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return 77;
    }
    // A bus and a portal of its own, so that nothing depends on the desktop the test runs on. The bus starts before
    // GTK, and clears the display
    var display = Environment.get_variable ("DISPLAY");
    var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
    bus_daemon = new TestDBus (TestDBusFlags.NONE);
    bus_daemon.up ();
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }
    if (wayland != null) {
        Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
    }
    start_portal ();
    if (!Gtk.init_check ()) {
        return 77;
    }
    Granite.init ();
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    var app = new Gtk.Application ("org.orbylis.granite.Test", ApplicationFlags.NON_UNIQUE);
    try {
        app.register ();
    } catch (Error e) {
        error ("%s", e.message);
    }

    Test.add_func ("/granite/settings-pages", test_settings_pages);
    Test.add_func ("/granite/box-and-bin", test_box_and_bin);
    Test.add_func ("/granite/header-label", test_header_label);
    Test.add_func ("/granite/accel-label", test_accel_label);
    Test.add_func ("/granite/placeholder", test_placeholder);
    Test.add_func ("/granite/message-dialog", test_message_dialog);
    Test.add_func ("/granite/switch-model-button", test_switch_model_button);
    Test.add_func ("/granite/list-item", test_list_item);
    Test.add_func ("/granite/tool-box", test_tool_box);
    Test.add_func ("/granite/validated-entry", test_validated_entry);
    Test.add_func ("/granite/back-button", test_back_button);
    Test.add_func ("/granite/time-picker", test_time_picker);
    Test.add_func ("/granite/overlay-bar", test_overlay_bar);
    Test.add_func ("/granite/mode-switch", test_mode_switch);
    Test.add_func ("/granite/hyper-text-view", test_hyper_text_view);
    var in_window = new TestSuite ("granite");
    in_window.add (new TestCase ("date-picker", window_up, test_date_picker, window_down));
    in_window.add (new TestCase ("toast", window_up, test_toast, window_down));
    in_window.add (new TestCase ("settings-sidebar", window_up, test_settings_sidebar, window_down));
    in_window.add (new TestCase ("color-primary", window_up, test_color_primary, window_down));
    TestSuite.get_root ().add_suite ((owned) in_window);
    return Test.run ();
}
