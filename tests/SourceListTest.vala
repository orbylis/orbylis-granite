/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// The source list: its items, filtering, sorting, editing and pointer handling.

using Granite.Widgets;

private class SortedItem : SourceList.ExpandableItem, SourceListSortable {
    public int moves = 0;

    public SortedItem (string name) {
        base (name);
        user_moved_item.connect (() => moves++);
    }

    public bool allow_dnd_sorting () {
        return true;
    }

    public int compare (SourceList.Item a, SourceList.Item b) {
        return strcmp (a.name, b.name);
    }
}

private class MenuItem : SourceList.Item, SourceListDragSource, SourceListDragDest {
    public Gtk.Menu context = new Gtk.Menu ();

    public MenuItem (string name) {
        base (name);
        context.add (new Gtk.MenuItem.with_label ("Open"));
        context.show_all ();
    }

    public override Gtk.Menu? get_context_menu () {
        return context;
    }

    public bool draggable () {
        return true;
    }

    public void prepare_selection_data (Gtk.SelectionData selection_data) {
    }

    public bool data_drop_possible (Gdk.DragContext context, Gtk.SelectionData data) {
        return false;
    }

    public Gdk.DragAction data_received (Gdk.DragContext context, Gtk.SelectionData data) {
        return Gdk.DragAction.COPY;
    }
}

private class Library {
    public SourceList list = new SourceList ();
    public SourceList.ExpandableItem category = new SourceList.ExpandableItem ("Library");
    public SourceList.ExpandableItem folder = new SourceList.ExpandableItem ("Folder");
    public MenuItem music = new MenuItem ("Music");
    public SourceList.Item video = new SourceList.Item ("Video");
    public SourceList.Item song = new SourceList.Item ("Song");

    public Library () {
        music.badge = "3";
        music.icon = new ThemedIcon ("folder-music");
        music.activatable = new ThemedIcon ("media-eject-symbolic");
        music.activatable_tooltip = "Eject";
        video.markup = "<i>Video</i>";
        video.tooltip = "Films";
        folder.add (song);
        category.add (music);
        category.add (video);
        category.add (folder);
        list.root.add (category);
        category.expanded = true;
        show (list);
    }

    public Gtk.TreeView tree {
        get {
            return (Gtk.TreeView) list.get_child ();
        }
    }

    /* Where a row's name is drawn, in the tree's own window */
    public void locate (string name, out double x, out double y) {
        // Rows are measured when the list is idle
        pass (50);
        double found_x = -1;
        double found_y = -1;
        tree.model.foreach ((model, path, iter) => {
            SourceList.Item item;
            model.get (iter, 0, out item);
            if (item.name != name) {
                return false;
            }
            // Cells are laid out as for this row, as when it is drawn
            tree.get_column (0).cell_set_cell_data (model, iter, false, false);
            tree.get_column (0).cell_get_size (null, null, null, null, null);
            Gdk.Rectangle area;
            tree.get_background_area (path, tree.get_column (0), out area);
            found_x = area.x + area.width / 2;
            found_y = area.y + area.height / 2;
            return true;
        });
        assert_true (found_y >= 0);
        x = found_x;
        y = found_y;
    }

    public void click (string name, uint number = 1, Gdk.EventType type = Gdk.EventType.BUTTON_PRESS,
                       double? at_x = null) {
        double x, y;
        locate (name, out x, out y);
        button (tree, type, number, at_x ?? x, y, 0, tree.get_bin_window ());
    }

    public void release (string name, double? at_x = null) {
        double x, y;
        locate (name, out x, out y);
        button (tree, Gdk.EventType.BUTTON_RELEASE, 1, at_x ?? x, y, 0, tree.get_bin_window ());
    }
}

private void test_items () {
    var library = new Library ();
    var list = library.list;
    assert_true (list.has_item (library.song));
    assert_cmpuint (list.get_n_visible_children (library.category), CompareOperator.EQ, 3);
    assert_true (list.get_first_child (library.category) == library.music);
    assert_true (list.get_last_child (library.category) == library.folder);
    assert_true (list.get_next_item (library.music) == library.video);
    assert_true (list.get_previous_item (library.video) == library.music);
    assert_null (list.get_previous_item (library.music));
    assert_null (list.get_next_item (library.folder));
    assert_true (library.song.parent == library.folder);
    assert_cmpuint (library.category.n_children, CompareOperator.EQ, 3);

    assert_true (list.is_item_expanded (library.category));
    assert_false (list.is_item_expanded (library.folder));
    library.folder.expanded = true;
    assert_true (list.is_item_expanded (library.folder));
    library.category.collapse_all ();
    assert_false (list.is_item_expanded (library.category));
    library.category.expand_all ();
    assert_true (list.is_item_expanded (library.folder));
    library.category.collapse_all ();
    library.folder.expand_with_parents ();
    assert_true (list.is_item_expanded (library.folder));

    // Changes to an item show in the tree
    library.music.name = "Audio";
    library.music.badge = "";
    library.music.markup = "<b>Audio</b>";
    library.video.icon = new ThemedIcon ("folder-videos");
    pass (100);
    assert_true (list.scroll_to_item (library.song));
    list.ellipsize_mode = Pango.EllipsizeMode.MIDDLE;
    assert_true (list.ellipsize_mode == Pango.EllipsizeMode.MIDDLE);

    library.folder.remove (library.song);
    assert_false (list.has_item (library.song));
    library.category.clear ();
    assert_cmpuint (list.get_n_visible_children (library.category), CompareOperator.EQ, 0);

    // Removed while its own update was still waiting
    library.category.add (new SourceList.Item ("Late"));
    list.root.remove (library.category);
    pass (100);
    assert_false (list.has_item (library.category));
}

private void test_selection () {
    var library = new Library ();
    var list = library.list;
    SourceList.Item? chosen = null;
    list.item_selected.connect ((item) => chosen = item);

    list.selected = library.song;
    assert_true (chosen == library.song);
    assert_true (list.is_item_expanded (library.folder));
    list.selected = null;
    assert_null (chosen);

    // Categories are not for choosing
    list.selected = library.category;
    pass (50);
    library.video.selectable = false;
    list.selected = library.video;
    assert_false (list.selected == library.video);
    library.video.selectable = true;
    list.selected = library.video;
    library.video.visible = false;
    assert_cmpuint (list.get_n_visible_children (library.category), CompareOperator.EQ, 2);
    library.video.visible = true;

    list.set_filter_func ((item) => item.name != "Music", true);
    assert_cmpuint (list.get_n_visible_children (library.category), CompareOperator.EQ, 2);
    list.set_filter_func (null, true);
    assert_cmpuint (list.get_n_visible_children (library.category), CompareOperator.EQ, 3);
    list.refilter ();
}

private void test_sorting () {
    var list = new SourceList ();
    var sorted = new SortedItem ("Sorted");
    list.root.add (sorted);
    show (list);
    var pear = new SourceList.Item ("pear");
    sorted.add (pear);
    sorted.add (new SourceList.Item ("apple"));
    sorted.expanded = true;
    assert_cmpstr (list.get_first_child (sorted).name, CompareOperator.EQ, "apple");
    assert_true (list.get_last_child (sorted) == pear);

    Gtk.TargetEntry[] targets = { { "text/plain", Gtk.TargetFlags.SAME_WIDGET, 0 } };
    list.enable_drag_source (targets);
    list.enable_drag_dest (targets, Gdk.DragAction.MOVE);
    list.disable_drag_source ();
    list.disable_drag_dest ();
}

private void test_editing () {
    var library = new Library ();
    var list = library.list;
    var item = library.video;
    item.markup = null;
    item.editable = true;
    assert_true (list.start_editing_item (item));
    assert_true (list.editing);
    assert_false (list.start_editing_item (item));
    var entry = (Gtk.Entry) first (library.tree, typeof (Gtk.Entry));
    entry.text = "Films";
    entry.editing_done ();
    assert_cmpstr (item.name, CompareOperator.EQ, "Films");
    list.stop_editing ();
    pass (50);

    list.selected = item;
    key (library.tree, Gdk.Key.F2, 0, Gdk.EventType.KEY_RELEASE);
    assert_true (list.editing);
    list.stop_editing ();
    pass (50);
    assert_false (list.editing);
    assert_cmpstr (item.name, CompareOperator.EQ, "Films");

    item.edited ("   ");
    assert_cmpstr (item.name, CompareOperator.EQ, "Films");
}

/* From a key press, as popping up a menu looks at the event in hand */
private void press_menu_key (Gtk.Widget widget) {
    var handler = window.key_press_event.connect (() => {
        bool opened;
        Signal.emit_by_name (widget, "popup-menu", out opened);
        return true;
    });
    var event = new Gdk.Event (Gdk.EventType.KEY_PRESS);
    widget.get_window ().ref ();
    event.any.window = widget.get_window ();
    event.set_device (widget.get_display ().get_default_seat ().get_keyboard ());
    event.key.keyval = Gdk.Key.Menu;
    Gtk.main_do_event (event);
    window.disconnect (handler);
}

private void test_pointer () {
    var library = new Library ();
    var list = library.list;
    library.click ("Video");
    library.release ("Video");
    assert_true (list.selected == library.video);

    // A category opens and closes from anywhere on its row
    library.click ("Library");
    library.release ("Library");
    assert_false (list.is_item_expanded (library.category));
    library.click ("Library");
    library.release ("Library");
    assert_true (list.is_item_expanded (library.category));

    // A folder opens from its arrow, somewhere to the left of its name
    double x, y;
    library.locate ("Folder", out x, out y);
    for (double at = 1; at < x && !list.is_item_expanded (library.folder); at += 3) {
        library.click ("Folder", 1, Gdk.EventType.BUTTON_PRESS, at);
        library.release ("Folder", at);
    }
    assert_true (list.is_item_expanded (library.folder));

    // A double click on a name starts editing it
    library.video.editable = true;
    for (double at = 1; at < x * 2 && !list.editing; at += 3) {
        library.click ("Video", 1, Gdk.EventType.2BUTTON_PRESS, at);
    }
    assert_true (list.editing);
    list.stop_editing ();

    var activated = 0;
    library.video.activated.connect (() => activated++);
    library.tree.model.foreach ((model, path, iter) => {
        SourceList.Item item;
        model.get (iter, 0, out item);
        if (item != library.video) {
            return false;
        }
        library.tree.row_activated (path, library.tree.get_column (0));
        return true;
    });
    assert_cmpint (activated, CompareOperator.EQ, 1);

    library.click ("Music", 3);
    assert_true (library.music.context.visible);
    library.music.context.popdown ();
    list.selected = library.music;
    // The menu key asks for the menu of what is chosen
    library.tree.grab_focus ();
    press_menu_key (library.tree);
    assert_true (library.music.context.visible);
    library.music.context.popdown ();
    library.music.context.visible = false;
    list.selected = library.video;
    press_menu_key (library.tree);
    assert_false (library.music.context.visible);

    var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, 600, 500);
    window.draw (new Cairo.Context (surface));
}

int main (string[] args) {
    unowned string[] test_args = args;
    if (!init_test (ref test_args)) {
        return 77;
    }

    add_window_case ("source-list", "items", test_items);
    add_window_case ("source-list", "selection", test_selection);
    add_window_case ("source-list", "sorting", test_sorting);
    add_window_case ("source-list", "editing", test_editing);
    add_window_case ("source-list", "pointer", test_pointer);
    return Test.run ();
}
