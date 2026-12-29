/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop
 */

// Date and time wording, and the accelerator and colour helpers.

void test_formats () {
    assert_cmpstr (Granite.DateTime.get_default_time_format (), CompareOperator.EQ, "%H:%M");
    assert_cmpstr (Granite.DateTime.get_default_time_format (false, true), CompareOperator.EQ, "%H:%M:%S");
    assert_cmpstr (Granite.DateTime.get_default_time_format (true), CompareOperator.EQ, "%-l:%M %p");
    assert_cmpstr (Granite.DateTime.get_default_time_format (true, true), CompareOperator.EQ, "%-l:%M:%S %p");

    assert_cmpstr (Granite.DateTime.get_default_date_format (true, true, true), CompareOperator.EQ, "%a, %b %e, %Y");
    assert_cmpstr (Granite.DateTime.get_default_date_format (false, true, true), CompareOperator.EQ, "%b %e %Y");
    assert_cmpstr (Granite.DateTime.get_default_date_format (false, false, true), CompareOperator.EQ, "%Y");
    assert_cmpstr (Granite.DateTime.get_default_date_format (false, true, false), CompareOperator.EQ, "%b %e");
    assert_cmpstr (Granite.DateTime.get_default_date_format (true, false, true), CompareOperator.EQ, "%a %Y");
    assert_cmpstr (Granite.DateTime.get_default_date_format (true, false, false), CompareOperator.EQ, "%a");
    assert_cmpstr (Granite.DateTime.get_default_date_format (true, true, false), CompareOperator.EQ, "%a, %b %e");
    assert_cmpstr (Granite.DateTime.get_default_date_format (false, false, false), CompareOperator.EQ, "%b");
}

void test_durations () {
    assert_cmpstr (Granite.DateTime.seconds_to_time (0), CompareOperator.EQ, "00:00");
    assert_cmpstr (Granite.DateTime.seconds_to_time (75), CompareOperator.EQ, "01:15");
    assert_cmpstr (Granite.DateTime.seconds_to_time (-75), CompareOperator.EQ, "-1:15");
    assert_cmpstr (Granite.DateTime.seconds_to_time (3 * 3600 + 5 * 60 + 7), CompareOperator.EQ, "3:05:07");
    assert_cmpstr (Granite.DateTime.seconds_to_time (-3600), CompareOperator.EQ, "-1:00:00");
}

string relative (DateTime when) {
    return Granite.DateTime.get_relative_datetime (when);
}

void test_relative () {
    var now = new DateTime.now_local ();
    assert_cmpstr (relative (new DateTime.from_unix_utc (0)), CompareOperator.EQ, "Never");
    assert_cmpstr (relative (now.add_days (-1)), CompareOperator.EQ, "Yesterday");
    assert_cmpstr (relative (now.add_days (1)), CompareOperator.EQ, "Tomorrow");
    assert_cmpstr (relative (now.add_days (-3)), CompareOperator.EQ, now.add_days (-3).format ("%a"));
    assert_cmpstr (relative (now.add_years (-2)), CompareOperator.EQ, now.add_years (-2).format ("%x"));
    var far = now.add_days (now.get_day_of_year () > 180 ? -40 : 40);
    assert_cmpstr (relative (far), CompareOperator.EQ, far.format ("%b %e"));

    // Only meaningful where the shifted time is still today
    var soon = now.add_seconds (-5);
    if (Granite.DateTime.is_same_day (soon, now)) {
        assert_cmpstr (relative (soon), CompareOperator.EQ, "Now");
    }
    var earlier = now.add_minutes (-5);
    if (Granite.DateTime.is_same_day (earlier, now)) {
        assert_cmpstr (relative (earlier), CompareOperator.EQ, "5m ago");
    }
    var hours = now.add_minutes (-125);
    if (Granite.DateTime.is_same_day (hours, now)) {
        assert_cmpstr (relative (hours), CompareOperator.EQ, "2h ago");
    }
    var shortly = now.add_seconds (10 * 60 + 30);
    if (Granite.DateTime.is_same_day (shortly, now)) {
        assert_cmpstr (relative (shortly), CompareOperator.EQ, "in 10m");
    }
    var later = now.add_minutes (185);
    if (Granite.DateTime.is_same_day (later, now)) {
        assert_cmpstr (relative (later), CompareOperator.EQ, "in 3h");
    }
}

void test_accels () {
    assert_cmpstr (Granite.accel_to_string (null), CompareOperator.EQ, "");
    assert_cmpstr (Granite.accel_to_string ("<Super><Shift><Control><Alt>a"), CompareOperator.EQ, "Super + Shift + Ctrl + Alt + A");
    string[] keys = {
        "Up", "Down", "Left", "Right", "Alt_L", "Alt_R", "backslash", "Control_R", "Control_L", "minus", "plus",
        "equal", "Return", "Shift_L", "Shift_R"
    };
    string[] words = {
        "↑", "↓", "←", "→", "Left Alt", "Right Alt", "\\", "Right Ctrl", "Left Ctrl", "Minus", "Plus", "Equals",
        "Enter", "Left Shift", "Right Shift"
    };
    for (int i = 0; i < keys.length; i++) {
        assert_cmpstr (Granite.accel_to_string (keys[i]), CompareOperator.EQ, words[i]);
    }

    assert_cmpstr (Granite.markup_accel_tooltip (null), CompareOperator.EQ, "");
    assert_cmpstr (Granite.markup_accel_tooltip ({}, "Save"), CompareOperator.EQ, "Save");
    var tooltip = Granite.markup_accel_tooltip ({ "<Control>s", "", "<Control>s", "F2" }, "Save");
    // The same keys are only named once
    assert_cmpstr (tooltip, CompareOperator.EQ, "Save\n" + Granite.TOOLTIP_SECONDARY_TEXT_MARKUP.printf ("Ctrl + S, F2"));
}

void test_contrast () {
    Gdk.RGBA navy = { 0.0f, 0.0f, 0.3f, 1.0f };
    Gdk.RGBA cream = { 1.0f, 0.98f, 0.9f, 1.0f };
    assert_cmpfloat (Granite.contrasting_foreground_color (navy).red, CompareOperator.EQ, 1.0f);
    assert_cmpfloat (Granite.contrasting_foreground_color (cream).red, CompareOperator.EQ, 0.0f);
}

int main (string[] args) {
    Environment.set_variable ("TZ", "UTC", true);
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    Test.add_func ("/granite/datetime/formats", test_formats);
    Test.add_func ("/granite/datetime/durations", test_durations);
    // Accelerator names and the desktop's clock setting both need a display and its schemas
    if (Gtk.init_check ()) {
        Test.add_func ("/granite/datetime/relative", test_relative);
        Test.add_func ("/granite/accels", test_accels);
        Test.add_func ("/granite/contrast", test_contrast);
    }
    return Test.run ();
}
