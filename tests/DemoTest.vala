/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// The demo's pages, driven as a person would.

private Gtk.Window? dialog_other_than (Gtk.Window parent) {
    foreach (var found in Gtk.Window.list_toplevels ()) {
        if (found != parent && found.visible && found is Gtk.Dialog) {
            return found;
        }
    }
    return null;
}

private bool revealed (Gtk.Widget root) {
    return ((Granite.Widgets.Toast) first (root, typeof (Granite.Widgets.Toast))).reveal_child;
}

private void test_dialogs () {
    var page = new DialogsView (window);
    show (page);
    foreach (var opener in new string[] { "Show Dialog", "Show MessageDialog" }) {
        // Cancelling closes without a word; the suggested action also says it did something
        foreach (var suggested in new bool[] { false, true }) {
            button_saying (page, opener).clicked ();
            var dialog = (Gtk.Dialog) dialog_other_than (window);
            assert_true (dialog.transient_for == window);
            dialog.response (suggested ? Gtk.ResponseType.ACCEPT : Gtk.ResponseType.CANCEL);
            assert_null (dialog_other_than (window));
            assert_true (revealed (page) == suggested);
        }
        ((Granite.Widgets.Toast) first (page, typeof (Granite.Widgets.Toast))).reveal_child = false;
    }
}

private void test_toast_page () {
    var page = new ToastView ();
    show (page);
    button_saying (page, "Press Me").clicked ();
    assert_true (revealed (page));
    button_saying (page, "Do Things").clicked ();
    assert_nonnull (label_saying (page, "Did The Thing"));
    assert_nonnull (label_saying (page, "Already did the thing"));
}

private void test_welcome_page () {
    var page = new WelcomeView ();
    show (page);
    // Links open in the browser the person has, here one that only writes the address down
    button_saying (page, "Visit Valadoc").clicked ();
    button_saying (page, "Get Granite Source").clicked ();
    var log = Path.build_filename (Environment.get_variable ("DEMO_TEST_DIR"), "opened");
    wait_for (() => {
        try {
            string opened;
            FileUtils.get_contents (log, out opened);
            return "valadoc.org/granite" in opened && "github.com/elementary/granite" in opened;
        } catch (FileError e) {
            return false;
        }
    });
}

private void test_alert_and_form () {
    var alert = new AlertViewView ();
    var revealer = (Gtk.Revealer) first (alert, typeof (Gtk.Revealer));
    show (alert);
    assert_true (revealer.reveal_child);
    button_saying (alert, "Hide this button").clicked ();
    assert_false (revealer.reveal_child);
    window.remove (alert);

    var form = new FormView ();
    show (form);
    var entry = (Granite.ValidatedEntry) first (form, typeof (Granite.ValidatedEntry));
    var submit = button_saying (form, "Submit");
    entry.text = "Capitals9";
    assert_false (submit.sensitive);
    entry.text = "lowercase9";
    assert_true (submit.sensitive);
}

private void test_modes_and_overlay () {
    var page = new ModeButtonView ();
    show (page);
    var modes = all (page, typeof (Granite.Widgets.ModeButton));
    ((Granite.Widgets.ModeButton) modes[0]).selected = 1;
    button_saying (page, "Clear Selected").clicked ();
    assert_cmpint (((Granite.Widgets.ModeButton) modes[0]).selected, CompareOperator.EQ, -1);
    window.remove (page);

    var overlay = new OverlayBarView ();
    show (overlay);
    var spinner = (Gtk.ToggleButton) button_saying (overlay, "Show Spinner");
    var bar = (Granite.Widgets.OverlayBar) first (overlay, typeof (Granite.Widgets.OverlayBar));
    spinner.active = true;
    assert_true (bar.active);
}

private void test_pickers () {
    var page = new DateTimePickerView ();
    show (page);
    var picker = (Granite.Widgets.DatePicker) first (page, typeof (Granite.Widgets.DatePicker));
    picker.date = new DateTime.local (2001, 2, 3, 0, 0, 0);
    assert_nonnull (label_saying (page, picker.date.format ("%x")));
}

private void test_seek_page () {
    var page = new SeekBarView ();
    show (page);
    var seek = (Granite.SeekBar) first (page, typeof (Granite.SeekBar));
    // It plays by itself
    wait_for (() => seek.playback_progress > 0);
    crossing (seek.scale, Gdk.EventType.ENTER_NOTIFY);
    motion (seek.scale, seek.scale.get_allocated_width () / 2, 2);
    button (seek.scale, Gdk.EventType.BUTTON_PRESS, 1);
    button (seek.scale, Gdk.EventType.BUTTON_RELEASE, 1);
    bool handled;
    Signal.emit_by_name (seek.scale, "change-value", Gtk.ScrollType.JUMP, 0.5, out handled);
    crossing (seek.scale, Gdk.EventType.LEAVE_NOTIFY);
    assert_false (seek.is_hovering);
    // The page's timer outlives it, so the page is kept rather than destroyed under it
    window.remove (page);
    page.ref ();
}

private void test_source_list_page () {
    var page = new SourceListView ();
    show (page);
    var list = (Granite.Widgets.SourceList) first (page, typeof (Granite.Widgets.SourceList));
    var library = (Granite.Widgets.SourceList.ExpandableItem) list.get_first_child (list.root);
    var music = list.get_first_child (library);
    list.selected = music;
    assert_cmpstr (music.badge, CompareOperator.EQ, "");
    assert_nonnull (label_saying (page, "Libraries - Music"));
    list.selected = null;
    assert_nonnull (label_saying (page, "No selected item"));
}

private void test_settings_page () {
    var page = new SettingsView ();
    show (page);
    var first_page = (SimpleSettingsPage) first (page, typeof (SimpleSettingsPage));
    var entries = all (first_page, typeof (Gtk.Entry));
    for (int i = 0; i < entries.length; i++) {
        var entry = (Gtk.Entry) entries[i];
        if ("icon" in entry.placeholder_text) {
            entry.text = "list-add";
        } else if ("title" in entry.placeholder_text) {
            entry.text = "Retitled";
        } else {
            entry.text = "Redescribed";
        }
    }
    assert_cmpstr (first_page.title + first_page.description, CompareOperator.EQ, "RetitledRedescribed");
    first_page.status_switch.active = true;
    assert_cmpstr (first_page.status, CompareOperator.EQ, "Enabled");

    var second = (SettingsPage) first (page, typeof (SettingsPage));
    ((Gtk.Entry) first (second, typeof (Gtk.Entry))).text = "Another";
    assert_cmpstr (second.title, CompareOperator.EQ, "Another");
}

private void test_notebook_page () {
    var page = new DynamicNotebookView ();
    show (page);
    var notebook = (Granite.Widgets.DynamicNotebook) first (page, typeof (Granite.Widgets.DynamicNotebook));
    notebook.new_tab_requested ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 7);
    notebook.get_tab_by_index (0).close ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 6);
    notebook.tab_restored ("Tab 1", "Page 1", null);
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 7);
}

private void test_utils_page () {
    var page = new UtilsView ();
    show (page);
    // The colour chooser runs a loop of its own
    var chose = false;
    Timeout.add (300, () => {
        var dialog = (Gtk.ColorSelectionDialog) dialog_other_than (window);
        unowned Gtk.ColorSelection selection = (Gtk.ColorSelection) dialog.get_color_selection ();
        selection.current_rgba = { 1, 1, 1, 1 };
        chose = true;
        dialog.response (Gtk.ResponseType.OK);
        return Source.REMOVE;
    });
    button_saying (page, "Contrast Demo").clicked ();
    assert_true (chose);
}

private void test_static_pages () {
    var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
    var css = new CSSView (window);
    box.add (new AccelLabelView ());
    box.add (css);
    box.add (new HyperTextViewGrid ());
    box.add (new StorageView ());
    var images = new AsyncImageView ();
    box.add (images);
    var scrolled = new Gtk.ScrolledWindow (null, null);
    scrolled.add (box);
    show (scrolled);
    button_saying (images, "Load Applications Icons").clicked ();
    var color = (Gtk.ColorButton) first (css, typeof (Gtk.ColorButton));
    color.color_set ();
    pass (500);
    assert_nonnull (label_saying (css, "\"h1\" Style Class"));
}

private void test_application_page () {
    var page = new ApplicationView ();
    show (page);
    var switches = all (page, typeof (Gtk.Switch));
    var scale = (Gtk.Scale) first (page, typeof (Gtk.Scale));
    var spin = (Gtk.SpinButton) first (page, typeof (Gtk.SpinButton));
    assert_false (scale.sensitive);
    ((Gtk.Switch) switches[0]).active = true;
    ((Gtk.Switch) switches[1]).active = true;
    assert_true (scale.sensitive);
    assert_true (spin.sensitive);
    scale.set_value (0.5);
    spin.value = 3;
    pass (500);
}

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
    Environment.set_variable ("GTK_USE_PORTAL", "0", true);

    unowned string[] test_args = args;
    if (!init_test (ref test_args)) {
        return 77;
    }
    var app = new Gtk.Application ("org.orbylis.granite.DemoTest", ApplicationFlags.NON_UNIQUE);
    try {
        app.register ();
    } catch (Error e) {
        error ("%s", e.message);
    }
    GLib.Application.set_default (app);

    add_window_case ("demo", "dialogs", test_dialogs);
    add_window_case ("demo", "toast", test_toast_page);
    add_window_case ("demo", "welcome", test_welcome_page);
    add_window_case ("demo", "alert-and-form", test_alert_and_form);
    add_window_case ("demo", "modes-and-overlay", test_modes_and_overlay);
    add_window_case ("demo", "pickers", test_pickers);
    add_window_case ("demo", "seek-bar", test_seek_page);
    add_window_case ("demo", "source-list", test_source_list_page);
    add_window_case ("demo", "settings", test_settings_page);
    add_window_case ("demo", "notebook", test_notebook_page);
    add_window_case ("demo", "utils", test_utils_page);
    add_window_case ("demo", "static-pages", test_static_pages);
    add_window_case ("demo", "application", test_application_page);
    return Test.run ();
}
