/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// The tabbed notebook: tabs, their menus, keys, closing and restoring.

using Granite.Widgets;

private class Notebook {
    public DynamicNotebook notebook = new DynamicNotebook ();
    public Tab[] tabs = {};
    public int asked = 0;

    public Notebook (int count = 3) {
        window.resize (1000, 500);
        show (notebook);
        for (int i = 0; i < count; i++) {
            add ("Tab %d".printf (i + 1));
        }
        window.show_all ();
        pass (50);
    }

    public Tab add (string name) {
        var tab = new Tab (name, new ThemedIcon ("text-x-generic"), new Gtk.Label ("Page of " + name));
        tab.restore_data = "data " + name;
        notebook.insert_tab (tab, -1);
        tabs += tab;
        return tab;
    }

    public string order () {
        string[] names = {};
        foreach (var tab in notebook.tabs) {
            names += tab.label;
        }
        return string.joinv (",", names);
    }
}

private Gtk.MenuItem item (Gtk.Menu menu, int index) {
    return (Gtk.MenuItem) menu.get_children ().nth_data (index);
}

/* The "close others", "close to the right", "close", "new window", "duplicate" and "pin" entries of a tab's menu */
private enum Entry {
    CLOSE_OTHERS,
    CLOSE_RIGHT,
    CLOSE,
    NEW_WINDOW,
    DUPLICATE,
    PIN
}

private void test_tabs () {
    var book = new Notebook ();
    var notebook = book.notebook;
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 3);
    assert_cmpuint (notebook.get_children ().length (), CompareOperator.EQ, 3);
    assert_cmpint (notebook.get_tab_position (book.tabs[1]), CompareOperator.EQ, 1);
    assert_true (notebook.get_tab_by_index (2) == book.tabs[2]);
    assert_true (notebook.get_tab_by_widget (book.tabs[0].page) == book.tabs[0]);
    assert_nonnull (notebook.get_nth_page (0));

    Tab? switched = null;
    notebook.tab_switched.connect ((old, tab) => switched = tab);
    notebook.current = book.tabs[2];
    assert_true (notebook.current == book.tabs[2]);
    assert_true (switched == book.tabs[2]);
    notebook.next_page ();
    assert_true (notebook.current == book.tabs[0]);
    notebook.previous_page ();
    assert_true (notebook.current == book.tabs[2]);
    pass (100);
    scroll (book.tabs[2], Gdk.ScrollDirection.UP);
    assert_true (notebook.current == book.tabs[1]);
    scroll (book.tabs[1], Gdk.ScrollDirection.DOWN);
    assert_true (notebook.current == book.tabs[2]);

    notebook.set_tab_position (book.tabs[2], 0);
    assert_cmpstr (book.order (), CompareOperator.EQ, "Tab 3,Tab 1,Tab 2");

    var tab = book.tabs[0];
    tab.label = "Renamed";
    tab.tooltip = "Its tip";
    tab.icon = new ThemedIcon ("folder");
    tab.working = true;
    assert_true (tab.working);
    tab.working = false;
    tab.ellipsize_mode = Pango.EllipsizeMode.START;
    assert_true (tab.ellipsize_mode == Pango.EllipsizeMode.START);
    assert_cmpstr (((ThemedIcon) tab.icon).names[0], CompareOperator.EQ, "folder");
    tab.page = new Gtk.Button.with_label ("another page");
    assert_true (tab.page is Gtk.Button);

    notebook.tab_bar_behavior = DynamicNotebook.TabBarBehavior.NEVER;
    assert_false (notebook.show_tabs);
    notebook.tab_bar_behavior = DynamicNotebook.TabBarBehavior.SINGLE;
    assert_true (notebook.show_tabs);
    notebook.remove_tab (book.tabs[1]);
    notebook.remove_tab (book.tabs[2]);
    assert_false (notebook.show_tabs);
    notebook.tab_bar_behavior = DynamicNotebook.TabBarBehavior.ALWAYS;
    assert_true (notebook.show_tabs);

    notebook.add_button_tooltip = "More";
    assert_cmpstr (notebook.add_button_tooltip, CompareOperator.EQ, "More");
    notebook.add_button_visible = false;
    assert_false (notebook.add_button_visible);
    notebook.group_name = "group";
    assert_cmpstr (notebook.group_name, CompareOperator.EQ, "group");
    notebook.allow_drag = false;
    notebook.allow_new_window = true;
    notebook.max_restorable_tabs = 2;
    assert_cmpint (notebook.max_restorable_tabs, CompareOperator.EQ, 2);
}

private void test_close_and_restore () {
    var book = new Notebook (4);
    var notebook = book.notebook;
    notebook.allow_restoring = true;
    notebook.max_restorable_tabs = 2;
    var dropped = 0;
    foreach (var tab in book.tabs) {
        tab.dropped_callback = () => dropped++;
    }
    var allow = false;
    notebook.close_tab_requested.connect (() => allow);
    book.tabs[0].close ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 4);
    allow = true;
    book.tabs[0].close ();
    book.tabs[1].close ();
    book.tabs[2].close ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 1);
    // Only two are kept: the oldest is let go
    assert_cmpint (dropped, CompareOperator.EQ, 1);

    string[] restored = {};
    notebook.tab_restored.connect ((label, data) => restored += label + "/" + data);
    key (notebook, Gdk.Key.T, Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK);
    assert_cmpstr (restored[0], CompareOperator.EQ, "Tab 3/data Tab 3");

    // The button's menu offers what is left, and forgetting it all
    var buttons = all (notebook, typeof (Gtk.Button));
    Gtk.Button? recent = null;
    for (int i = 0; i < buttons.length; i++) {
        if (((Gtk.Button) buttons[i]).tooltip_text == "Closed Tabs") {
            recent = (Gtk.Button) buttons[i];
        }
    }
    assert_true (recent.sensitive);
    recent.clicked ();
    var menu = (Gtk.Menu) Gtk.Menu.get_for_attach_widget (recent).last ().data;
    item (menu, 0).activate ();
    assert_cmpstr (restored[1], CompareOperator.EQ, "Tab 2/data Tab 2");
    menu.popdown ();
    menu.destroy ();

    book.tabs[3].close ();
    recent.clicked ();
    menu = (Gtk.Menu) Gtk.Menu.get_for_attach_widget (recent).last ().data;
    item (menu, (int) menu.get_children ().length () - 1).activate ();
    assert_false (recent.sensitive);
    assert_cmpint (dropped, CompareOperator.EQ, 2);
    menu.popdown ();
    menu.destroy ();
}

private void test_keys () {
    var book = new Notebook ();
    var notebook = book.notebook;
    var asked = 0;
    notebook.new_tab_requested.connect (() => asked++);
    var control = Gdk.ModifierType.CONTROL_MASK;
    var alt = Gdk.ModifierType.MOD1_MASK;

    assert_true (key (notebook, Gdk.Key.t, control));
    assert_cmpint (asked, CompareOperator.EQ, 1);
    assert_true (key (notebook, Gdk.Key.@2, alt));
    assert_true (notebook.current == book.tabs[1]);
    assert_true (key (notebook, Gdk.Key.@9, alt));
    assert_true (notebook.current == book.tabs[2]);
    assert_true (key (notebook, Gdk.Key.@1, alt));
    assert_true (key (notebook, Gdk.Key.@8, alt));
    assert_true (notebook.current == book.tabs[2]);
    assert_true (key (notebook, Gdk.Key.Page_Up, control));
    assert_true (notebook.current == book.tabs[0]);
    assert_true (key (notebook, Gdk.Key.Page_Down, control));
    assert_true (notebook.current == book.tabs[2]);
    assert_false (key (notebook, Gdk.Key.a, control));

    notebook.tabs_closable = false;
    key (notebook, Gdk.Key.w, control);
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 3);
    book.add ("Fixed");
    notebook.tabs_closable = true;
    assert_true (key (notebook, Gdk.Key.w, control));
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 3);
}

private void test_pointer () {
    var book = new Notebook (4);
    var notebook = book.notebook;
    notebook.allow_restoring = true;
    var asked = 0;
    notebook.new_tab_requested.connect (() => asked++);

    button (notebook, Gdk.EventType.2BUTTON_PRESS, 1);
    assert_cmpint (asked, CompareOperator.EQ, 1);
    button (notebook, Gdk.EventType.BUTTON_PRESS, 3);
    assert_true (notebook.menu.visible);
    item (notebook.menu, 0).activate ();
    assert_cmpint (asked, CompareOperator.EQ, 2);
    notebook.menu.popdown ();

    // Middle click closes the tab under the pointer, and on the bar brings it back
    var tab = book.tabs[0];
    assert_true (button (tab, Gdk.EventType.BUTTON_PRESS, 2));
    button (tab, Gdk.EventType.BUTTON_RELEASE, 2);
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 4);
    crossing (tab, Gdk.EventType.ENTER_NOTIFY);
    button (tab, Gdk.EventType.BUTTON_RELEASE, 2);
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 3);
    crossing (notebook, Gdk.EventType.LEAVE_NOTIFY);
    var restored = 0;
    notebook.tab_restored.connect (() => restored++);
    button (notebook, Gdk.EventType.BUTTON_PRESS, 2);
    assert_cmpint (restored, CompareOperator.EQ, 1);
    item (notebook.menu, 1).sensitive = true;
    item (notebook.menu, 1).activate ();

    // The close button shows under the pointer
    var second = book.tabs[1];
    notebook.current = book.tabs[3];
    var close = (Gtk.Button) first (second, typeof (Gtk.Button));
    var revealer = (Gtk.Revealer) first (second, typeof (Gtk.Revealer));
    assert_false (revealer.reveal_child);
    crossing (second, Gdk.EventType.ENTER_NOTIFY);
    assert_true (revealer.reveal_child);
    pass (500);
    crossing (close, Gdk.EventType.ENTER_NOTIFY);
    crossing (close, Gdk.EventType.LEAVE_NOTIFY);
    crossing (second, Gdk.EventType.LEAVE_NOTIFY);
    assert_false (revealer.reveal_child);
    close.clicked ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 2);
    crossing (book.tabs[2].page.get_parent (), Gdk.EventType.ENTER_NOTIFY);

    // Shift and middle click closes the rest
    crossing (book.tabs[2], Gdk.EventType.ENTER_NOTIFY);
    button (book.tabs[2], Gdk.EventType.BUTTON_RELEASE, 2, 1, 1, Gdk.ModifierType.SHIFT_MASK);
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 1);
}

private void test_menu () {
    var book = new Notebook (5);
    var notebook = book.notebook;
    notebook.allow_duplication = true;
    notebook.allow_pinning = true;
    notebook.allow_new_window = true;
    var duplicated = 0;
    var moved = 0;
    notebook.tab_duplicated.connect (() => duplicated++);
    notebook.tab_moved.connect (() => moved++);
    var tab = book.tabs[2];

    button (tab, Gdk.EventType.BUTTON_PRESS, 3);
    assert_cmpstr (item (tab.menu, Entry.PIN).label, CompareOperator.EQ, "Pin");
    assert_true (item (tab.menu, Entry.CLOSE_RIGHT).sensitive);
    tab.menu.popdown ();
    button (tab, Gdk.EventType.2BUTTON_PRESS, 1);
    item (tab.menu, Entry.DUPLICATE).activate ();
    assert_cmpint (duplicated, CompareOperator.EQ, 2);
    item (tab.menu, Entry.NEW_WINDOW).activate ();
    assert_cmpint (moved, CompareOperator.EQ, 1);

    // A pinned tab moves to the left
    item (tab.menu, Entry.PIN).activate ();
    assert_true (tab.pinned);
    pass (200);
    assert_cmpstr (book.order (), CompareOperator.EQ, "Tab 3,Tab 1,Tab 2,Tab 4,Tab 5");
    notebook.current = tab;
    wait_for (() => tab.get_mapped ());
    button (tab, Gdk.EventType.BUTTON_PRESS, 3);
    assert_cmpstr (item (tab.menu, Entry.PIN).label, CompareOperator.EQ, "Unpin");
    tab.menu.popdown ();
    item (tab.menu, Entry.PIN).activate ();
    assert_false (tab.pinned);
    tab.pinned = true;
    tab.pinnable = false;
    assert_false (tab.pinned);

    item (book.tabs[3].menu, Entry.CLOSE_RIGHT).activate ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 4);
    item (book.tabs[0].menu, Entry.CLOSE).activate ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 3);
    item (book.tabs[1].menu, Entry.CLOSE_OTHERS).activate ();
    assert_cmpint (notebook.n_tabs, CompareOperator.EQ, 1);
}

int main (string[] args) {
    unowned string[] test_args = args;
    if (!init_test (ref test_args)) {
        return 77;
    }

    add_window_case ("dynamic-notebook", "tabs", test_tabs);
    add_window_case ("dynamic-notebook", "close-and-restore", test_close_and_restore);
    add_window_case ("dynamic-notebook", "keys", test_keys);
    add_window_case ("dynamic-notebook", "pointer", test_pointer);
    add_window_case ("dynamic-notebook", "menu", test_menu);
    return Test.run ();
}
