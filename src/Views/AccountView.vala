/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2017-2023 elementary, Inc. (https://elementary.io)
 */

public class Installer.AccountView : AbstractInstallerView {
    private Utils.HostnameInterface? hostname_iface = null;

    private ErrorRevealer confirm_entry_revealer;
    private ErrorRevealer pw_error_revealer;
    private ErrorRevealer username_error_revealer;
    private Gtk.Button finish_button;
    private Gtk.Entry realname_entry;
    private Granite.ValidatedEntry confirm_entry;
    private Granite.ValidatedEntry username_entry;
    private ValidatedEntry pw_entry;
    private Gtk.LevelBar pw_levelbar;
    private Granite.ValidatedEntry hostname_entry;

    private uint announce_timeout_id;

    construct {
        var avatar = new Adw.Avatar (104, null, true) {
            margin_top = 12,
            margin_bottom = 12,
            valign = END
        };

        title = _("Create an Account");

        var title_label = new Gtk.Label (title) {
            mnemonic_widget = this
        };

        realname_entry = new Gtk.Entry () {
            hexpand = true,
            input_purpose = NAME
        };

        var realname_label = new Granite.HeaderLabel (_("Full Name")) {
            mnemonic_widget = realname_entry
        };

        username_entry = new Granite.ValidatedEntry ();

        var username_label = new Granite.HeaderLabel (_("Username")) {
            mnemonic_widget = username_entry
        };

        username_error_revealer = new ErrorRevealer (".");
        username_error_revealer.label_widget.add_css_class (Granite.STYLE_CLASS_ERROR);

        pw_error_revealer = new ErrorRevealer (".");
        pw_error_revealer.label_widget.add_css_class (Granite.STYLE_CLASS_WARNING);

        pw_entry = new ValidatedEntry () {
            input_purpose = PASSWORD,
            visibility = false
        };

        var pw_label = new Granite.HeaderLabel (_("Choose a Password")) {
            mnemonic_widget = pw_entry
        };

        pw_levelbar = new Gtk.LevelBar ();
        pw_levelbar = new Gtk.LevelBar.for_interval (0.0, 100.0);
        pw_levelbar.set_mode (Gtk.LevelBarMode.CONTINUOUS);
        pw_levelbar.add_offset_value ("low", 30.0);
        pw_levelbar.add_offset_value ("middle", 50.0);
        pw_levelbar.add_offset_value ("high", 80.0);
        pw_levelbar.add_offset_value ("full", 100.0);

        confirm_entry = new Granite.ValidatedEntry () {
            input_purpose = PASSWORD,
            sensitive = false,
            visibility = false
        };
        confirm_entry.update_property (Gtk.AccessibleProperty.REQUIRED, true, -1);

        var confirm_label = new Granite.HeaderLabel (_("Confirm Password")) {
            mnemonic_widget = confirm_entry
        };

        confirm_entry_revealer = new ErrorRevealer (".");
        confirm_entry_revealer.label_widget.add_css_class (Granite.STYLE_CLASS_ERROR);

        hostname_entry = new Granite.ValidatedEntry () {
            activates_default = true,
            hexpand = true,
            sensitive = false,
        };

        var hostname_label = new Granite.HeaderLabel (_("Device name")) {
            margin_top = 16,
            mnemonic_widget = hostname_entry,
            secondary_text = _("Visible to other devices when sharing, e.g. with Bluetooth or over the network.")
        };

        Utils.HostnameInterface.get_default.begin ((obj, res) => {
            try {
                hostname_iface = Utils.HostnameInterface.get_default.end (res);
                hostname_entry.text = hostname_iface.get_either_hostname ();
                hostname_entry.sensitive = true;
            } catch (Error e) {
                hostname_entry.secondary_icon_name = "dialog-error-symbolic";
                hostname_entry.secondary_icon_tooltip_text = _("Unable to setup Hostname interface: %s").printf (e.message);
                hostname_entry.add_css_class (Granite.STYLE_CLASS_ERROR);
                critical (e.message);
            }
        });

        var form_grid = new Gtk.Grid ();
        form_grid.row_spacing = 3;
        form_grid.valign = Gtk.Align.CENTER;
        form_grid.vexpand = true;
        form_grid.attach (realname_label, 0, 0);
        form_grid.attach (realname_entry, 0, 1);
        form_grid.attach (new ErrorRevealer ("."), 0, 2);
        form_grid.attach (username_label, 0, 3);
        form_grid.attach (username_entry, 0, 4);
        form_grid.attach (username_error_revealer, 0, 5);
        form_grid.attach (pw_label, 0, 6);
        form_grid.attach (pw_entry, 0, 7, 2);
        form_grid.attach (pw_levelbar, 0, 8);
        form_grid.attach (pw_error_revealer, 0, 9);
        form_grid.attach (confirm_label, 0, 10);
        form_grid.attach (confirm_entry, 0, 11);
        form_grid.attach (confirm_entry_revealer, 0, 12);
        form_grid.attach (hostname_label, 0, 13);
        form_grid.attach (hostname_entry, 0, 14);

        title_area.append (avatar);
        title_area.append (title_label);

        content_area.append (form_grid);

        var back_button = new Gtk.Button.with_label (_("Back")) {
            width_request = 86
        };

        finish_button = new Gtk.Button.with_label (_("Finish Setup")) {
            receives_default = true,
            sensitive = false
        };
        finish_button.add_css_class (Granite.STYLE_CLASS_SUGGESTED_ACTION);

        action_area.append (back_button);
        action_area.append (finish_button);

        back_button.clicked.connect (() => ((Adw.NavigationView) get_parent ()).pop ());

        realname_entry.changed.connect (() => {
            var username = gen_username (realname_entry.text);
            username_entry.text = username;
        });

        username_entry.changed.connect (() => {
            username_entry.is_valid = check_username ();
            update_finish_button ();
        });

        pw_entry.changed.connect (() => {
            pw_entry.is_valid = check_password ();
            confirm_entry.is_valid = confirm_password ();
            update_finish_button ();
        });

        confirm_entry.changed.connect (() => {
            confirm_entry.is_valid = confirm_password ();
            update_finish_button ();
        });

        hostname_entry.changed.connect (() => {
            hostname_entry.is_valid = check_hostname ();
            update_finish_button ();
        });

        finish_button.clicked.connect (apply_settings);

        realname_entry.bind_property ("text", avatar, "text");
    }

    private bool check_password () {
        if (pw_entry.text == "") {
            confirm_entry.text = "";
            confirm_entry.sensitive = false;

            pw_levelbar.value = 0;

            pw_entry.set_icon_from_icon_name (Gtk.EntryIconPosition.SECONDARY, null);
            pw_error_revealer.reveal_child = false;
        } else {
            confirm_entry.sensitive = true;

            var pwquality = new PasswordQuality.Settings ();
            void* error;
            var quality = pwquality.check (pw_entry.text, null, null, out error);

            if (quality >= 0) {
                pw_entry.set_icon_from_icon_name (Gtk.EntryIconPosition.SECONDARY, "process-completed-symbolic");
                pw_error_revealer.reveal_child = false;

                pw_levelbar.value = quality;

                if (quality <= 50) {
                    queue_announce (pw_entry, _("Acceptable password"));
                } else if (quality <= 75) {
                    queue_announce (pw_entry, _("Good password"));
                } else {
                    queue_announce (pw_entry, _("Great password"));
                }
            } else {
                pw_entry.set_icon_from_icon_name (Gtk.EntryIconPosition.SECONDARY, "dialog-warning-symbolic");

                pw_error_revealer.reveal_child = true;
                pw_error_revealer.label = ((PasswordQuality.Error) quality).to_string (error);

                pw_levelbar.value = 0;

                queue_announce (pw_entry, pw_error_revealer.label);
            }
            return true;
        }

        return false;
    }

    private bool confirm_password () {
        if (confirm_entry.text != "") {
            if (pw_entry.text != confirm_entry.text) {
                confirm_entry_revealer.label = _("Passwords do not match");
                confirm_entry_revealer.reveal_child = true;

                queue_announce (confirm_entry, confirm_entry_revealer.label);
            } else {
                confirm_entry_revealer.reveal_child = false;
                queue_announce (confirm_entry, _("Passwords match"));
                return true;
            }
        } else {
            confirm_entry_revealer.reveal_child = false;
        }

        return false;
    }

    private void queue_announce (Gtk.Entry entry, string announcement) {
        if (announce_timeout_id != 0) {
            Source.remove (announce_timeout_id);
            announce_timeout_id = 0;
        }

        announce_timeout_id = Timeout.add (500, () => {
            entry.announce (announcement, MEDIUM);
            announce_timeout_id = 0;
            return GLib.Source.REMOVE;
        });
    }

    private bool check_username () {
        string username_entry_text = username_entry.text;
        bool username_is_valid = is_valid_username (username_entry_text);
        bool username_is_taken = is_taken_username (username_entry_text);

        if (username_entry_text == "") {
            username_error_revealer.reveal_child = false;
        } else if (username_is_valid && !username_is_taken) {
            username_error_revealer.reveal_child = false;
            return true;
        } else {
            if (username_is_taken) {
                username_error_revealer.label = _("The chosen username is already taken");
            } else if (!username_is_valid) {
                username_error_revealer.label = _("A username must only contain lowercase letters, numbers, hyphens, and underscores, without spaces");
            }

            username_error_revealer.reveal_child = true;
            queue_announce (username_entry, username_error_revealer.label);
        }

        return false;
    }

    private bool check_hostname () {
        return Utils.gen_hostname (hostname_entry.text).length > 0;
    }

    private void update_finish_button () {
        if (username_entry.is_valid && pw_entry.is_valid && confirm_entry.is_valid && hostname_entry.is_valid) {
            finish_button.sensitive = true;
            ((Gtk.Window) get_root ()).default_widget = finish_button;
        } else {
            finish_button.sensitive = false;
        }
    }

    private void apply_settings () {
        finish_button.sensitive = false;
        content_area.sensitive = false;
        apply_settings_async.begin ((obj, res) => {
            unowned Installer.AccountView self = (Installer.AccountView)obj;
            self.apply_settings_async.end (res);
            self.content_area.sensitive = true;
        });
    }

    private async void apply_settings_async () {
        if (!yield set_hostname (hostname_entry.text)) {
            return;
        }

        yield wait_for_apps ();

        if (!yield create_user ()) {
            return;
        }

        Application.get_default ().quit ();
    }

    // The default apps download from first boot: finish once they are here, so the new desktop is not missing them
    private async void wait_for_apps () {
        if (!AppsView.needed ()) {
            return;
        }

        var navigation_view = (Adw.NavigationView) get_parent ();
        var apps_view = new AppsView ();
        navigation_view.push (apps_view);
        yield apps_view.wait_for_apps ();
        navigation_view.pop ();
    }

    /**
     * Account creation, locale, keyboard and mouse defaults need root: they are done by a small
     * audited helper started through pkexec (polkit action com.oculusdesktop.initial-setup.apply). It
     * creates the user with systemd-homed and reads its request as JSON on stdin so the password never
     * appears in a command line or environment of this process.
     */
    private async bool create_user (bool allow_unencrypted = false) {
        unowned var configuration = Configuration.get_default ();

        string? locale = null;
        bool success = yield LocaleHelper.language2locale (configuration.lang, out locale);
        if (!success || locale == null || locale == "") {
            warning ("Falling back to the unconverted language as the user's locale");
            locale = configuration.lang;
        }

        string[] layouts = {};
        var layout_array = configuration.keyboard_layout.to_accountsservice_array ();
        if (configuration.keyboard_variant != null) {
            layout_array = configuration.keyboard_variant.to_accountsservice_array ();
        }

        foreach (unowned var layout in layout_array) {
            layouts += layout.name;
        }

        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("userName").add_string_value (username_entry.text);
        builder.set_member_name ("realName").add_string_value (realname_entry.text);
        builder.set_member_name ("password").add_string_value (pw_entry.text);
        builder.set_member_name ("locale").add_string_value (locale);
        builder.set_member_name ("keyboardLayouts").begin_array ();
        foreach (unowned var layout in layouts) {
            builder.add_string_value (layout);
        }
        builder.end_array ();
        builder.set_member_name ("leftHanded").add_boolean_value (configuration.left_handed);
        builder.set_member_name ("allowUnencrypted").add_boolean_value (allow_unencrypted);
        builder.end_object ();

        var generator = new Json.Generator ();
        generator.root = builder.get_root ();
        string request = generator.to_data (null);

        try {
            var process = new Subprocess (
                SubprocessFlags.STDIN_PIPE | SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_MERGE,
                "pkexec", "/usr/libexec/oculus-initial-setup-apply"
            );

            string? output = null;
            yield process.communicate_utf8_async (request, null, out output, null);
            if (process.get_if_exited () && process.get_exit_status () == EXIT_NO_ENCRYPTION) {
                // The helper created nothing: ask before ever falling back to an unencrypted home
                if (yield confirm_unencrypted_home (output)) {
                    return yield create_user (true);
                }
                return false;
            }

            if (!process.get_successful ()) {
                show_account_creation_error (
                    _("Creating an account for “%s” failed").printf (username_entry.text),
                    output
                );
                return false;
            }
        } catch (Error e) {
            show_account_creation_error (
                _("Creating an account for “%s” failed").printf (username_entry.text),
                e.message
            );
            return false;
        }

        return true;
    }

    const int MAX_TRIES = 10;
    public async bool set_hostname (string hostname) {
        try {
            var permission = new Polkit.Permission.sync ("org.freedesktop.hostname1.set-static-hostname", new Polkit.UnixProcess (Posix.getpid ()));
            if (permission != null && permission.allowed) {
                var static_hostname = Utils.gen_hostname (hostname);
                yield hostname_iface.set_pretty_hostname (hostname, false);
                yield hostname_iface.set_static_hostname (static_hostname, false);
                Environ.set_variable (Environ.get (), "HOSTNAME", static_hostname, true);
            } else {
                show_hostname_setup_error (_("Couldn't get permission to name this device “%s”").printf (hostname));
                return false;
            }
        } catch (GLib.Error e) {
            show_hostname_setup_error (_("Unable to name this device “%s”").printf (hostname), e.message);
            return false;
        }

        return true;
    }

    private void show_hostname_setup_error (string primary_text, string? error_message = null) {
        var error_dialog = new Granite.MessageDialog.with_image_from_icon_name (
            primary_text,
            _("Initial Setup could not set your hostname."),
            "dialog-error",
            Gtk.ButtonsType.CLOSE
        ) {
            modal = true,
            transient_for = (Gtk.Window) get_root ()
        };

        if (error_message != null) {
            error_dialog.show_error_details (error_message);
        }

        error_dialog.present ();
        error_dialog.response.connect (error_dialog.destroy);
    }

    // Exit status of the helper when no encrypted (LUKS) home could be created
    private const int EXIT_NO_ENCRYPTION = 3;

    private async bool confirm_unencrypted_home (string? error_message) {
        var dialog = new Granite.MessageDialog.with_image_from_icon_name (
            _("Your home folder can’t be encrypted"),
            _("Initial Setup could not create an encrypted home folder. You can go back and try again, or continue with an unencrypted home folder, which anyone with physical access to this device can read."),
            "dialog-warning",
            Gtk.ButtonsType.NONE
        ) {
            modal = true,
            transient_for = (Gtk.Window) get_root ()
        };
        dialog.add_button (_("Go Back"), Gtk.ResponseType.CANCEL);
        var continue_button = dialog.add_button (_("Create Unencrypted Home Folder"), Gtk.ResponseType.ACCEPT);
        continue_button.add_css_class (Granite.CssClass.DESTRUCTIVE);
        dialog.set_default_response (Gtk.ResponseType.CANCEL);

        if (error_message != null) {
            dialog.show_error_details (error_message);
        }

        bool accepted = false;
        dialog.response.connect ((response) => {
            accepted = response == Gtk.ResponseType.ACCEPT;
            dialog.destroy ();
            confirm_unencrypted_home.callback ();
        });
        dialog.present ();
        yield;

        return accepted;
    }

    private void show_account_creation_error (string primary_text, string? error_message = null) {
        var error_dialog = new Granite.MessageDialog.with_image_from_icon_name (
            primary_text,
            _("Initial Setup could not create this account. Without it, you will not be able to log in and may need to reinstall the OS."),
            "system-users",
            Gtk.ButtonsType.CLOSE
        ) {
            badge_icon = new ThemedIcon ("dialog-error"),
            modal = true,
            transient_for = (Gtk.Window) get_root ()
        };

        if (error_message != null) {
            error_dialog.show_error_details (error_message);
        }

        error_dialog.present ();
        error_dialog.response.connect (error_dialog.destroy);
    }

    private bool is_taken_username (string username) {
        // nss-systemd makes systemd-homed users resolvable here as well
        return Posix.getpwnam (username) != null;
    }

    private bool is_valid_username (string username) {
        try {
            if (new Regex ("^[a-z]+[-a-z0-9_]*$").match (username)) {
                return true;
            }
            return false;
        } catch (Error e) {
            critical (e.message);
            return false;
        }
    }

    private string gen_username (string fullname) {
        string username = "";
        bool met_alpha = false;
        const char[] ALLOWED_MARKS = {
            '-',
            '_'
        };

        foreach (char c in fullname.to_ascii ().to_utf8 ()) {
            if (c.isalpha ()) {
                username += c.to_string ().down ();
                met_alpha = true;
            } else if ((c.isdigit () || c in ALLOWED_MARKS) && met_alpha) {
                username += c.to_string ();
            }
        }

        return username;
    }

    private class ValidatedEntry : Gtk.Entry {
        public bool is_valid { get; set; default = false; }

        construct {
            activates_default = true;
        }
    }

    private class ErrorRevealer : Gtk.Box {
        public bool reveal_child { get; set; }
        public Gtk.Label label_widget { get; private set; }
        public string label { get; construct set; }

        public ErrorRevealer (string label) {
            Object (label: label);
        }

        construct {
            label_widget = new Gtk.Label (label) {
                halign = END,
                justify = RIGHT,
                max_width_chars = 55,
                use_markup = true,
                wrap = true,
                xalign = 1
            };
            label_widget.add_css_class (Granite.STYLE_CLASS_SMALL_LABEL);

            var revealer = new Gtk.Revealer () {
                child = label_widget,
                transition_type = CROSSFADE
            };

            append (revealer);

            bind_property ("reveal-child", revealer, "reveal-child");
            bind_property ("label", label_widget, "label");
        }
    }
}
