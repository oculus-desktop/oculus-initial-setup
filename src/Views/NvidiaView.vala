/*
 * Copyright 2025 Oculus Desktop
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * Shown during first-run setup on a Secure Boot machine with hardware that needs one of the bundled drivers (NVIDIA
 * graphics, a Razer keyboard or mouse, the Xbox wireless adapter). Those kernel modules are signed
 * with the Universal Blue module key, which Secure Boot only trusts after a one-time approval at the next restart.
 * The key is queued for approval by /usr/libexec/oculus-nvidia-mok (a root service, early at boot), so this page
 * only has to tell the user what to expect. The password is fixed and public on purpose (it only proves that
 * someone is at the keyboard); keep in sync with oculus-nvidia-mok and oculus-settings-system.
 */
public class Installer.NvidiaView : AbstractInstallerView {
    private const string STATUS_PATH = "/run/oculus/mok-status.json";
    private const string MOK_PASSWORD = "universalblue";

    private static string hardware () {
        string contents = "";
        try {
            FileUtils.get_contents (STATUS_PATH, out contents);
        } catch (Error e) {
            debug ("No Secure Boot status: %s", e.message);
            contents = ""; // A failed read leaves it null
        }

        string[] names = {};
        if ("\"nvidia\"" in contents) {
            names += _("NVIDIA graphics");
        }
        if ("\"razer\"" in contents) {
            names += _("your Razer keyboard or mouse");
        }
        if ("\"xbox-dongle\"" in contents) {
            names += _("the Xbox Wireless Adapter");
        }

        // Empty when only the removal of the earlier Oculus key is queued
        return names.length > 0 ? string.joinv (", ", names) : _("NVIDIA graphics");
    }

    /** True when the key is queued or still needs queueing, so the user has something to do at the next restart. */
    public static bool needed () {
        try {
            string contents;
            FileUtils.get_contents (STATUS_PATH, out contents);
            return "\"pending-reboot\"" in contents || "\"needs-enrollment\"" in contents;
        } catch (Error e) {
            return false;
        }
    }

    construct {
        var image = new Gtk.Image.from_icon_name ("security-high") {
            pixel_size = 128,
            valign = Gtk.Align.END
        };

        title = _("Secure Boot Approval");

        var title_label = new Gtk.Label (title);

        var details_label = new Gtk.Label (
            _("This computer has Secure Boot turned on. A one-time approval is needed after your next restart before you can use: %s.").printf (hardware ())
        ) {
            hexpand = true,
            max_width_chars = 1, // Make Gtk wrap, but not expand the window
            wrap = true,
            xalign = 0
        };
        details_label.add_css_class (Granite.STYLE_CLASS_H3_LABEL);

        var steps_label = new Gtk.Label (
            _("After you restart, a blue screen appears. Choose “Enroll MOK”, then “Continue”, enter the password below, and choose “Reboot”.")
        ) {
            hexpand = true,
            max_width_chars = 1,
            wrap = true,
            xalign = 0
        };

        var password_label = new Gtk.Label ("<b>%s</b>".printf (MOK_PASSWORD)) {
            use_markup = true,
            selectable = true,
            halign = Gtk.Align.START
        };
        password_label.add_css_class (Granite.STYLE_CLASS_H2_LABEL);

        var skip_label = new Gtk.Label (
            _("You can skip this and approve it later in System Settings. Until then, the computer works, but without the drivers for this hardware.")
        ) {
            hexpand = true,
            max_width_chars = 1,
            wrap = true,
            xalign = 0
        };
        skip_label.add_css_class (Granite.STYLE_CLASS_DIM_LABEL);

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 18) {
            valign = Gtk.Align.CENTER,
            vexpand = true
        };
        box.append (details_label);
        box.append (steps_label);
        box.append (password_label);
        box.append (skip_label);

        title_area.append (image);
        title_area.append (title_label);

        content_area.append (box);

        var back_button = new Gtk.Button.with_label (_("Back")) {
            width_request = 86
        };

        var next_button = new Gtk.Button.with_label (_("Next"));
        next_button.add_css_class (Granite.STYLE_CLASS_SUGGESTED_ACTION);

        action_area.append (back_button);
        action_area.append (next_button);

        back_button.clicked.connect (() => ((Adw.NavigationView) get_parent ()).pop ());
        next_button.clicked.connect (() => next_step ());
    }
}
